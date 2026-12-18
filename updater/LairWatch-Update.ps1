# ============================================================================
#  Lair Watch - update and play  (the logic; LairWatch-Play.exe just runs this)
#
#  It keeps ONE thing current - the Lair Watch addon - and then opens the game's
#  own launcher (AzerothSurvivorsLauncher.exe), which updates the game and starts
#  it, the same as the game's own shortcut. It can also keep ITSELF current (see
#  "self-update" below), safely.
#
#  Safety, by design:
#    * It only ever reads the public GitHub repo it was built for, over HTTPS.
#    * It only ever writes ONE folder: Interface\AddOns\LairWatch. It never
#      touches your other addons, your saved variables, or the game's own files.
#    * It refuses a download that contains anything but the LairWatch folder, or
#      that contains any program/script file - so it can only ever drop addon
#      data (.lua/.toc/.tga/.blp/.txt), never something that could run.
#    * It never runs anything it downloads. It only copies files in.
#    * If anything is wrong - no internet, a bad download, the folder is read
#      only - it changes nothing and just starts the game.
#    * Your own files in LairWatch\Sounds are left untouched.
#
#  Self-update (so the tool can be expanded later without a manual re-download):
#    * The ONLY code it will ever run that it didn't ship with is a newer copy of
#      THIS script, or a newer LairWatch-Play.exe - and only when a manifest
#      signed with the author's private key (the matching PUBLIC key is baked in
#      below) says so AND the download's SHA-256 matches the hash in that signed
#      manifest. Anything unsigned, wrongly signed, or hash-mismatched is ignored
#      and the built-in logic runs instead. A hacked GitHub account that lacks the
#      private key cannot make the updater run new code.
# ============================================================================
## logic-version: 2
$ErrorActionPreference = 'Stop'

$Repo      = 'zac-omar/LairWatch'
$AddonName = 'LairWatch'
$ExeName   = 'AzerothSurvivorsGame.exe'
# the game's own launcher: it patches the game, then starts it (the game's shortcut runs it)
$LauncherName = 'AzerothSurvivorsLauncher.exe'
$MaxZip    = 60MB
# the only file types an addon download may contain (anything else -> refuse)
$AllowExt  = @('.lua', '.toc', '.tga', '.blp', '.txt', '.md', '.xml', '.ttf', '.otf', '.ogg', '.mp3', '.wav')

# This script's logic version. MUST equal the "## logic-version:" header above.
$LW_LOGIC_VER = 2
# The author's PUBLIC signing key. Safe to publish. Only the matching PRIVATE key
# (kept off GitHub) can sign a manifest this will accept. Rotating it needs a new exe.
$LW_PUBKEY = '<RSAKeyValue><Modulus>vHY6LFaJrlw5MTCMCDjAPdxChcYdYalk40PuxOInC9c4ES8haaEPW9pO2tc9N1q5JJCToxJx4IL1aRns8y/98IjRFF7OolYCNIyq3zmOeFW7cmYlLHapymBXWpIYKMqUXVQpcRlP9lJNFn1ieWJjhjXLxErRNBwDnbux2aWoy8N7OZeDL7FjDyYNh8ffB7uA+Dsv9j0y/OQ08EmfXu+kJfJVIhM+M4mYHTPgKFWFavtWE4WrCK0FhdC4McLv9oP6VupEjJbrlXK2Qu4eHNK/J9YvuYQLcz8I4mWAD+0wcBRdtj78myAsHekhpJzyPaH+ZPwiFlbprKVXksTDXXU5wQ==</Modulus><Exponent>AQAB</Exponent></RSAKeyValue>'
$ManifestMax = 8KB
$ScriptMax   = 512KB
$ExeMax      = 8MB

try { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12 } catch {}

function Say($m)   { Write-Host "[Lair Watch] $m" }
function Popup($m) { try { (New-Object -ComObject WScript.Shell).Popup($m, 0, 'Lair Watch', 0x40) | Out-Null } catch {} }

# --- verify an RSA-2048 / SHA-256 / PKCS#1 signature with the baked-in public key ---
function LWVerify($dataBytes, $sigBytes, $pubXml) {
    $csp = New-Object System.Security.Cryptography.RSACryptoServiceProvider
    try {
        $csp.FromXmlString($pubXml)
        $p = $csp.ExportParameters($false)
    } finally { $csp.Dispose() }
    $rsa = New-Object System.Security.Cryptography.RSACng
    try {
        $rsa.ImportParameters($p)
        return $rsa.VerifyData($dataBytes, $sigBytes, [System.Security.Cryptography.HashAlgorithmName]::SHA256, [System.Security.Cryptography.RSASignaturePadding]::Pkcs1)
    } finally { $rsa.Dispose() }
}

function LWSha($bytes) {
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try { return (($sha.ComputeHash($bytes)) | ForEach-Object { $_.ToString('x2') }) -join '' }
    finally { $sha.Dispose() }
}

# --- download to a file, from github only, with a size cap; returns the bytes ---
function LWGet($url, $outFile, $maxBytes) {
    $h = ([Uri]$url).Host
    if ($h -notmatch '(^|\.)github\.com$' -and $h -notmatch '(^|\.)githubusercontent\.com$') { throw "unexpected host: $h" }
    Invoke-WebRequest -Uri $url -OutFile $outFile -Headers @{ 'User-Agent' = 'LairWatch-Updater' } -TimeoutSec 30 -UseBasicParsing
    if ((Get-Item -LiteralPath $outFile).Length -gt $maxBytes) { throw "a self-update file is larger than expected" }
    return [IO.File]::ReadAllBytes($outFile)
}

function Asset($rel, $name) { $rel.assets | Where-Object { $_.name -eq $name } | Select-Object -First 1 }

function TocVersion($toc) {
    if (-not (Test-Path -LiteralPath $toc)) { return $null }
    foreach ($line in Get-Content -LiteralPath $toc) {
        if ($line -match '^\s*##\s*Version:\s*(.+?)\s*$') { return $Matches[1] }
    }
    return $null
}

function CompareVersion($a, $b) {   # 1 if a>b, -1 if a<b, 0 equal (1.20 > 1.9)
    $pa = @(($a -replace '[^\d.]', '') -split '\.' | ForEach-Object { [int]($_ -as [int]) })
    $pb = @(($b -replace '[^\d.]', '') -split '\.' | ForEach-Object { [int]($_ -as [int]) })
    for ($i = 0; $i -lt [Math]::Max($pa.Count, $pb.Count); $i++) {
        $x = if ($i -lt $pa.Count) { $pa[$i] } else { 0 }
        $y = if ($i -lt $pb.Count) { $pb[$i] } else { 0 }
        if ($x -gt $y) { return 1 }; if ($x -lt $y) { return -1 }
    }
    return 0
}

function FindGame($start) {
    if ($env:LW_GAME -and (Test-Path -LiteralPath $env:LW_GAME)) { return (Resolve-Path -LiteralPath $env:LW_GAME).Path }
    $c = Join-Path $start $ExeName
    if (Test-Path -LiteralPath $c) { return $c }
    $up = Split-Path -Parent $start
    if ($up) { $c = Join-Path $up $ExeName; if (Test-Path -LiteralPath $c) { return $c } }
    try {
        $hit = Get-ChildItem -Path $start -Filter $ExeName -Recurse -Depth 2 -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($hit) { return $hit.FullName }
    } catch {}
    return $null
}

# where this launcher lives (set by LairWatch-Play.exe; or the script's own path)
$self = if ($env:LW_SELF) { $env:LW_SELF } elseif ($PSCommandPath) { $PSCommandPath } else { (Get-Location).Path }
$here = Split-Path -Parent $self

# clean up any leftover launcher left by a previous self-replace (no longer locked)
if ($self -and $self.ToLower().EndsWith('.exe')) {
    try { Remove-Item -LiteralPath ($self + '.old') -Force -ErrorAction SilentlyContinue } catch {}
}

$exe = FindGame $here
if (-not $exe) {
    Popup("Couldn't find $ExeName.`n`nPut Lair Watch - Play in your AZ Reborn game folder (the folder that has $ExeName) and run it again.")
    exit 1
}
$gameDir = Split-Path -Parent $exe
$addons  = Join-Path $gameDir 'Interface\AddOns'

# ---- fetch the latest release once (used by both self-update and the addon update) ----
$rel = $null
try {
    $rel = Invoke-RestMethod -Uri "https://api.github.com/repos/$Repo/releases/latest" -Headers @{ 'User-Agent' = 'LairWatch-Updater' } -TimeoutSec 10
} catch { Say ("Couldn't reach GitHub (will just start the game): " + $_.Exception.Message) }

# ============================================================================
#  SELF-UPDATE - only when launched by the exe (it sets LW_EXEVER), and only
#  ever runs code whose hash is named in a manifest signed by the author's key.
# ============================================================================
if ($rel -and $env:LW_EXEVER) {
    try {
        $manA = Asset $rel 'updater-manifest.json'
        $sigA = Asset $rel 'updater-manifest.json.sig'
        if ($manA -and $sigA) {
            $tmpd = Join-Path $env:TEMP ("LairWatch-su-" + [Guid]::NewGuid().ToString('N'))
            New-Item -ItemType Directory -Path $tmpd | Out-Null
            try {
                $manBytes = LWGet $manA.browser_download_url (Join-Path $tmpd 'm.json') $ManifestMax
                $sigText  = [Text.Encoding]::ASCII.GetString((LWGet $sigA.browser_download_url (Join-Path $tmpd 'm.sig') $ManifestMax)).Trim()
                $sigBytes = [Convert]::FromBase64String($sigText)

                if (-not (LWVerify $manBytes $sigBytes $LW_PUBKEY)) {
                    Say "the update manifest wasn't correctly signed - ignoring it."
                } else {
                    $m = ([Text.Encoding]::UTF8.GetString($manBytes) | ConvertFrom-Json)

                    # --- (1) logic self-upgrade: run a newer, hash-matched script instead of this one ---
                    if ((-not $env:LW_NOSELFUP) -and $m.logicVersion -and ([int]$m.logicVersion -gt $LW_LOGIC_VER)) {
                        $psA = Asset $rel 'LairWatch-Update.ps1'
                        if ($psA -and $m.logicSha256) {
                            $psBytes = LWGet $psA.browser_download_url (Join-Path $tmpd 'u.ps1') $ScriptMax
                            if ((LWSha $psBytes) -ne $m.logicSha256.ToLower()) { throw "the newer script's hash does not match the signed manifest" }
                            $run = Join-Path $tmpd 'run.ps1'
                            [IO.File]::WriteAllBytes($run, $psBytes)
                            Say "Loading the latest updater logic (v$($m.logicVersion))..."
                            $env:LW_NOSELFUP = '1'
                            & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $run
                            $code = $LASTEXITCODE
                            Remove-Item -LiteralPath $tmpd -Recurse -Force -ErrorAction SilentlyContinue
                            exit $code
                        }
                    }

                    # --- (2) launcher self-replace: swap in a newer, hash-matched exe (next run uses it) ---
                    if ($self -and $self.ToLower().EndsWith('.exe') -and $m.exeVersion -and ([int]$m.exeVersion -gt [int]$env:LW_EXEVER)) {
                        $exeA = Asset $rel 'LairWatch-Play.exe'
                        if ($exeA -and $m.exeSha256) {
                            $exeBytes = LWGet $exeA.browser_download_url (Join-Path $tmpd 'new.exe') $ExeMax
                            if ((LWSha $exeBytes) -ne $m.exeSha256.ToLower()) { throw "the newer launcher's hash does not match the signed manifest" }
                            $old = $self + '.old'
                            Remove-Item -LiteralPath $old -Force -ErrorAction SilentlyContinue
                            Rename-Item -LiteralPath $self -NewName (Split-Path $old -Leaf)   # a running exe can be renamed
                            try {
                                [IO.File]::WriteAllBytes($self, $exeBytes)
                                Say "Updated the launcher itself (v$($m.exeVersion)); it takes effect next time you run it."
                            } catch {
                                # put it back if writing the new one failed
                                Rename-Item -LiteralPath $old -NewName (Split-Path $self -Leaf) -ErrorAction SilentlyContinue
                                throw
                            }
                        }
                    }
                }
            } finally {
                Remove-Item -LiteralPath $tmpd -Recurse -Force -ErrorAction SilentlyContinue
            }
        }
    } catch { Say ("Self-update skipped (the game will still start): " + $_.Exception.Message) }
}

# ============================================================================
#  ADDON UPDATE - install the newest Lair Watch addon (data only), if newer.
# ============================================================================
try {
    if (-not $rel) { throw "no release information" }
    $tocPath   = Join-Path $addons "$AddonName\$AddonName.toc"
    $installed = TocVersion $tocPath
    Say ("Checking for an update (installed: " + ($(if ($installed) { "v$installed" } else { "not installed" })) + ")...")

    $latest = if ($rel.tag_name) { $rel.tag_name -replace '^[vV]', '' } else { $null }
    $asset  = $rel.assets | Where-Object { $_.name -match '^LairWatch.*\.zip$' } | Select-Object -First 1

    if (-not ($asset -and $latest -and ((-not $installed) -or ((CompareVersion $latest $installed) -gt 0)))) {
        Say ("Up to date" + $(if ($latest) { " (latest v$latest)" } else { "" }) + ".")
    } else {
        Say "Downloading v$latest ..."
        $url = $asset.browser_download_url
        $h = ([Uri]$url).Host
        if ($h -notmatch '(^|\.)github\.com$' -and $h -notmatch '(^|\.)githubusercontent\.com$') { throw "refusing a download from an unexpected host: $h" }

        $tmp = Join-Path $env:TEMP ("LairWatch-upd-" + [Guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $tmp | Out-Null
        try {
            $zip = Join-Path $tmp 'LairWatch.zip'
            Invoke-WebRequest -Uri $url -OutFile $zip -Headers @{ 'User-Agent' = 'LairWatch-Updater' } -TimeoutSec 60 -UseBasicParsing
            if ((Get-Item $zip).Length -gt $MaxZip) { throw "the download is too large" }
            $sig = [IO.File]::ReadAllBytes($zip) | Select-Object -First 2
            if ($sig[0] -ne 0x50 -or $sig[1] -ne 0x4B) { throw "the download is not a zip" }   # 'PK'

            $ex = Join-Path $tmp 'x'
            Expand-Archive -LiteralPath $zip -DestinationPath $ex -Force

            # --- refuse anything that isn't exactly the LairWatch addon folder ---
            $top = @(Get-ChildItem -LiteralPath $ex -Force)
            if ($top.Count -ne 1 -or -not $top[0].PSIsContainer -or $top[0].Name -ne $AddonName) {
                throw "the download is not just the $AddonName folder"
            }
            $src = $top[0].FullName
            foreach ($f in Get-ChildItem -LiteralPath $src -Recurse -File -Force) {
                if ($AllowExt -notcontains $f.Extension.ToLower()) {
                    throw "the download has an unexpected file ($($f.Name)); not installing"
                }
            }
            $srcToc = Join-Path $src "$AddonName.toc"
            if (-not (Test-Path -LiteralPath $srcToc)) { throw "the download has no $AddonName.toc" }
            $newver = TocVersion $srcToc
            if (-not $newver) { throw "the download's $AddonName.toc has no version" }

            # --- install: write ONLY <AddOns>\LairWatch, nothing else ---
            if (-not (Test-Path -LiteralPath $addons)) { New-Item -ItemType Directory -Path $addons -Force | Out-Null }
            $dest = Join-Path $addons $AddonName
            $full = [IO.Path]::GetFullPath($dest)
            if ($full -ne [IO.Path]::GetFullPath((Join-Path $addons $AddonName))) { throw "refusing an unexpected install path" }
            # merge-copy: overwrites Lair Watch's own files, leaves your extra files (your sounds) alone
            Copy-Item -Path $src -Destination $addons -Recurse -Force
            Say "Updated to v$newver."
        } finally {
            Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
} catch {
    Say ("Update skipped (the game will still start): " + $_.Exception.Message)
}

# ---- start the game through its own launcher (or leave a running game to a /reload) ----
# Is this program running from THIS game folder? (a copy elsewhere doesn't count;
# a process whose path can't be read is counted, to be safe)
function LWRunning($path) {
    $full = [IO.Path]::GetFullPath($path)
    $procs = @(Get-Process -Name ([IO.Path]::GetFileNameWithoutExtension($path)) -ErrorAction SilentlyContinue)
    return [bool]($procs | Where-Object { -not $_.Path -or ([IO.Path]::GetFullPath($_.Path) -eq $full) })
}
try {
    $launcher = Join-Path $gameDir $LauncherName
    $hasLauncher = Test-Path -LiteralPath $launcher
    if ((LWRunning $exe) -or ($hasLauncher -and (LWRunning $launcher))) {
        Say "The game is already running - type /reload in game to load the update."
        Start-Sleep -Seconds 2
    } elseif ($hasLauncher) {
        # the launcher checks for a game update, installs it, then starts the game
        Say "Opening the game's launcher (it updates the game, then starts it)..."
        Start-Process -FilePath $launcher -WorkingDirectory $gameDir
    } else {
        Say "Starting the game..."
        Start-Process -FilePath $exe -WorkingDirectory $gameDir
    }
} catch {
    Popup("Updated, but couldn't start the game automatically.`n`nStart it the usual way (the game's launcher).`n`n$($_.Exception.Message)")
}

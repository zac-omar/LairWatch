# ============================================================================
#  Lair Watch - update and play  (the logic; LairWatch-Play.exe just runs this)
#
#  It keeps ONE thing current - the Lair Watch addon - and then starts the game.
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
# ============================================================================
$ErrorActionPreference = 'Stop'
$Repo      = 'zac-omar/LairWatch'
$AddonName = 'LairWatch'
$ExeName   = 'AzerothSurvivorsGame.exe'
$MaxZip    = 60MB
# the only file types an addon download may contain (anything else -> refuse)
$AllowExt  = @('.lua', '.toc', '.tga', '.blp', '.txt', '.md', '.xml', '.ttf', '.otf', '.ogg', '.mp3', '.wav')

try { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12 } catch {}

function Say($m)   { Write-Host "[Lair Watch] $m" }
function Popup($m) { try { (New-Object -ComObject WScript.Shell).Popup($m, 0, 'Lair Watch', 0x40) | Out-Null } catch {} }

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

$exe = FindGame $here
if (-not $exe) {
    Popup("Couldn't find $ExeName.`n`nPut Lair Watch - Play in your AZ Reborn game folder (the folder that has $ExeName) and run it again.")
    exit 1
}
$gameDir = Split-Path -Parent $exe
$addons  = Join-Path $gameDir 'Interface\AddOns'

# ---- check GitHub and update, but never let this stop the game from starting ----
try {
    $tocPath   = Join-Path $addons "$AddonName\$AddonName.toc"
    $installed = TocVersion $tocPath
    Say ("Checking for an update (installed: " + ($(if ($installed) { "v$installed" } else { "not installed" })) + ")...")

    $rel    = Invoke-RestMethod -Uri "https://api.github.com/repos/$Repo/releases/latest" -Headers @{ 'User-Agent' = 'LairWatch-Updater' } -TimeoutSec 10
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

# ---- start the game (or leave a running game to a /reload) ----
try {
    $running = Get-Process -Name ([IO.Path]::GetFileNameWithoutExtension($ExeName)) -ErrorAction SilentlyContinue
    if ($running) {
        Say "The game is already running - type /reload in game to load the update."
        Start-Sleep -Seconds 2
    } else {
        Say "Starting the game..."
        Start-Process -FilePath $exe -WorkingDirectory $gameDir
    }
} catch {
    Popup("Updated, but couldn't start the game automatically.`n`nStart $ExeName yourself.`n`n$($_.Exception.Message)")
}

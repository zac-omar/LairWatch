<#
  release-updater.ps1 - build LairWatch-Play.exe and produce the SIGNED manifest.

  Run this whenever you change the updater logic (LairWatch-Update.ps1) or the
  launcher (Launcher.cs). It:
    1. builds LairWatch-Play.exe (embeds the current LairWatch-Update.ps1 + icon),
    2. reads logicVersion from the script header and exeVersion from Launcher.cs,
    3. hashes the built exe and the script,
    4. writes updater-manifest.json and signs it with your PRIVATE key.

  Then attach these to the GitHub release:
    LairWatch-Play.exe  LairWatch-Update.ps1  updater-manifest.json  updater-manifest.json.sig
  (plus the addon zip, LairWatch-<ver>.zip)

  The PRIVATE key never lives in the repo. Pass its path:
    .\release-updater.ps1 -PrivateKey "C:\path\to\lairwatch-updater-private.xml"
#>
param(
    [Parameter(Mandatory=$true)][string]$PrivateKey,
    [switch]$SkipBuild
)
$ErrorActionPreference = 'Stop'
$updater = Split-Path -Parent $PSScriptRoot          # ...\updater
$ps1   = Join-Path $updater 'LairWatch-Update.ps1'
$cs    = Join-Path $updater 'Launcher.cs'
$ico   = Join-Path $updater 'lairwatch.ico'
$exe   = Join-Path $updater 'LairWatch-Play.exe'
$man   = Join-Path $updater 'updater-manifest.json'
$sig   = Join-Path $updater 'updater-manifest.json.sig'

foreach ($f in @($ps1,$cs,$ico,$PrivateKey)) { if (-not (Test-Path -LiteralPath $f)) { throw "missing: $f" } }

# --- 1. build the exe (embeds the CURRENT script, so the embedded fallback == shipped logic) ---
if (-not $SkipBuild) {
    $csc = "$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319\csc.exe"
    if (-not (Test-Path $csc)) { throw "csc not found: $csc" }
    & $csc /nologo /target:winexe "/win32icon:$ico" "/resource:$ps1,update.ps1" "/out:$exe" $cs
    if ($LASTEXITCODE -ne 0) { throw "csc failed" }
    Write-Host "built $exe"
}
if (-not (Test-Path -LiteralPath $exe)) { throw "exe not found (build it, or drop -SkipBuild): $exe" }

# --- 2. versions: logic from the script header, exe from Launcher.cs ---
$ps1text = Get-Content -LiteralPath $ps1 -Raw
$logicVer = [int]([regex]::Match($ps1text, '(?m)^##\s*logic-version:\s*(\d+)\s*$').Groups[1].Value)
$logicVar = [int]([regex]::Match($ps1text, '(?m)^\s*\$LW_LOGIC_VER\s*=\s*(\d+)').Groups[1].Value)
if ($logicVer -le 0) { throw "couldn't read '## logic-version:' from the script" }
if ($logicVer -ne $logicVar) { throw "script header logic-version ($logicVer) != `$LW_LOGIC_VER ($logicVar) - make them equal" }
$exeVer = [int]([regex]::Match((Get-Content -LiteralPath $cs -Raw), 'const\s+int\s+ExeVersion\s*=\s*(\d+)').Groups[1].Value)
if ($exeVer -le 0) { throw "couldn't read 'const int ExeVersion' from Launcher.cs" }

function Sha256Hex($path) {
    $b = [IO.File]::ReadAllBytes($path)
    $h = [System.Security.Cryptography.SHA256]::Create()
    try { return (($h.ComputeHash($b)) | ForEach-Object { $_.ToString('x2') }) -join '' } finally { $h.Dispose() }
}

# --- 3. manifest ---
$manifest = [ordered]@{
    logicVersion = $logicVer
    logicSha256  = (Sha256Hex $ps1)
    exeVersion   = $exeVer
    exeSha256    = (Sha256Hex $exe)
}
# compact JSON (bytes that get signed must be exactly what we write)
$json = ($manifest | ConvertTo-Json -Compress)
[IO.File]::WriteAllText($man, $json, (New-Object Text.UTF8Encoding($false)))
$manBytes = [IO.File]::ReadAllBytes($man)

# --- 4. sign the manifest with the private key ---
$privXml = Get-Content -LiteralPath $PrivateKey -Raw
$csp = New-Object System.Security.Cryptography.RSACryptoServiceProvider
try { $csp.FromXmlString($privXml); $p = $csp.ExportParameters($true) } finally { $csp.Dispose() }
$rsa = New-Object System.Security.Cryptography.RSACng
try {
    $rsa.ImportParameters($p)
    $sigBytes = $rsa.SignData($manBytes, [System.Security.Cryptography.HashAlgorithmName]::SHA256, [System.Security.Cryptography.RSASignaturePadding]::Pkcs1)
} finally { $rsa.Dispose() }
[IO.File]::WriteAllText($sig, [Convert]::ToBase64String($sigBytes), (New-Object Text.UTF8Encoding($false)))

# --- 5. self-check: verify with the PUBLIC key baked into the script we just shipped ---
$pubXml = [regex]::Match($ps1text, "(?m)^\s*\`$LW_PUBKEY\s*=\s*'([^']+)'").Groups[1].Value
if (-not $pubXml) { throw "couldn't find `$LW_PUBKEY in the script to self-check" }
$vcsp = New-Object System.Security.Cryptography.RSACryptoServiceProvider
try { $vcsp.FromXmlString($pubXml); $vp = $vcsp.ExportParameters($false) } finally { $vcsp.Dispose() }
$vrsa = New-Object System.Security.Cryptography.RSACng
try { $vrsa.ImportParameters($vp); $ok = $vrsa.VerifyData($manBytes, $sigBytes, [System.Security.Cryptography.HashAlgorithmName]::SHA256, [System.Security.Cryptography.RSASignaturePadding]::Pkcs1) } finally { $vrsa.Dispose() }
if (-not $ok) { throw "SELF-CHECK FAILED: the signature does not verify against the public key in the script. Did you use the matching private key?" }

Write-Host ""
Write-Host "manifest: $json"
Write-Host "signed OK (verifies against the public key baked into the shipped script)."
Write-Host ""
Write-Host "Upload to the GitHub release:"
Write-Host "  $exe"
Write-Host "  $ps1"
Write-Host "  $man"
Write-Host "  $sig"
Write-Host "  (and the addon zip: dist\LairWatch-<ver>.zip)"

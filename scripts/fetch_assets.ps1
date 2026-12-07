param(
    [string]$Archive = "",
    [string]$ReleaseUrl = "https://github.com/sanhyen/XiaojuWorld/releases/download/v28/XiaojuWorld-v28-DevAssets.zip",
    [string]$ExpectedSha256 = "2D276BC125AAED0E7FB38855F91D01BDA1EF9C543AAE2E2CC5202991867C5E72"
)
$ErrorActionPreference = "Stop"
$RepoRoot = Split-Path -Parent $PSScriptRoot
$Downloaded = $false
if ([string]::IsNullOrWhiteSpace($Archive)) {
    $Archive = Join-Path $env:TEMP ("XiaojuWorld-v28-DevAssets-" + [Guid]::NewGuid().ToString("N") + ".zip")
    $Downloaded = $true
    Write-Host "[1/3] Downloading XiaojuWorld-v28-DevAssets.zip..."
    Invoke-WebRequest -Uri $ReleaseUrl -OutFile $Archive -UseBasicParsing
}

try {
    Write-Host "[2/3] Verifying SHA-256..."
    $Actual = (Get-FileHash -LiteralPath $Archive -Algorithm SHA256).Hash.ToUpperInvariant()
    if ($Actual -ne $ExpectedSha256) {
        throw "SHA-256 mismatch! Expected $ExpectedSha256, got $Actual"
    }
    Write-Host "[3/3] Extracting full v28 assets into $RepoRoot..."
    Expand-Archive -LiteralPath $Archive -DestinationPath $RepoRoot -Force
    Write-Host "Done! Full v28 project assets restored and verified."
} finally {
    if ($Downloaded -and (Test-Path -LiteralPath $Archive)) {
        Remove-Item -LiteralPath $Archive -Force -ErrorAction SilentlyContinue
    }
}

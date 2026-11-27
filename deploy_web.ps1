param(
    [switch]$SkipBuild
)

$ErrorActionPreference = "Stop"

$buildId = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds().ToString()
$deployedAt = [DateTime]::UtcNow.ToString("o")

if (-not $SkipBuild) {
    Write-Host "Building Flutter Web (build_number=$buildId)..." -ForegroundColor Cyan
    flutter build web --release --no-tree-shake-icons --no-wasm-dry-run --build-number=$buildId
    if ($LASTEXITCODE -ne 0) {
        throw "Flutter web build failed with exit code $LASTEXITCODE."
    }
}

$versionJsonPath = Join-Path $PSScriptRoot "build\web\version.json"
if (Test-Path $versionJsonPath) {
    $versionObj = Get-Content $versionJsonPath -Raw | ConvertFrom-Json
    $versionObj | Add-Member -NotePropertyName "build_id" -NotePropertyValue $buildId -Force
    $versionObj | Add-Member -NotePropertyName "deployed_at" -NotePropertyValue $deployedAt -Force
    $versionObj | ConvertTo-Json -Compress | Set-Content -Path $versionJsonPath -Encoding UTF8
    Write-Host "Stamped build/web/version.json with build_id=$buildId" -ForegroundColor Green
}

Write-Host "Deploying to Firebase Hosting (site: pro-haujzo)..." -ForegroundColor Cyan
firebase deploy --only hosting:pro-haujzo --project trucks-9ba6d
if ($LASTEXITCODE -ne 0) {
    throw "Firebase Hosting deploy failed with exit code $LASTEXITCODE."
}

Write-Host ""
Write-Host "Live at: https://pro-haujzo.web.app (build_id: $buildId)" -ForegroundColor Green

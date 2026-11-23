param([string]$Notes = 'تحسينات وإصلاحات التطبيق، ونسخ البريد الإلكتروني بالنقر عليه.')
$ErrorActionPreference = 'Stop'
$releaseRoot = Split-Path -Parent $PSScriptRoot
Set-Location -LiteralPath $releaseRoot
$flutterTool = 'C:/src/flutter/bin/flutter.bat'
$firebaseTool = Join-Path $env:APPDATA 'npm/firebase.cmd'
$releaseDirectory = Join-Path $releaseRoot 'dist/releases'
New-Item -ItemType Directory -Path $releaseDirectory -Force | Out-Null
$releaseLock = $null
function Run-Step([string]$Title, [string]$Command, [string[]]$Arguments) {
    Write-Host "`n$Title" -ForegroundColor Cyan
    & $Command @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$Title failed (exit code $LASTEXITCODE)." }
    Write-Host "SUCCESS: $Title" -ForegroundColor Green
}
try {
    $releaseLock = [IO.File]::Open((Join-Path $releaseDirectory '.release.lock'), 'OpenOrCreate', 'ReadWrite', 'None')
    $hosting = Get-Content -LiteralPath 'firebase.academy-web.json' -Raw | ConvertFrom-Json
    if ($hosting.hosting.site -ne 'sh-da') { throw 'Unexpected Firebase Hosting site.' }
    $releasePlanRaw = & node (Join-Path $PSScriptRoot 'release-metadata.cjs') plan
    if ($LASTEXITCODE -ne 0) { throw 'Release version planning failed.' }
    $releasePlan = ($releasePlanRaw -join "`n") | ConvertFrom-Json
    $releaseVersion = [string]$releasePlan.version
    $releaseBuild = [int]$releasePlan.build
    $versionText = "$releaseVersion+$releaseBuild"
    $pubspecPath = Join-Path $releaseRoot 'pubspec.yaml'
    $pubspec = [IO.File]::ReadAllText($pubspecPath)
    $pubspec = [regex]::Replace($pubspec, '(?m)^version:\s*\d+\.\d+\.\d+\+\d+\s*$', "version: $versionText`r`n")
    [IO.File]::WriteAllText($pubspecPath, $pubspec, (New-Object Text.UTF8Encoding $false))
    Write-Host "NEW RELEASE: $versionText" -ForegroundColor Green
    Run-Step '1/5 - Build Android APK' $flutterTool @('build','apk','--release',"--build-name=$releaseVersion","--build-number=$releaseBuild")
    $apkPath = Join-Path $releaseRoot 'build/app/outputs/flutter-apk/app-release.apk'
    $aaptPath = Join-Path $env:LOCALAPPDATA 'Android/Sdk/build-tools/37.0.0/aapt.exe'
    $apkBadging = & $aaptPath dump badging $apkPath
    if ($LASTEXITCODE -ne 0 -or -not ($apkBadging -match "versionCode='$releaseBuild'") -or -not ($apkBadging -match "versionName='$([regex]::Escape($releaseVersion))'")) { throw 'APK version verification failed.' }
    $apkName = "drone-academy-$releaseVersion-$releaseBuild.apk"
    Copy-Item -LiteralPath $apkPath -Destination (Join-Path $releaseDirectory $apkName)
    Run-Step '2/5 - Build WEB with the same version' $flutterTool @('build','web','--release','--no-wasm-dry-run','--pwa-strategy=none',"--build-name=$releaseVersion","--build-number=$releaseBuild")
    $webVersion = Get-Content -LiteralPath 'build/web/version.json' -Raw | ConvertFrom-Json
    if ($webVersion.version -ne $releaseVersion -or [int]$webVersion.build_number -ne $releaseBuild) { throw 'WEB version does not match APK version.' }
    $downloads = Join-Path $releaseRoot 'build/web/downloads'
    New-Item -ItemType Directory -Path $downloads -Force | Out-Null
    Get-ChildItem -LiteralPath $releaseDirectory -Filter '*.apk' | ForEach-Object { Copy-Item -LiteralPath $_.FullName -Destination $downloads }
    $manifest = [ordered]@{version=$releaseVersion;build=$releaseBuild;url="https://sh-da.web.app/downloads/$apkName";sha256=(Get-FileHash -LiteralPath $apkPath -Algorithm SHA256).Hash.ToLowerInvariant();bytes=(Get-Item -LiteralPath $apkPath).Length;notes=$Notes}
    $manifestPath = Join-Path $releaseDirectory "release-$releaseVersion-$releaseBuild.json"
    $manifestJson = $manifest | ConvertTo-Json
    [IO.File]::WriteAllText($manifestPath, $manifestJson, (New-Object Text.UTF8Encoding $false))
    [IO.File]::WriteAllText((Join-Path $releaseRoot 'build/web/release.json'), $manifestJson, (New-Object Text.UTF8Encoding $false))
    Run-Step '3/5 - Publish WEB and APK to sh-da only' $firebaseTool @('deploy','--only','hosting','--config','firebase.academy-web.json','--project','drone-academy-13a5f')
    Run-Step '4/5 - Verify public APK and require the new release' 'node' @((Join-Path $PSScriptRoot 'release-metadata.cjs'),'activate',$manifestPath)
    $desktopApk = Join-Path ([Environment]::GetFolderPath('Desktop')) $apkName
    Copy-Item -LiteralPath $apkPath -Destination $desktopApk
    Write-Host "`nSUCCESS 5/5: APK copied to $desktopApk" -ForegroundColor Green
    Write-Host "Release $versionText published. Older Android releases now require updating." -ForegroundColor Green
} finally {
    if ($null -ne $releaseLock) { $releaseLock.Dispose() }
}

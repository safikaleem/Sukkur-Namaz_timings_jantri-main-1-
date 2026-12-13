$env:GRADLE_USER_HOME = "C:\Users\Lenovo\.gradle"
$env:ANDROID_HOME = "D:\Sukkur Salah\Android\sdk"
$env:ANDROID_SDK_ROOT = "D:\Sukkur Salah\Android\sdk"
$env:JAVA_HOME = "D:\Sukkur Salah\jdk17\jdk-17.0.11+9"
$env:PATH = "$env:JAVA_HOME\bin;" + $env:PATH
$pubspecContent = Get-Content "$PSScriptRoot\pubspec.yaml" -Raw
if ($pubspecContent -match 'version:\s*([0-9\.]+)\+?([0-9]*)') {
    $version = "v" + $Matches[1]
    $buildNumber = $Matches[2]
} else {
    $version = "v1.5.4"
    $buildNumber = "64"
}
$fullVersion = if ($buildNumber) { "$version+$buildNumber" } else { "$version" }
$destFolder = "D:\Sukkur Salah"
$flutter = "D:\Sukkur Salah\flutter\bin\flutter.bat"
$symbolsDir = "$destFolder\symbols"
if (-not (Test-Path $symbolsDir)) { New-Item -ItemType Directory -Path $symbolsDir -Force | Out-Null }

Stop-Process -Name java -Force -ErrorAction SilentlyContinue
Start-Sleep -Milliseconds 500

Write-Host "=== 1/2: Building Release APK ($fullVersion) ===" -ForegroundColor Cyan
if (Test-Path "D:\build-sukkur\app\outputs\flutter-apk\app-release.apk") {
    Remove-Item "D:\build-sukkur\app\outputs\flutter-apk\app-release.apk" -Force -ErrorAction SilentlyContinue
}
$firebaseArgs = @()
$firebaseFile = Join-Path $PSScriptRoot 'firebase.local.json'
if (Test-Path -LiteralPath $firebaseFile) {
    $firebaseArgs = @("--dart-define-from-file=$firebaseFile")
}
& $flutter build apk --release @firebaseArgs

if (Test-Path "D:\build-sukkur\app\outputs\flutter-apk\app-release.apk") {
    Write-Host "=== APK Build Succeeded! Copying to D:\Sukkur Salah... ===" -ForegroundColor Green
    Copy-Item "D:\build-sukkur\app\outputs\flutter-apk\app-release.apk" "$destFolder\SukkurSalah-$version-release.apk" -Force
    Write-Host "APK saved to: $destFolder\SukkurSalah-$version-release.apk" -ForegroundColor Yellow
} else {
    Write-Error "APK build failed!"
    exit 1
}

Write-Host "=== 2/2: Building Release AAB ($fullVersion) ===" -ForegroundColor Cyan
Stop-Process -Name java -Force -ErrorAction SilentlyContinue
Start-Sleep -Seconds 2
Remove-Item "D:\build-sukkur\app\intermediates\assets" -Recurse -Force -ErrorAction SilentlyContinue

if (Test-Path "D:\build-sukkur\app\outputs\bundle\release\app-release.aab") {
    Remove-Item "D:\build-sukkur\app\outputs\bundle\release\app-release.aab" -Force -ErrorAction SilentlyContinue
}
& $flutter build appbundle --release @firebaseArgs --split-debug-info="$symbolsDir"

if (Test-Path "D:\build-sukkur\app\outputs\bundle\release\app-release.aab") {
    Write-Host "=== AAB Build Succeeded! Copying to D:\Sukkur Salah... ===" -ForegroundColor Green
    Copy-Item "D:\build-sukkur\app\outputs\bundle\release\app-release.aab" "$destFolder\SukkurSalah-$version-release.aab" -Force
    Write-Host "AAB saved to: $destFolder\SukkurSalah-$version-release.aab" -ForegroundColor Yellow
} else {
    Write-Error "AAB build failed!"
    exit 1
}

Write-Host "==========================================" -ForegroundColor Green
Write-Host "ALL BUILDS COMPLETE!" -ForegroundColor Green
Write-Host "APK: $destFolder\SukkurSalah-$version-release.apk" -ForegroundColor Green
Write-Host "AAB: $destFolder\SukkurSalah-$version-release.aab" -ForegroundColor Green
Write-Host "==========================================" -ForegroundColor Green

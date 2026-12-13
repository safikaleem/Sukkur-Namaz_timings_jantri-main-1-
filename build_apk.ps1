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

Stop-Process -Name java -Force -ErrorAction SilentlyContinue
Start-Sleep -Milliseconds 500

if (Test-Path "D:\build-sukkur\app\outputs\flutter-apk\app-release.apk") {
    Remove-Item "D:\build-sukkur\app\outputs\flutter-apk\app-release.apk" -Force -ErrorAction SilentlyContinue
}

Write-Host "=== Starting Signed Release APK Build ($fullVersion) ===" -ForegroundColor Cyan
$firebaseArgs = @()
$firebaseFile = Join-Path $PSScriptRoot 'firebase.local.json'
if (Test-Path -LiteralPath $firebaseFile) {
    $firebaseArgs = @("--dart-define-from-file=$firebaseFile")
}
& $flutter build apk --release @firebaseArgs

if (Test-Path "D:\build-sukkur\app\outputs\flutter-apk\app-release.apk") {
    Write-Host "=== Build Successful! Copying Release APK... ===" -ForegroundColor Green
    Copy-Item "D:\build-sukkur\app\outputs\flutter-apk\app-release.apk" "$destFolder\SukkurSalah-$version-release.apk" -Force
    Write-Host "Done! Release APK saved at:" -ForegroundColor Yellow
    Write-Host "$destFolder\SukkurSalah-$version-release.apk" -ForegroundColor Yellow
} else {
    Write-Error "Release APK build failed to produce app-release.apk"
}


# Dựng file cài Android cho người thân: nối tới địa chỉ chia sẻ và mang sẵn mã. File chứa mã nên chỉ nằm trên máy này, không đưa lên GitHub.
#   deploy\build-android-chia-se.ps1 https://ten-may.xxx.ts.net
param([Parameter(Mandatory)][ValidatePattern('^https://[\w.-]+$')][string]$MayChu)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
if (-not $env:PUB_CACHE) { $env:PUB_CACHE = 'D:\dev-tools\pub-cache' }
if (-not $env:GRADLE_USER_HOME) { $env:GRADLE_USER_HOME = 'D:\dev-tools\gradle' }
if (-not $env:ANDROID_HOME) { $env:ANDROID_HOME = 'D:\dev-tools\android-sdk' }
if (-not $env:JAVA_HOME) { $env:JAVA_HOME = (Get-ChildItem 'D:\dev-tools\jdk17' -Directory | Select-Object -First 1).FullName }
$flutter = if (Get-Command flutter -ErrorAction SilentlyContinue) { 'flutter' } else { 'D:\dev-tools\flutter-sdk\flutter\bin\flutter.bat' }
$ma = (Get-Content "$root\backend\.data\ma-chia-se.txt" -Raw).Trim()
# Số bản tăng theo thời gian để cài đè lên bản cũ được.
$so = [int](([DateTimeOffset]::UtcNow.ToUnixTimeSeconds() - 1767225600) / 60)
Push-Location "$root\app"
try {
  & $flutter build apk --release --no-pub --target-platform android-arm,android-arm64 "--build-number=$so" "--dart-define=API_BASE=$MayChu/api" "--dart-define=WEB_BASE=$MayChu" "--dart-define=MA=$ma"
  if ($LASTEXITCODE) { throw 'Dựng bản Android thất bại' }
  Copy-Item build\app\outputs\flutter-apk\app-release.apk "$root\backend\.data\TuBer-Plus.apk" -Force
  "Xong. Người thân tải ở $MayChu/TuBer-Plus.apk sau khi đã mở link có mã."
} finally { Pop-Location }

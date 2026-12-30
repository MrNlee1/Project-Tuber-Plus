# Build bản web phát hành. Ví dụ: .\deploy\build-web.ps1 -Api https://api.example.com -Web https://app.example.com
param([Parameter(Mandatory)][ValidatePattern('^https://[^/]+$')][string]$Api, [Parameter(Mandatory)][ValidatePattern('^https://[^/]+$')][string]$Web)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
if (-not $env:PUB_CACHE) { $env:PUB_CACHE = 'D:\dev-tools\pub-cache' }
$flutter = if (Get-Command flutter -ErrorAction SilentlyContinue) { 'flutter' } else { 'D:\dev-tools\flutter-sdk\flutter\bin\flutter.bat' }
Push-Location "$root\app"
try {
  & $flutter build web --release --no-web-resources-cdn --no-wasm-dry-run --output build/web-release "--dart-define=API_BASE=$Api" "--dart-define=WEB_BASE=$Web"
  if ($LASTEXITCODE) { throw 'Build web thất bại' }
  if ((Get-Content build/web-release/main.dart.js -Raw) -match 'localhost:8080') { throw 'Bản build còn trỏ về localhost' }
  New-Item -ItemType Directory -Force "$root\dist-release" | Out-Null
  Compress-Archive -Path build/web-release/* -DestinationPath "$root\dist-release\web-release.zip" -Force
  "Xong: dist-release\web-release.zip"
} finally { Pop-Location }

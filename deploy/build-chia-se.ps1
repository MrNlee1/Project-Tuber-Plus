# Build bản web để chia sẻ bằng deploy/chia-se.mjs: web và API chung một địa chỉ nên link nào cũng chạy.
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
if (-not $env:PUB_CACHE) { $env:PUB_CACHE = 'D:\dev-tools\pub-cache' }
$flutter = if (Get-Command flutter -ErrorAction SilentlyContinue) { 'flutter' } else { 'D:\dev-tools\flutter-sdk\flutter\bin\flutter.bat' }
Push-Location "$root\app"
try {
  & $flutter build web --release --no-web-resources-cdn --no-wasm-dry-run --output build/web-share "--dart-define=API_BASE=/api"
  if ($LASTEXITCODE) { throw 'Build web thất bại' }
  if ((Get-Content build/web-share/main.dart.js -Raw) -match 'localhost:8080') { throw 'Bản build còn trỏ về localhost' }
  "Xong: app\build\web-share"
} finally { Pop-Location }

# Build bản web để chia sẻ bằng deploy/chia-se.mjs: web và API chung một địa chỉ nên link nào cũng chạy.
# -Ra web-thu: dựng ra thư mục khác để kiểm thử trước, không đụng bản đang chia sẻ.
param([ValidatePattern('^web-[a-z]+$')][string]$Ra = 'web-share')
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
if (-not $env:PUB_CACHE) { $env:PUB_CACHE = 'D:\dev-tools\pub-cache' }
$flutter = if (Get-Command flutter -ErrorAction SilentlyContinue) { 'flutter' } else { 'D:\dev-tools\flutter-sdk\flutter\bin\flutter.bat' }
Push-Location "$root\app"
try {
  & $flutter build web --release --no-web-resources-cdn --no-wasm-dry-run --output build/$Ra "--dart-define=API_BASE=/api"
  if ($LASTEXITCODE) { throw 'Build web thất bại' }
  if ((Get-Content build/$Ra/main.dart.js -Raw) -match 'localhost:8080') { throw 'Bản build còn trỏ về localhost' }
  "Xong: app\build\$Ra"
} finally { Pop-Location }

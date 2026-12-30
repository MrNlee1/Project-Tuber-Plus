# Hỏi khóa YouTube Data API (không hiện khi gõ) và lưu vào backend\.env. File này không được đưa vào git.
param([Security.SecureString]$Khoa, [string]$File = "$PSScriptRoot\..\backend\.env")
$ErrorActionPreference = 'Stop'
if (-not $Khoa) { $Khoa = Read-Host 'Dán khóa YouTube Data API rồi nhấn Enter' -AsSecureString }
$k = (New-Object Net.NetworkCredential('', $Khoa)).Password.Trim()
if ($k -notmatch '^[\w.\-]{20,200}$') { Write-Host 'Khóa không đúng dạng. Hãy sao chép lại trong Google Cloud Console.' -ForegroundColor Yellow; exit 1 }
$File = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($File)
$lines = @(); if (Test-Path $File) { $lines = @([IO.File]::ReadAllLines($File) | Where-Object { $_ -notmatch '^\s*YOUTUBE_API_KEY\s*=' }) }
[IO.File]::WriteAllLines($File, [string[]]($lines + "YOUTUBE_API_KEY=$k"))
Write-Host 'Đã lưu khóa.' -ForegroundColor Green

# Vị trí là số thô app gửi cho Windows (mỗi 5 giây), không nội suy, để phát hiện được video bị đứng.
# Thử bản Windows đã build: phát, thu nhỏ, điều khiển qua hệ thống media, khôi phục. Kết quả vào evidence/windows.
param([string]$Exe="$PSScriptRoot\..\app\build\windows\x64\runner\Release\tuber_plus.exe",[string]$Api='http://localhost:8080')
$ev=(New-Item -ItemType Directory -Force "$PSScriptRoot\..\evidence\windows").FullName
$items=(Invoke-RestMethod "$Api/feed?limit=24").items; $id=($items|Where-Object{$_.durationS -ge 40}|Select-Object -First 1).id
Add-Type -AssemblyName System.Drawing
Add-Type @"
using System;using System.Runtime.InteropServices;
public class TW{[DllImport("user32.dll")]public static extern bool GetWindowRect(IntPtr h,out R r);[DllImport("user32.dll")]public static extern bool PrintWindow(IntPtr h,IntPtr dc,uint f);[DllImport("user32.dll")]public static extern bool ShowWindow(IntPtr h,int n);[DllImport("user32.dll")]public static extern bool IsIconic(IntPtr h);[DllImport("user32.dll")]public static extern bool PostMessage(IntPtr h,uint m,IntPtr w,IntPtr l);public struct R{public int L,T,Rt,B;}}
"@
function Save-Shot($h,$f){$r=New-Object TW+R;[void][TW]::GetWindowRect($h,[ref]$r);$b=New-Object Drawing.Bitmap ($r.Rt-$r.L),($r.B-$r.T);$g=[Drawing.Graphics]::FromImage($b);$dc=$g.GetHdc();[void][TW]::PrintWindow($h,$dc,2);$g.ReleaseHdc($dc);$b.Save("$ev\$f")}
function Get-Pos($l){if($l -match '\| ([\d.,]+)/'){[double]($Matches[1] -replace ',','.')}else{-1}}
$chk={param($a) powershell -NoProfile -ExecutionPolicy Bypass -File "$PSScriptRoot\smtc-check.ps1" $a}
$log=New-Object Collections.ArrayList; $bad=0
function Test-That($name,$cond,$note){if(-not $cond){$script:bad++};$l="$(if($cond){'ĐẠT '}else{'LỖI '}) $name | $note";[void]$log.Add($l);$l}
[void]$log.Add("Windows $([Environment]::OSVersion.Version), $(Get-Date -Format s)")
$p=Start-Process $Exe -ArgumentList "/watch/$id" -PassThru
try{
  Start-Sleep 9;$p.Refresh();$h=$p.MainWindowHandle
  $a=& $chk read;Save-Shot $h '01-xem-video.png';Test-That 'T04 Video chạy' ((Get-Pos $a) -gt 1) $a
  [void][TW]::ShowWindow($h,6);Start-Sleep 1;$a=& $chk read;Start-Sleep 6;$b=& $chk read
  Test-That 'T05 Thu nhỏ cửa sổ vẫn phát' ([TW]::IsIconic($h) -and (Get-Pos $b) -ge (Get-Pos $a)+4) "$a -> $b"
  $a=& $chk pause;Start-Sleep 2;$b=& $chk read
  Test-That 'T08 Lệnh tạm dừng từ hệ thống' ($b -match 'Paused' -and [math]::Abs((Get-Pos $b)-(Get-Pos $a)) -lt 0.6) "$a -> $b"
  $a=& $chk forward;Test-That 'T08 Lệnh tua tới từ hệ thống' ((Get-Pos $a) -ge (Get-Pos $b)+8) $a
  $a=& $chk play;Start-Sleep 6;$b=& $chk read;Test-That 'T08 Lệnh phát từ hệ thống' ($b -match 'Playing' -and (Get-Pos $b) -gt (Get-Pos $a)) $b
  [void][TW]::ShowWindow($h,4);Start-Sleep 1;Save-Shot $h '02-khoi-phuc.png'
  $p.Refresh();$c=$p.CPU;Start-Sleep 3;$p.Refresh();[void]$log.Add("RAM $([math]::Round($p.WorkingSet64/1MB)) MB, CPU khi phát 720p: $([math]::Round(($p.CPU-$c)/3*100/[Environment]::ProcessorCount,1))% của $([Environment]::ProcessorCount) luồng")
}finally{Stop-Process -Id $p.Id -ErrorAction SilentlyContinue}
$log[-1];$log|Out-File "$ev\kiem-thu.txt" -Encoding utf8;exit $bad

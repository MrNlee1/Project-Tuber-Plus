# Bấm nút Picture-in-Picture trong app Windows và đo cửa sổ. Giả định cửa sổ mặc định 1280x720.
$exe="$PSScriptRoot\..\app\build\windows\x64\runner\Release\tuber_plus.exe";$ev="$PSScriptRoot\..\evidence\windows"
$id=((Invoke-RestMethod 'http://localhost:8080/feed?limit=24').items|Where-Object{$_.durationS -ge 40}|Select-Object -First 1).id
Add-Type -AssemblyName System.Drawing
Add-Type @"
using System;using System.Runtime.InteropServices;
public class PW{[DllImport("user32.dll")]public static extern bool ShowWindow(IntPtr h,int n);[DllImport("user32.dll")]public static extern bool SetProcessDPIAware();[DllImport("user32.dll")]public static extern uint GetDpiForWindow(IntPtr h);[DllImport("user32.dll")]public static extern bool GetWindowRect(IntPtr h,out R r);[DllImport("user32.dll")]public static extern bool PrintWindow(IntPtr h,IntPtr dc,uint f);[DllImport("user32.dll")]public static extern bool PostMessage(IntPtr h,uint m,IntPtr w,IntPtr l);[DllImport("user32.dll")]public static extern IntPtr FindWindowEx(IntPtr p,IntPtr a,string c,string t);[DllImport("user32.dll")]public static extern int GetWindowLong(IntPtr h,int i);public struct R{public int L,T,Rt,B;}
public static void Click(IntPtr h,int x,int y){var l=(IntPtr)((y<<16)|x);PostMessage(h,0x200,IntPtr.Zero,l);System.Threading.Thread.Sleep(500);PostMessage(h,0x200,IntPtr.Zero,(IntPtr)((y<<16)|(x+1)));System.Threading.Thread.Sleep(200);PostMessage(h,0x201,(IntPtr)1,l);System.Threading.Thread.Sleep(60);PostMessage(h,0x202,IntPtr.Zero,l);}}
"@
[void][PW]::SetProcessDPIAware()
function Get-Box($h){$r=New-Object PW+R;[void][PW]::GetWindowRect($h,[ref]$r);[pscustomobject]@{W=$r.Rt-$r.L;H=$r.B-$r.T;Top=([PW]::GetWindowLong($h,-20) -band 8) -ne 0}}
function Save-Shot($h,$f){$b0=Get-Box $h;$b=New-Object Drawing.Bitmap $b0.W,$b0.H;$g=[Drawing.Graphics]::FromImage($b);$dc=$g.GetHdc();[void][PW]::PrintWindow($h,$dc,2);$g.ReleaseHdc($dc);$b.Save("$ev\$f")}
$p=Start-Process $exe -ArgumentList "/watch/$id" -PassThru
try{Start-Sleep 9;$p.Refresh();$h=$p.MainWindowHandle;[void][PW]::ShowWindow($h,4);Start-Sleep 1;$c=[PW]::FindWindowEx($h,[IntPtr]::Zero,'FLUTTERVIEW',[NullString]::Value);if($c -eq [IntPtr]::Zero){throw 'Không thấy cửa sổ Flutter'}
$k=[PW]::GetDpiForWindow($h)/96;$a=Get-Box $h;[PW]::Click($c,[int](500*$k),[int](200*$k));Start-Sleep 1;[PW]::Click($c,[int](756*$k),[int](383*$k));Start-Sleep 2;$b=Get-Box $h;$m=powershell -NoProfile -ExecutionPolicy Bypass -File "$PSScriptRoot\smtc-check.ps1" play;Start-Sleep 2;Save-Shot $h '03-pip.png';$b1=[Drawing.Bitmap]::FromFile("$ev\03-pip.png");$lit=0;for($x=20;$x -lt $b1.Width-20;$x+=20){for($y=20;$y -lt $b1.Height-20;$y+=20){$q=$b1.GetPixel($x,$y);if($q.R+$q.G+$q.B -gt 60){$lit++}}};$b1.Dispose()
$ok=$a.W -gt 1000 -and $lit -gt 50 -and $b.W -gt 200 -and $b.W -lt 500*$k -and $b.H -lt 300*$k -and $b.Top -and $m -match 'Playing'
$l="$(if($ok){'ĐẠT '}else{'LỖI '}) T06 PiP Windows: $($a.W)x$($a.H) -> $($b.W)x$($b.H), tỉ lệ màn hình $($k*100)%, luôn nổi: $($b.Top), điểm ảnh sáng: $lit | $m"
$l|Out-File "$ev\kiem-thu-pip.txt" -Encoding utf8;$l;exit [int](-not $ok)}finally{Stop-Process -Id $p.Id -ErrorAction SilentlyContinue}

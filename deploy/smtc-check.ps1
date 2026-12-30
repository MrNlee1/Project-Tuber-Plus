# Đọc phiên media mà Windows đang thấy và tùy chọn gửi lệnh như phím media/tai nghe Bluetooth.
param([ValidateSet('read','play','pause','forward')][string]$Action='read')
Add-Type -AssemblyName System.Runtime.WindowsRuntime
$asTask=([System.WindowsRuntimeSystemExtensions].GetMethods()|Where-Object{$_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1'})[0]
function Wait-Op($op,$type){$t=$asTask.MakeGenericMethod($type).Invoke($null,@($op));[void]$t.Wait(5000);$t.Result}
$M=[Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager,Windows.Media.Control,ContentType=WindowsRuntime]
$P=[Windows.Media.Control.GlobalSystemMediaTransportControlsSessionMediaProperties,Windows.Media.Control,ContentType=WindowsRuntime]
$mgr=Wait-Op ($M::RequestAsync()) $M
$s=$mgr.GetSessions()|Where-Object{$_.SourceAppUserModelId -match 'tuber'}|Select-Object -First 1
if(-not $s){'Không có phiên media của TuBer Plus';$mgr.GetSessions()|ForEach-Object{"khác: $($_.SourceAppUserModelId)"};exit 1}
switch($Action){'play'{[void](Wait-Op ($s.TryPlayAsync()) ([bool]))}'pause'{[void](Wait-Op ($s.TryPauseAsync()) ([bool]))}'forward'{[void](Wait-Op ($s.TryFastForwardAsync()) ([bool]))}}
if($Action -ne 'read'){Start-Sleep -Milliseconds 1500}
$i=Wait-Op ($s.TryGetMediaPropertiesAsync()) $P;$t=$s.GetTimelineProperties()
"$Action | $($i.Title) | $($i.Subtitle) | $($s.GetPlaybackInfo().PlaybackStatus) | $($t.Position.TotalSeconds.ToString('0.0'))/$($t.EndTime.TotalSeconds.ToString('0.0'))s"

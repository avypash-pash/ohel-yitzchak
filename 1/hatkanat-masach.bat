@echo off
powershell -NoProfile -ExecutionPolicy Bypass -Command "$t=Get-Content -LiteralPath '%~f0' -Raw -Encoding UTF8; Invoke-Expression ($t -split ('#'+'PS#'),2)[1]"
exit /b
#PS#

# מתקין את הלוח של בית הכנסת על מחשב המסך: אייקון, פתיחה לבד בהדלקה, ושומר שפותח את הלוח שוב אם סגרו אותו
Add-Type -AssemblyName System.Windows.Forms, Microsoft.VisualBasic
$title = 'לוח בית הכנסת אוהל יצחק'
$nl = [Environment]::NewLine
function Say($m) { [void][System.Windows.Forms.MessageBox]::Show($m, $title, 'OK', 'Information', 'Button1', 'RtlReading, RightAlign') }

$browser = @(
  "$env:ProgramFiles\Google\Chrome\Application\chrome.exe",
  "${env:ProgramFiles(x86)}\Google\Chrome\Application\chrome.exe",
  "$env:LOCALAPPDATA\Google\Chrome\Application\chrome.exe",
  "${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe",
  "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe"
) | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
if (-not $browser) { Say 'לא נמצא Chrome או Edge במחשב הזה. התקינו Chrome והפעילו את הקובץ שוב.'; return }

$url = [Microsoft.VisualBasic.Interaction]::InputBox('הדביקו כאן את קישור המסך מההגדרות (חיבור המסך). אפשר גם להשאיר כמו שזה וללחוץ OK, אבל אז לא תגיע הודעה כשסוגרים את הלוח.', $title, 'https://oel.cip-pc.com/1/')
$url = $url.Trim()
if (-not $url) { return }
if ($url -notmatch '^https://oel\.cip-pc\.com/1/?(\?masach=([A-Za-z0-9_-]+))?$') { Say 'הקישור לא נראה נכון. הפעילו את הקובץ שוב והדביקו את הקישור המלא.'; return }
$key = "$($Matches[2])"

$code = [Microsoft.VisualBasic.Interaction]::InputBox('בחרו קוד יציאה, לפחות 4 ספרות או אותיות.' + $nl + $nl + 'כשסוגרים את הלוח הוא נפתח שוב לבד. רק מי שיודע את הקוד יוכל להשאיר אותו סגור.' + $nl + $nl + 'אפשר להשאיר ריק, ואז כל אחד יוכל לסגור.', $title, '').Trim()
if ($code -and $code.Length -lt 4) { Say 'הקוד קצר מדי. הפעילו את הקובץ שוב ובחרו לפחות 4 תווים.'; return }

$dir = Join-Path $env:LOCALAPPDATA 'LuachOel-shomer'
$script = Join-Path $dir 'shomer.ps1'
$data = Join-Path $env:LOCALAPPDATA 'LuachOel'
try { [void](New-Item -ItemType Directory -Force -Path $dir) } catch { Say ('לא ניתן ליצור תיקייה להתקנה.' + $nl + $_.Exception.Message); return }

# עוצרים את מה שפועל מהתקנה קודמת. לא נוגעים בחלונות אחרים של הדפדפן
Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction SilentlyContinue | Where-Object { $_.ProcessId -ne $PID -and $_.CommandLine -like '*LuachOel-shomer*' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
Get-CimInstance Win32_Process -Filter "Name='chrome.exe' OR Name='msedge.exe'" -ErrorAction SilentlyContinue | Where-Object { $_.CommandLine -like ('*' + $data + '*') } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
Remove-Item -LiteralPath (Join-Path $dir 'sagur') -Force -ErrorAction SilentlyContinue

$hash = ''; $salt = [Guid]::NewGuid().ToString('N')
if ($code) { $sha = [Security.Cryptography.SHA256]::Create(); $hash = [Convert]::ToBase64String($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($salt + $code))) }
$cfg = @{ browser = $browser; url = $url; data = $data; key = $key; salt = $salt; hash = $hash } | ConvertTo-Json

$shomer = @'
# שומר על הלוח: פותח אותו, ואם סגרו אותו פותח שוב ומדווח לגבאי
param([switch]$Test)
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
$dir = $PSScriptRoot
$cfg = Get-Content -LiteralPath (Join-Path $dir 'cfg.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$hold = Join-Path $dir 'sagur'
# לחיצה על האייקון תמיד פותחת את הלוח, גם אם השאירו אותו סגור
Remove-Item -LiteralPath $hold -Force -ErrorAction SilentlyContinue
$first = $false
$mutex = New-Object System.Threading.Mutex($true, 'LuachOelShomer', [ref]$first)
if (-not $first) { return }

[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
$queue = New-Object System.Collections.ArrayList
function Note($what) { if ($cfg.key) { [void]$queue.Add(@{ t = [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds(); w = $what }) } }
function Send-Notes {
  while ($queue.Count) {
    $n = $queue[0]
    $body = '{"fields":{"t":{"integerValue":"' + $n.t + '"},"w":{"stringValue":"' + $n.w + '"}}}'
    try { [void](Invoke-RestMethod -Method Post -TimeoutSec 15 -ContentType 'application/json' -Body $body -Uri ('https://firestore.googleapis.com/v1/projects/ohel-yitzchak/databases/(default)/documents/evt/' + $cfg.key + '/l')) }
    catch { if ([DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds() - $n.t -lt 864e5) { return } }
    $queue.RemoveAt(0)
  }
}
function Get-Board {
  Get-CimInstance Win32_Process -Filter "Name='chrome.exe' OR Name='msedge.exe'" -ErrorAction SilentlyContinue |
    Where-Object { $_.CommandLine -like ('*' + $cfg.data + '"*') -and $_.CommandLine -notlike '*--type=*' } | Select-Object -First 1
}
function Open-Board {
  $a = '--kiosk "' + $cfg.url + '" --user-data-dir="' + $cfg.data + '" --no-first-run --no-default-browser-check --disable-session-crashed-bubble --disable-pinch --autoplay-policy=no-user-gesture-required --disable-features=Translate,CalculateNativeWinOcclusion --disable-backgrounding-occluded-windows --disable-renderer-backgrounding --disable-background-timer-throttling --disable-background-mode'
  Start-Process -FilePath $cfg.browser -ArgumentList $a
}
# מחכה שהחלון של הלוח יופיע, ושם אותו מעל הכול. מחזיר $false אם אחרי חצי דקה אין חלון
function Show-Board($id) {
  $sh = New-Object -ComObject WScript.Shell
  for ($i = 0; $i -lt 30; $i++) {
    Start-Sleep -Seconds 1
    $q = Get-Process -Id $id -ErrorAction SilentlyContinue
    if (-not $q) { return $false }
    if ($q.MainWindowHandle -ne [IntPtr]::Zero) { Start-Sleep -Seconds 1; [void]$sh.AppActivate([int]$id); return $true }
  }
  return $false
}
function Test-Code($c) {
  if (-not $cfg.hash) { return $true }
  $sha = [Security.Cryptography.SHA256]::Create()
  [Convert]::ToBase64String($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($cfg.salt + $c.Trim()))) -eq $cfg.hash
}
# חלון קטן אחרי סגירה. מחזיר: open, stay או down (המחשב נכבה)
function Ask-User {
  $script:answer = 'open'; $script:left = 15
  $f = New-Object System.Windows.Forms.Form
  $f.Text = 'לוח בית הכנסת'; $f.RightToLeft = 'Yes'; $f.RightToLeftLayout = $true; $f.TopMost = $true; $f.StartPosition = 'CenterScreen'
  $f.FormBorderStyle = 'FixedDialog'; $f.MaximizeBox = $false; $f.MinimizeBox = $false; $f.ClientSize = New-Object System.Drawing.Size(520, 250)
  $f.Font = New-Object System.Drawing.Font('Segoe UI', 14)
  $l = New-Object System.Windows.Forms.Label; $l.SetBounds(20, 18, 480, 60); $l.TextAlign = 'MiddleCenter'
  $o = New-Object System.Windows.Forms.Button; $o.Text = 'לפתוח עכשיו'; $o.SetBounds(130, 84, 260, 50)
  $x = New-Object System.Windows.Forms.TextBox; $x.UseSystemPasswordChar = $true; $x.SetBounds(270, 170, 220, 36); $x.Visible = [bool]$cfg.hash
  $h = New-Object System.Windows.Forms.Label; $h.Text = 'קוד יציאה'; $h.SetBounds(270, 142, 220, 28); $h.Visible = [bool]$cfg.hash
  $s = New-Object System.Windows.Forms.Button; $s.Text = 'להשאיר סגור'; $s.SetBounds(30, 166, 220, 44)
  $tick = { $l.Text = 'הלוח נסגר. הוא ייפתח שוב בעוד ' + $script:left + ' שניות.' }
  & $tick
  $t = New-Object System.Windows.Forms.Timer; $t.Interval = 1000
  $t.Add_Tick({ $script:left--; if ($script:left -le 0) { $f.Close() } else { & $tick } })
  $o.Add_Click({ $script:answer = 'open'; $f.Close() })
  $x.Add_TextChanged({ $script:left = 30 })
  $s.Add_Click({ if (Test-Code $x.Text) { $script:answer = 'stay'; $f.Close() } else { $l.Text = 'הקוד לא נכון.'; $x.SelectAll(); [void]$x.Focus(); $script:left = 20 } })
  $f.Add_FormClosing({ param($a, $e) if ("$($e.CloseReason)" -in 'WindowsShutDown', 'TaskManagerClosing') { $script:answer = 'down' } })
  $f.AcceptButton = $o
  $f.Controls.AddRange(@($l, $o, $h, $x, $s))
  $f.Add_Shown({ $f.Activate(); [void]$o.Focus(); $t.Start() })
  [void]$f.ShowDialog(); $t.Stop(); $f.Dispose()
  $script:answer
}
# הגבאי יכול לבקש מרחוק להפעיל את הלוח מחדש. בודקים פעם ב-45 שניות
$script:cmd = $null; $script:next = [DateTime]::MinValue
function Test-Restart {
  if ([DateTime]::UtcNow -lt $script:next) { return $false }
  $script:next = [DateTime]::UtcNow.AddSeconds(45)
  try { $c = (Invoke-RestMethod -TimeoutSec 15 -Uri 'https://firestore.googleapis.com/v1/projects/ohel-yitzchak/databases/(default)/documents/board/cmd').fields.j.stringValue | ConvertFrom-Json }
  catch { if ($null -eq $script:cmd -and [int]$_.Exception.Response.StatusCode -eq 404) { $script:cmd = 0 }; return $false }
  $t = [long]$c.t
  if ($null -eq $script:cmd) { $script:cmd = $t; return $false }
  if ($t -le $script:cmd) { return $false }
  $script:cmd = $t
  return ($c.do -eq 'restart')
}
if ($Test) { return }

$bad = 0
while ($true) {
  $p = Get-Board
  if (-not $p) {
    Open-Board
    for ($i = 0; $i -lt 40 -and -not $p; $i++) { Start-Sleep -Milliseconds 750; $p = Get-Board }
    if (-not $p) { Start-Sleep -Seconds 20; continue }
    if (-not (Show-Board $p.ProcessId)) { $bad++; if ($bad -le 3) { Stop-Process -Id $p.ProcessId -Force -ErrorAction SilentlyContinue; Start-Sleep -Seconds 4; continue } }
    $bad = 0
  }
  $remote = $false
  while (Get-Process -Id $p.ProcessId -ErrorAction SilentlyContinue) {
    Start-Sleep -Seconds 2
    if ($queue.Count) { Send-Notes }
    if (Test-Restart) { $remote = $true; Stop-Process -Id $p.ProcessId -Force -ErrorAction SilentlyContinue }
  }
  if ($remote) { Start-Sleep -Seconds 2; continue }
  $a = Ask-User
  if ($a -eq 'down') { return }
  if ($a -eq 'stay') {
    [void](New-Item -ItemType File -Force -Path $hold); Note 'stay'; Send-Notes
    while (Test-Path -LiteralPath $hold) { Start-Sleep -Seconds 1; if (Test-Restart) { Remove-Item -LiteralPath $hold -Force -ErrorAction SilentlyContinue } }
  } else { Note 'close' }
}
'@
try {
  Set-Content -LiteralPath $script -Value $shomer -Encoding UTF8
  Set-Content -LiteralPath (Join-Path $dir 'cfg.json') -Value $cfg -Encoding UTF8
} catch { Say ('ההתקנה לא הצליחה לכתוב קבצים. ייתכן שהאנטי וירוס חוסם.' + $nl + $_.Exception.Message); return }

$ps = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
$options = '-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "' + $script + '"'
$shell = New-Object -ComObject WScript.Shell
function New-Icon($folder) {
  try {
    if (-not $folder -or -not (Test-Path -LiteralPath $folder)) { return $false }
    $tmp = Join-Path $dir 'luach.lnk'
    $s = $shell.CreateShortcut($tmp)
    $s.TargetPath = $ps
    $s.Arguments = $options
    $s.WindowStyle = 7
    $s.IconLocation = "$env:SystemRoot\System32\shell32.dll,15"
    $s.Save()
    $file = Join-Path $folder 'לוח בית הכנסת.lnk'
    try { Copy-Item -LiteralPath $tmp -Destination $file -Force -ErrorAction Stop } catch { $file = Join-Path $folder 'Luach.lnk'; Copy-Item -LiteralPath $tmp -Destination $file -Force -ErrorAction Stop }
    return (Test-Path -LiteralPath $file)
  } catch { return $false }
}
# שולחן העבודה האמיתי, גם כש-OneDrive העביר אותו למקום אחר
$desk = @([Environment]::GetFolderPath('Desktop'), $shell.SpecialFolders.Item('Desktop'), "$env:USERPROFILE\Desktop", "$env:OneDrive\Desktop") | Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -Unique
$okDesk = $false; foreach ($d in $desk) { if (New-Icon $d) { $okDesk = $true } }
if (-not $okDesk) { $okDesk = New-Icon ([Environment]::GetFolderPath('CommonDesktopDirectory')) }
$okMenu = New-Icon ([Environment]::GetFolderPath('Programs'))
$okStart = New-Icon ([Environment]::GetFolderPath('Startup'))
try { Set-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' -Name 'LuachOel' -Value ('"' + $ps + '" ' + $options) -ErrorAction Stop; $okStart = $true } catch { }

# המסך עובד 24 שעות: בלי כיבוי, בלי שינה ובלי שומר מסך
foreach ($k in 'monitor-timeout', 'standby-timeout', 'hibernate-timeout', 'disk-timeout') { powercfg /change "$k-ac" 0; powercfg /change "$k-dc" 0 }
try { Set-ItemProperty -Path 'HKCU:\Control Panel\Desktop' -Name 'ScreenSaveActive' -Value '0' -ErrorAction Stop } catch { }

function YesNo($b) { if ($b) { 'כן' } else { 'לא הצליח' } }
Say ('ההתקנה הסתיימה.' + $nl + $nl +
  'אייקון בשולחן העבודה: ' + (YesNo $okDesk) + $nl +
  'אייקון בתפריט התחל: ' + (YesNo $okMenu) + $nl +
  'פתיחה לבד בהדלקה: ' + (YesNo $okStart) + $nl +
  'הודעה לגבאי כשסוגרים: ' + $(if ($key) { 'כן' } else { 'לא, כי לא הודבק קישור המסך' }) + $nl + $nl +
  'אם סוגרים את הלוח ב-Alt+F4, הוא נפתח שוב לבד אחרי 15 שניות.')
Start-Process -FilePath $ps -ArgumentList $options -WindowStyle Hidden

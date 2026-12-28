@echo off
powershell -NoProfile -ExecutionPolicy Bypass -Command "$t=Get-Content -LiteralPath '%~f0' -Raw -Encoding UTF8; Invoke-Expression ($t -split ('#'+'PS#'),2)[1]"
exit /b
#PS#

# מתקין את הלוח של בית הכנסת על מחשב המסך: אייקון בשולחן העבודה, ופתיחה לבד על כל המסך
Add-Type -AssemblyName System.Windows.Forms, Microsoft.VisualBasic
$title = 'לוח בית הכנסת אוהל יצחק'
function Say($m) { [void][System.Windows.Forms.MessageBox]::Show($m, $title, 'OK', 'Information', 'Button1', 'RtlReading, RightAlign') }

$browser = @(
  "$env:ProgramFiles\Google\Chrome\Application\chrome.exe",
  "${env:ProgramFiles(x86)}\Google\Chrome\Application\chrome.exe",
  "$env:LOCALAPPDATA\Google\Chrome\Application\chrome.exe",
  "${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe",
  "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe"
) | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
if (-not $browser) { Say 'לא נמצא Chrome או Edge במחשב הזה. התקינו Chrome והפעילו את הקובץ שוב.'; return }

$url = [Microsoft.VisualBasic.Interaction]::InputBox('הדביקו כאן את קישור המסך מההגדרות (חיבור המסך). אפשר גם להשאיר כמו שזה וללחוץ OK.', $title, 'https://oel.cip-pc.com/1/')
$url = $url.Trim()
if (-not $url) { return }
if ($url -notmatch '^https://oel\.cip-pc\.com/1/?(\?masach=[A-Za-z0-9_-]+)?$') { Say 'הקישור לא נראה נכון. הפעילו את הקובץ שוב והדביקו את הקישור המלא.'; return }

$options = '--kiosk "' + $url + '" --user-data-dir="' + $env:LOCALAPPDATA + '\LuachOel" --no-first-run --no-default-browser-check --disable-session-crashed-bubble --disable-pinch --autoplay-policy=no-user-gesture-required --disable-features=Translate'
$shell = New-Object -ComObject WScript.Shell
foreach ($place in 'Desktop', 'Startup') {
  $file = Join-Path ([Environment]::GetFolderPath($place)) 'לוח בית הכנסת.lnk'
  $tmp = Join-Path $env:TEMP 'luach-oel.lnk'
  $s = $shell.CreateShortcut($tmp)
  $s.TargetPath = $browser
  $s.Arguments = $options
  $s.IconLocation = "$env:SystemRoot\System32\shell32.dll,15"
  $s.Save()
  Move-Item -LiteralPath $tmp -Destination $file -Force
}

# שהמסך לא יכבה ושהמחשב לא ייכנס למצב שינה
powercfg /change monitor-timeout-ac 0
powercfg /change standby-timeout-ac 0
powercfg /change hibernate-timeout-ac 0

Say ("מוכן." + [Environment]::NewLine + "נוצר אייקון בשולחן העבודה, והלוח ייפתח לבד על כל המסך בכל הדלקה." + [Environment]::NewLine + "ליציאה מהלוח: Alt+F4.")
Start-Process -FilePath $browser -ArgumentList $options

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
param([switch]$Test, [switch]$Oref, [int]$Up)
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
$dir = $PSScriptRoot
$cfg = Get-Content -LiteralPath (Join-Path $dir 'cfg.json') -Raw -Encoding UTF8 | ConvertFrom-Json
# ---- חלון ההתרעות של פיקוד העורף. רץ בנפרד, ונסגר לבד כשהשומר נסגר ----
if ($Oref) {
  $ErrorActionPreference = 'SilentlyContinue'
  [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
  $one = New-Object System.Threading.Mutex($false, 'LuachOelOref')
  try { if (-not $one.WaitOne(9000)) { return } } catch { }
  $oCfg = Join-Path $dir 'oref.json'; $oTest = Join-Path $dir 'oref.test'; $oSt = Join-Path $dir 'oref.st'
  $src = 'https://www.oref.org.il/warningMessages/alert/alerts.json'
  function Ms { [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds() }
  # מה פיקוד העורף מפרסם ברגע זה. קובץ ריק פירושו שאין התרעה
  function Read-Alert {
    $r = @{ ok = $false; a = $null }
    try {
      $q = [Net.HttpWebRequest]::Create($src); $q.Timeout = 4000; $q.ReadWriteTimeout = 4000; $q.Referer = 'https://www.oref.org.il/'; $q.UserAgent = 'Mozilla/5.0'
      $q.Headers.Add('X-Requested-With', 'XMLHttpRequest'); $q.Headers.Add('Cache-Control', 'no-cache'); $q.AutomaticDecompression = 'GZip, Deflate'
      $p = $q.GetResponse(); $m = New-Object IO.MemoryStream; $p.GetResponseStream().CopyTo($m); $p.Close(); $b = $m.ToArray()
      $t = if ($b.Length -ge 2 -and $b[0] -eq 255 -and $b[1] -eq 254) { [Text.Encoding]::Unicode.GetString($b) } else { [Text.Encoding]::UTF8.GetString($b) }
      $t = $t.Replace([string][char]0xFEFF, '').Replace([string][char]0, '').Trim()
      if (-not $t) { $r.ok = $true; return $r }
      if ($t[0] -ne '{' -and $t[0] -ne '[') { return $r }
      $o = $t | ConvertFrom-Json -ErrorAction Stop; $r.ok = $true
      if ($o.data) { $r.a = $o }
    } catch { }
    $r
  }
  function Plain($x) { ("$x" -replace '[\u05f3\u2019''`]', "'" -replace '[\u05f4\u201d"]', '"' -replace '\s+', ' ').Trim() }
  function Is-Here($a, $city) {
    $l = @($a.data | ForEach-Object { "$_" -split ',' } | ForEach-Object { Plain $_ })
    # גם אזור בתוך העיר, כמו ״בני ברק - מערב״
    foreach ($c in @($city) + 'כל הארץ', 'ברחבי הארץ') { $c = Plain $c; if ($c) { foreach ($x in $l) { if ($x -eq $c -or $x.StartsWith("$c - ")) { return $true } } } }
    $false
  }
  function Get-Kind($a) {
    $c = 0; [void][int]::TryParse("$($a.cat)", [ref]$c); $t = "$($a.title) $($a.desc)"
    if ($c -eq 13 -or $t -match 'האירוע הסתיים|הסתיים האירוע|ניתן לצאת') { return 'end' }
    if ($c -eq 14 -or $t -match 'בדקות הקרובות|הנחיה מקדימה|צפויות להתקבל') { return 'pre' }
    if ($c -eq 10) { return 'info' }
    'red'
  }
  # השעות שהגבאי קבע. מחזיר האם לפעול עכשיו, והאם עם צליל
  function Get-Hours($k) {
    $r = @{ on = $false; snd = $false }; if (-not $k.on) { return $r }
    $n = Ms; foreach ($w in $k.q) { if ($n -ge [long]$w[0] -and $n -lt [long]$w[1]) { return $r } }
    try { $d = [TimeZoneInfo]::ConvertTimeBySystemTimeZoneId([DateTime]::UtcNow, 'Israel Standard Time') } catch { $d = Get-Date }
    $h = $d.Hour * 60 + $d.Minute; $w1 = [int]$d.DayOfWeek; $w0 = ($w1 + 6) % 7
    foreach ($w in $k.win) {
      $f = [int]$w.f; $t = [int]$w.t; $days = @($w.d | ForEach-Object { [int]$_ })
      $in = if ($f -le $t) { $days -contains $w1 -and $h -ge $f -and $h -le $t } else { ($days -contains $w1 -and $h -ge $f) -or ($days -contains $w0 -and $h -le $t) }
      if ($in) { $r.on = $true; if ($w.s) { $r.snd = $true } }
    }
    $r
  }
  # צליל שנוצר כאן. הוא שונה בכוונה מהאזעקה עצמה
  function New-Sound($notes, $vol) {
    $rate = 8000; $pcm = New-Object System.Collections.Generic.List[byte]
    foreach ($n in $notes) {
      $c = [int]($rate * $n[1]); $k = 2 * [Math]::PI * $n[0] / $rate; $amp = 32000 * $vol / 100
      for ($i = 0; $i -lt $c; $i++) { $e = [Math]::Min([double]1, [double]([Math]::Min($i, $c - $i) / 80)); $v = [int16]($(if ($n[0]) { [Math]::Sin($k * $i) * $amp * $e } else { 0 })); $pcm.AddRange([BitConverter]::GetBytes($v)) }
    }
    $u = [Text.Encoding]::ASCII; $m = New-Object IO.MemoryStream; $w = New-Object IO.BinaryWriter($m)
    $w.Write($u.GetBytes('RIFF')); $w.Write([int](36 + $pcm.Count)); $w.Write($u.GetBytes('WAVEfmt ')); $w.Write([int]16); $w.Write([int16]1); $w.Write([int16]1)
    $w.Write([int]$rate); $w.Write([int]($rate * 2)); $w.Write([int16]2); $w.Write([int16]16); $w.Write($u.GetBytes('data')); $w.Write([int]$pcm.Count); $w.Write($pcm.ToArray()); $w.Flush()
    , $m.ToArray()
  }
  $script:play = $null; $script:hush = 0; $script:snds = @{}
  function Start-Sound($kind, $vol, $secs) {
    Stop-Sound; if ($vol -le 0) { return }
    $key = "$kind$vol"
    if (-not $script:snds[$key]) { $script:snds[$key] = New-Sound $(if ($kind -eq 'red') { @(880, 0.35), @(620, 0.35), @(880, 0.35), @(620, 0.35), @(0, 0.3) } elseif ($kind -eq 'end') { @(523, 0.35), @(659, 0.35), @(784, 0.6) } else { @(740, 0.3), @(0, 0.15), @(740, 0.3), @(0, 0.9) }) $vol }
    $script:play = New-Object System.Media.SoundPlayer((New-Object IO.MemoryStream(, [byte[]]$script:snds[$key])))
    if ($secs) { $script:play.PlayLooping(); $script:hush = (Ms) + $secs * 1000 } else { $script:play.Play(); $script:hush = 0 }
  }
  function Stop-Sound { if ($script:play) { $script:play.Stop(); $script:play = $null }; $script:hush = 0 }
  # מסך מלא, על כל המסכים המחוברים
  $script:forms = @(); $script:shut = $false
  function Hide-Alert { $script:own = $true; foreach ($f in $script:forms) { if (-not $f.IsDisposed) { $f.Close(); $f.Dispose() } }; $script:forms = @(); $script:own = $false; Stop-Sound }
  function Show-Alert($kind, $tag, $title, $city, $desc) {
    Hide-Alert; $script:shut = $false
    $back = switch ($kind) { 'red' { @(190, 0, 28) } 'end' { @(20, 105, 56) } default { @(186, 78, 0) } }
    $bg = [Drawing.Color]::FromArgb($back[0], $back[1], $back[2])
    foreach ($s in [Windows.Forms.Screen]::AllScreens) {
      $b = $s.Bounds; $W = $b.Width; $H = $b.Height
      $f = New-Object Windows.Forms.Form
      $f.FormBorderStyle = 'None'; $f.StartPosition = 'Manual'; $f.ShowInTaskbar = $false; $f.TopMost = $true; $f.BackColor = $bg; $f.Bounds = $b; $f.Text = 'פיקוד העורף'
      $rows = @(@($tag, 0.04, 0.12, 0.085, $true), @($title, 0.19, 0.33, 0.17, $true), @($city, 0.53, 0.13, 0.1, $true), @($desc, 0.68, 0.18, 0.07, $false), @('המידע מאתר פיקוד העורף. המסך הוא תוספת בלבד, ולא מחליף את האזעקה ואת האפליקציה.', 0.91, 0.07, 0.026, $false))
      foreach ($x in $rows) {
        if (-not $x[0]) { continue }
        $len = [Math]::Max(1, "$($x[0])".Length); $room = $x[2] * $H; $px = $x[3] * $H
        # מקטינים עד שהשורות נכנסות לגובה
        while ($px -gt 14 -and [Math]::Ceiling($len * $px * 0.56 / ($W * 0.9)) * $px * 1.4 -gt $room) { $px *= 0.94 }
        $l = New-Object Windows.Forms.Label
        $l.AutoSize = $false; $l.UseMnemonic = $false; $l.RightToLeft = 'Yes'; $l.TextAlign = 'MiddleCenter'; $l.Text = "$($x[0])"; $l.ForeColor = [Drawing.Color]::White; $l.BackColor = $bg
        $l.Font = New-Object Drawing.Font('Segoe UI', [single]$px, $(if ($x[4]) { [Drawing.FontStyle]::Bold } else { [Drawing.FontStyle]::Regular }), [Drawing.GraphicsUnit]::Pixel)
        $l.SetBounds([int]($W * 0.03), [int]($x[1] * $H), [int]($W * 0.94), [int]$room)
        if ($x[1] -eq 0.04) { $l.BackColor = [Drawing.Color]::White; $l.ForeColor = $bg }
        $f.Controls.Add($l)
      }
      $f.Add_FormClosed({ if (-not $script:own) { $script:shut = $true } })
      $f.Show(); $script:forms += $f
    }
  }
  function Wait-Ms($ms) { $e = (Ms) + $ms; while ((Ms) -lt $e) { [Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 50 } }

  $k = $null; $stamp = ''; $cur = $null; $ok = 0; $said = 0; $next = 0; $gone = ''
  while ($true) {
    if ($Up -and -not (Get-Process -Id $Up)) { break }
    $i = Get-Item -LiteralPath $oCfg
    if ("$($i.LastWriteTimeUtc.Ticks)" -ne $stamp) { $stamp = "$($i.LastWriteTimeUtc.Ticks)"; try { $k = [IO.File]::ReadAllText($oCfg) | ConvertFrom-Json } catch { }; $next = 0; $said = 0 }
    $hr = Get-Hours $k; $n = Ms; $vol = [int]$k.vol
    if (Test-Path -LiteralPath $oTest) {
      $how = [IO.File]::ReadAllText($oTest); Remove-Item -LiteralPath $oTest -Force
      if (-not $cur) { $cur = @{ kind = 'test'; until = $n + 15000; id = '' }; Show-Alert 'red' 'ניסיון בלבד' 'אין התרעה עכשיו' ('כך תיראה התרעה ב' + (@($k.city) -join ', ')) 'הלוח חוזר לבד בעוד כמה שניות'; if ($how -eq 's') { Start-Sound 'red' $vol 5 } }
    }
    if ($n -ge $next) {
      $r = Read-Alert; $n = Ms; $next = $n + $(if ($hr.on -or $cur) { if ($r.ok) { 2000 } else { 5000 } } else { 60000 }); if ($r.ok) { $ok = $n }
      if ($n - $said -gt 20000) { $said = $n; [IO.File]::WriteAllText($oSt, "$ok $n") }
      $a = $r.a
      if ($a -and (Is-Here $a $k.city)) {
        $kind = Get-Kind $a; $id = "$($a.id)|$($a.title)"; $real = $cur -and $cur.kind -ne 'test'
        if ($kind -eq 'end') {
          if ($real -and $cur.kind -ne 'end') { $cur = @{ kind = 'end'; until = $n + 45000; id = $id }; Show-Alert 'end' '' "$($a.title)" (@($k.city) -join ', ') "$($a.desc)"; if ($hr.snd) { Start-Sound 'end' $vol 0 } }
        } elseif ($real -and $cur.id -eq $id) { $cur.until = $n + $cur.keep }
        elseif (($hr.on -or $real) -and $id -ne $gone -and -not ($real -and $cur.kind -eq 'red' -and $kind -ne 'red')) {
          $keep = if ($kind -eq 'red') { 900000 } else { 1200000 }; $cur = @{ kind = $kind; until = $n + $keep; id = $id; keep = $keep }
          $drill = if ("$($a.title)" -match 'תרגיל' -or [int]("0$($a.cat)" -replace '\D', '') -gt 100) { 'תרגיל' } else { '' }
          Show-Alert $kind $drill "$($a.title)" (@($k.city) -join ', ') "$($a.desc)"
          if ($hr.snd) { if ($kind -eq 'red') { Start-Sound 'red' $vol 30 } else { Start-Sound 'pre' $vol 6 } }
        }
      }
    }
    if ($script:shut -and $cur) { $gone = $cur.id; $cur = $null; Hide-Alert }
    if ($cur -and (Ms) -ge $cur.until) { $cur = $null; Hide-Alert }
    if ($script:hush -and (Ms) -ge $script:hush) { Stop-Sound }
    Wait-Ms 400
  }
  Hide-Alert; return
}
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
  $script:answer = 'open'; $script:left = 15; $script:told = 0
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
  $t.Add_Tick({ $script:told++; if ($script:told -eq 4) { Note 'close'; Send-Notes; Relay -Now }; $script:left--; if ($script:left -le 0) { $f.Close() } else { & $tick } })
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
$base = 'https://firestore.googleapis.com/v1/projects/ohel-yitzchak/databases/(default)/documents/'
function Get-Doc($path) { (Invoke-RestMethod -TimeoutSec 15 -Uri ($base + $path)).fields.j.stringValue | ConvertFrom-Json }
function Now-Ms { [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds() }

# ---- התרעות פיקוד העורף: מביא את ההגדרות, ודואג שחלון ההתרעות רץ ----
$script:orefOn = $null; $script:orefNext = [DateTime]::MinValue; $script:orefKeep = [DateTime]::MinValue; $script:orefSay = [DateTime]::UtcNow.AddMinutes(3); $script:orefKid = $null; $script:orefAsk = 0; $script:orefAskAt = [DateTime]::MinValue
function Say-Oref($t) {
  if (-not $cfg.key) { return }
  $v = -3; $n = Now-Ms
  try { $p = [IO.File]::ReadAllText((Join-Path $dir 'oref.st')) -split ' '; if ($n - [long]$p[0] -lt 18e4) { $v = -1 } elseif ($n - [long]$p[1] -lt 18e4) { $v = -2 } } catch { }
  try { [void](Invoke-RestMethod -Method Patch -TimeoutSec 15 -ContentType 'application/json' -Uri ($base + 'ack/' + $cfg.key) -Body ('{"fields":{"t":{"integerValue":"' + $t + '"},"v":{"integerValue":"' + $v + '"}}}')) } catch { }
}
function Sync-Oref([switch]$Now) {
  $u = [DateTime]::UtcNow; $file = Join-Path $dir 'oref.json'
  if ($Now -or $u -ge $script:orefNext) {
    $script:orefNext = $u.AddMinutes(30)
    try { $j = (Invoke-RestMethod -TimeoutSec 15 -Uri ($base + 'board/oref')).fields.j.stringValue; $script:orefOn = [bool]($j | ConvertFrom-Json).on; [IO.File]::WriteAllText($file, $j) }
    catch {
      if ([int]$_.Exception.Response.StatusCode -eq 404) { $script:orefOn = $false }
      else { $script:orefNext = $u.AddMinutes(2); if ($null -eq $script:orefOn) { try { $script:orefOn = [bool]([IO.File]::ReadAllText($file) | ConvertFrom-Json).on } catch { } } }
    }
  }
  $want = $script:orefOn -or $u -lt $script:orefKeep; $live = $script:orefKid -and -not $script:orefKid.HasExited
  if ($want -and -not $live) { $script:orefKid = Start-Process -PassThru -FilePath "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -WindowStyle Hidden -ArgumentList ('-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "' + (Join-Path $dir 'shomer.ps1') + '" -Oref -Up ' + $PID) }
  elseif ($live -and -not $want) { $script:orefKid.Kill(); $script:orefKid = $null }
  if ($script:orefAsk -and $u -ge $script:orefAskAt) { Say-Oref $script:orefAsk; $script:orefAsk = 0; $script:orefSay = $u.AddMinutes(30) }
  elseif ($script:orefOn -and $u -ge $script:orefSay) { $script:orefSay = $u.AddMinutes(30); Say-Oref (Now-Ms) }
}
function Ask-Oref($test) {
  $script:orefKeep = [DateTime]::UtcNow.AddMinutes(3)
  if ($test) { [IO.File]::WriteAllText((Join-Path $dir 'oref.test'), $script:hash) }
  Sync-Oref -Now
  $script:orefAsk = $script:cmd; $script:orefAskAt = [DateTime]::UtcNow.AddSeconds(12)
}

# בקשות מהגבאי: restart, update או ping. בודקים כל 20 שניות
$script:cmd = $null; $script:nextCmd = [DateTime]::MinValue; $script:hash = ''
function Read-Command {
  try { Sync-Oref } catch { }
  if ([DateTime]::UtcNow -lt $script:nextCmd) { return '' }
  $script:nextCmd = [DateTime]::UtcNow.AddSeconds(20)
  try { $c = Get-Doc 'board/cmd' }
  catch { if ($null -eq $script:cmd -and [int]$_.Exception.Response.StatusCode -eq 404) { $script:cmd = 0 }; return '' }
  $t = [long]$c.t
  if ($null -eq $script:cmd) { $script:cmd = $t; return '' }
  if ($t -le $script:cmd) { return '' }
  $script:cmd = $t; $script:hash = "$($c.h)"
  if ("$($c.do)" -in 'oref', 'oreft') { try { Ask-Oref ("$($c.do)" -eq 'oreft') } catch { }; return '' }
  return "$($c.do)"
}

# ---- התראות לטלפון של הגבאי, ישירות מהמחשב הזה ----
function From-B64($t) { $t = $t.Replace('-', '+').Replace('_', '/'); while ($t.Length % 4) { $t += '=' }; , [Convert]::FromBase64String($t) }
function To-B64($b) { [Convert]::ToBase64String($b).TrimEnd('=').Replace('+', '-').Replace('/', '_') }
$script:push = $null; $script:pushAt = [DateTime]::MinValue
function Get-Push {
  if (-not $cfg.key) { return $null }
  if (([DateTime]::UtcNow - $script:pushAt).TotalSeconds -gt 45) { try { $script:push = Get-Doc ('feed/push' + $cfg.key + 'push'); $script:pushAt = [DateTime]::UtcNow } catch { } }
  $script:push
}
function Sign-Token($k, $aud) {
  $u = [Text.Encoding]::UTF8
  $h = To-B64 $u.GetBytes('{"typ":"JWT","alg":"ES256"}')
  $p = To-B64 $u.GetBytes('{"aud":"' + $aud + '","exp":' + [long]((Now-Ms) / 1000 + 40000) + ',"sub":"https://oel.cip-pc.com"}')
  $data = $u.GetBytes("$h.$p"); $x = From-B64 $k.x; $y = From-B64 $k.y; $d = From-B64 $k.d
  try {
    $q = New-Object System.Security.Cryptography.ECPoint; $q.X = $x; $q.Y = $y
    $e = New-Object System.Security.Cryptography.ECParameters; $e.Curve = [System.Security.Cryptography.ECCurve]::CreateFromFriendlyName('nistP256'); $e.Q = $q; $e.D = $d
    $sig = [System.Security.Cryptography.ECDsa]::Create($e).SignData($data, [System.Security.Cryptography.HashAlgorithmName]::SHA256)
  } catch {
    $blob = [byte[]](0x45, 0x43, 0x53, 0x32, 32, 0, 0, 0) + $x + $y + $d
    $c = New-Object System.Security.Cryptography.ECDsaCng([System.Security.Cryptography.CngKey]::Import([byte[]]$blob, [System.Security.Cryptography.CngKeyBlobFormat]::EccPrivateBlob))
    $c.HashAlgorithm = [System.Security.Cryptography.CngAlgorithm]::Sha256; $sig = $c.SignData($data)
  }
  "$h.$p." + (To-B64 $sig)
}
# בשבת ובחג לא שולחים. מה שקרה בהם נשלח במוצאי שבת
function Test-Quiet($c) { $n = Now-Ms; foreach ($w in $c.quiet) { if ($n -ge [long]$w[0] -and $n -lt [long]$w[1]) { return $true } }; $false }
function Send-Push {
  $c = Get-Push; if (-not $c -or -not $c.subs) { return $true }
  if (Test-Quiet $c) { return $false }
  $ok = $true; $pub = To-B64 ([byte[]](, 4 + (From-B64 $c.k.x) + (From-B64 $c.k.y)))
  foreach ($to in $c.subs) {
    try {
      $uri = [Uri]$to
      $q = [Net.HttpWebRequest]::Create($uri); $q.Method = 'POST'; $q.ContentLength = 0; $q.Timeout = 15000
      $q.Headers.Add('TTL', '86400'); $q.Headers.Add('Urgency', 'high')
      $q.Headers.Add('Authorization', 'vapid t=' + (Sign-Token $c.k $uri.GetLeftPart([UriPartial]::Authority)) + ', k=' + $pub)
      $q.GetResponse().Close()
    } catch { if (-not ($_.Exception.Response -or $_.Exception.InnerException.Response)) { $ok = $false } }
  }
  $ok
}
# הודעה למתפללים שביקשו התראות. הגבאי כותב, והמחשב הזה רק שולח. בשבת ובחג לא נשלח כלום
function Send-Cast {
  try { $c = Get-Doc ('feed/cast' + $cfg.key + 'cast') } catch { return }
  if (-not $c.subs -or (Test-Quiet $c) -or [Math]::Abs((Now-Ms) - $script:cmd) -gt 9e5) { return }
  $pub = To-B64 ([byte[]](, 4 + (From-B64 $c.k.x) + (From-B64 $c.k.y))); $sig = @{}; $n = 0
  foreach ($to in $c.subs) {
    try {
      $uri = [Uri]$to; $h = $uri.GetLeftPart([UriPartial]::Authority); if (-not $sig[$h]) { $sig[$h] = Sign-Token $c.k $h }
      $q = [Net.HttpWebRequest]::Create($uri); $q.Method = 'POST'; $q.ContentLength = 0; $q.Timeout = 8000
      $q.Headers.Add('TTL', '14400'); $q.Headers.Add('Urgency', 'high'); $q.Headers.Add('Authorization', 'vapid t=' + $sig[$h] + ', k=' + $pub)
      $q.GetResponse().Close(); $n++
    } catch { }
  }
  # אישור לגבאי: לכמה מכשירים זה יצא
  try { [void](Invoke-RestMethod -Method Patch -TimeoutSec 15 -ContentType 'application/json' -Uri ($base + 'ack/' + $cfg.key) -Body ('{"fields":{"t":{"integerValue":"' + $script:cmd + '"},"v":{"integerValue":"' + $n + '"}}}')) } catch { }
}
# כל 10 שניות: האם נרשם משהו חדש (סגירה, F11, קוד שגוי). אם כן, התראה מיד
$script:seen = $null; $script:nextEvt = [DateTime]::MinValue; $script:owe = $false
function Relay([switch]$Now) {
  if (-not $cfg.key) { return }
  if (-not $Now -and [DateTime]::UtcNow -lt $script:nextEvt) { return }
  $script:nextEvt = [DateTime]::UtcNow.AddSeconds(10)
  try {
    # רק הרישום האחרון, כדי לא לבזבז את מכסת הקריאות היומית.
    $l = @((Invoke-RestMethod -TimeoutSec 15 -Uri ($base + 'evt/' + $cfg.key + '/l?pageSize=1&orderBy=t%20desc')).documents | Where-Object { $_ })
    $t = [long]0; if ($l.Count) { $t = [long]$l[0].fields.t.integerValue }
    if ($null -eq $script:seen) { $script:seen = $t }
    elseif ($t -gt $script:seen) { $script:owe = $true; $script:seen = $t }
  } catch { }
  if ($script:owe -and (Send-Push)) { $script:owe = $false }
}
# עדכון של הקובץ הזה מרחוק: רק כשהגבאי ביקש, ורק אם הקובץ באתר זהה בדיוק למה שהוא אישר
function Update-Self {
  try {
    $w = New-Object Net.WebClient; $b = $w.DownloadData('https://oel.cip-pc.com/1/shomer.txt?' + (Now-Ms))
    $h = [BitConverter]::ToString([Security.Cryptography.SHA256]::Create().ComputeHash($b)).Replace('-', '').ToLower()
    if (-not $script:hash -or $h -ne $script:hash) { return $false }
    [IO.File]::WriteAllBytes((Join-Path $dir 'shomer.ps1'), [byte[]](0xEF, 0xBB, 0xBF) + $b)
    return $true
  } catch { return $false }
}
function Start-Again {
  $mutex.ReleaseMutex(); $mutex.Dispose()
  Start-Process -FilePath "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -WindowStyle Hidden -ArgumentList ('-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "' + (Join-Path $dir 'shomer.ps1') + '"')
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
    Relay
    switch (Read-Command) {
      'restart' { $remote = $true; Stop-Process -Id $p.ProcessId -Force -ErrorAction SilentlyContinue }
      'ping' { $script:pushAt = [DateTime]::MinValue; [void](Send-Push) }
      'cast' { Send-Cast }
      'update' { if (Update-Self) { Start-Again; exit } }
    }
  }
  if ($remote) { Start-Sleep -Seconds 2; continue }
  $null = Relay
  $a = Ask-User
  if ($a -eq 'down') { return }
  if ($a -eq 'stay') {
    [void](New-Item -ItemType File -Force -Path $hold); Note 'stay'; Send-Notes; Relay -Now
    while (Test-Path -LiteralPath $hold) { Start-Sleep -Seconds 1; Relay; $k = Read-Command; if ($k -eq 'cast') { Send-Cast }; if ($k -eq 'restart') { Remove-Item -LiteralPath $hold -Force -ErrorAction SilentlyContinue } }
  } elseif ($script:told -lt 4) { Note 'close'; Send-Notes; Relay -Now }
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

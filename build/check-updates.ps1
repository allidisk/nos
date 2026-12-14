# Checks public Arch pages for anything that affects nOS and shows a Windows notification if something does.
# Reads only. Never builds, downloads packages or changes nOS.
#   check-updates.ps1           normal run (what the weekly task does)
#   check-updates.ps1 -Show     print the report here as well
#   check-updates.ps1 -Test     show a sample notification
param([switch]$Show, [switch]$Test, [string]$Packages, [string]$StatePath, [string]$Report, [switch]$NoToast)
$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$root = Split-Path $PSScriptRoot
$out = Join-Path $root 'out'
if (-not $Packages) { $Packages = Join-Path $out 'packages.txt' }
if (-not $StatePath) { $StatePath = Join-Path $env:LOCALAPPDATA 'nOS\update-check.json' }
if (-not $Report) { $Report = Join-Path $out 'update-report.txt' }
$isoDays = 30

# Compiled against, or tied closely to, our own packages: a change means rebuild and retest.
$watch = 'qt6-base', 'qt6-declarative', 'qt6-wayland', 'quickshell', 'kwin', 'aurorae', 'kscreenlocker', 'libplasma',
  'kglobalaccel', 'kio', 'solid', 'kservice', 'greetd', 'kwallet', 'kwallet-pam', 'plymouth', 'mkinitcpio', 'mkinitcpio-archiso'
# Changes often. Only worth a notice when the series changes (7.3 to 7.4, 161 to 162).
$series = @{ 'linux' = 2; 'systemd' = 1; 'mesa' = 2; 'firefox' = 1 }

function Show-Toast([string]$title, [string]$text) {
  if ($NoToast) { return }
  [void][Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime]
  [void][Windows.Data.Xml.Dom.XmlDocument, Windows.Data.Xml.Dom, ContentType = WindowsRuntime]
  $e = { param($s) [Security.SecurityElement]::Escape($s) }
  $link = & $e ([Uri]$Report).AbsoluteUri
  $xml = New-Object Windows.Data.Xml.Dom.XmlDocument
  $xml.LoadXml("<toast activationType=`"protocol`" launch=`"$link`" duration=`"long`"><visual><binding template=`"ToastGeneric`"><text>$(& $e $title)</text><text>$(& $e $text)</text></binding></visual><actions><action content=`"Read the report`" activationType=`"protocol`" arguments=`"$link`"/></actions></toast>")
  $app = '{1AC14E77-02E7-4E5D-B744-2EB1AE5198B7}\WindowsPowerShell\v1.0\powershell.exe'
  [Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier($app).Show((New-Object Windows.UI.Notifications.ToastNotification $xml))
}
if ($Test) { Show-Toast 'nOS update check' 'This is a test. Real notices look like this.'; return }

function Get-Page([string]$url) {
  for ($i = 1; ; $i++) {
    try {
      $r = Invoke-WebRequest -Uri $url -UseBasicParsing -TimeoutSec 40 -UserAgent 'nos-update-check'
      # 5.1 guesses the wrong encoding for these pages, so decode the bytes ourselves.
      return [Text.Encoding]::UTF8.GetString($r.RawContentStream.ToArray())
    } catch { if ($i -ge 3) { throw }; Start-Sleep -Seconds (5 * $i) }
  }
}
function Get-RepoVersion([string]$name) {
  $j = Get-Page ('https://archlinux.org/packages/search/json/?name=' + [Uri]::EscapeDataString($name)) | ConvertFrom-Json
  $p = $j.results | Where-Object { $_.pkgname -eq $name -and $_.repo -in 'core', 'extra' -and $_.arch -in 'x86_64', 'any' } | Select-Object -First 1
  if (-not $p) { return $null }
  $v = "$($p.pkgver)-$($p.pkgrel)"
  if ($p.epoch) { "$($p.epoch):$v" } else { $v }
}

# What the newest ISO contains
if (-not (Test-Path $Packages)) { throw "No package list at $Packages. Build an ISO first." }
$have = @{}
foreach ($l in Get-Content $Packages) { $n, $v = $l.Trim() -split '\s+'; if ($v) { $have[$n] = $v } }
$built = (Get-Item $Packages).LastWriteTime

# What was already reported
$state = @{ seen = @(); failures = 0 }
if (Test-Path $StatePath) {
  try { $s = Get-Content $StatePath -Raw | ConvertFrom-Json; $state.seen = @($s.seen); $state.failures = [int]$s.failures } catch { }
}
$act = @(); $read = @(); $rebuild = @(); $age = @(); $info = @(); $errors = @(); $new = @()
function Add-Seen($key) { if ($state.seen -contains $key) { return $false }; $script:new += $key; return $true }

# 1. Security advisories for packages we ship, published since the build, not yet in our version
try {
  $adv = Get-Page 'https://security.archlinux.org/advisories.json' | ConvertFrom-Json
  foreach ($a in $adv) {
    if (-not $have.ContainsKey($a.package) -or [datetime]$a.date -lt $built.Date.AddDays(-1)) { continue }
    $now = Get-RepoVersion $a.package
    if ($now -and $now -eq $have[$a.package]) { continue }   # the ISO already has the fixed version
    $fresh = Add-Seen "adv:$($a.name):$($a.package)"
    $act += [pscustomobject]@{ New = $fresh; Text = "$($a.severity): $($a.package) $($have[$a.package]) -> $now, $($a.type). https://security.archlinux.org/$($a.name)" }
  }
} catch { $errors += "Security advisories: $($_.Exception.Message)" }

# 2. Arch news since the build
try {
  $since = $built.ToUniversalTime()
  $rss = [xml](Get-Page 'https://archlinux.org/feeds/news/')
  foreach ($i in $rss.rss.channel.item) {
    $when = ([datetimeoffset]::Parse($i.pubDate, [Globalization.CultureInfo]::InvariantCulture)).UtcDateTime
    if ($when -le $since) { continue }
    $title = [string]$i.title
    $ours = @($title -split '[^A-Za-z0-9+._-]+' | Where-Object { $_.Length -gt 2 -and $have.ContainsKey($_.ToLower()) })
    $line = "$($when.ToString('yyyy-MM-dd')): $title  $($i.link)"
    if ($ours.Count -or $title -match 'intervention|prevent|security|malicious|incident|breaking|required') { $read += [pscustomobject]@{ New = (Add-Seen "news:$($i.link)"); Text = $line } } else { $info += $line }
  }
} catch { $errors += "Arch news: $($_.Exception.Message)" }

# 3. Packages ours depend on
foreach ($n in $watch + @($series.Keys)) {
  if (-not $have.ContainsKey($n)) { continue }
  try {
    $now = Get-RepoVersion $n
    if (-not $now -or $now -eq $have[$n]) { continue }
    if ($series.ContainsKey($n)) {
      $cut = { param($v) (($v -replace '^\d+:', '') -split '[.-]' | Select-Object -First $series[$n]) -join '.' }
      if ((& $cut $now) -eq (& $cut $have[$n])) { $info += "$n $($have[$n]) -> $now (same series)"; continue }
    }
    $rebuild += [pscustomobject]@{ New = (Add-Seen "ver:${n}:$now"); Text = "$n $($have[$n]) -> $now" }
  } catch { $errors += "${n}: $($_.Exception.Message)" }
}

# 4. Age of the ISO
$days = [int]((Get-Date) - $built).TotalDays
if ($days -ge $isoDays) { $age += [pscustomobject]@{ New = (Add-Seen "age:$($built.ToString('yyyyMMdd')):$([math]::Floor($days / 7))"); Text = "The newest ISO is $days days old. Rebuild it so new installs start up to date." } }

# Report
$lines = @("nOS update check, $(Get-Date -Format 'yyyy-MM-dd HH:mm')", "ISO built $($built.ToString('yyyy-MM-dd')) with $($have.Count) packages", '')
foreach ($part in @(@('ACT NOW: security fixes not in the ISO', $act), @('READ THIS: Arch news', $read), @('REBUILD AND RETEST', $rebuild), @('ISO AGE', $age))) {
  if ($part[1].Count) { $lines += $part[0]; foreach ($x in $part[1]) { $lines += "  $(if ($x.New) { '[new] ' })$($x.Text)" }; $lines += '' }
}
if ($info.Count) { $lines += 'For information'; $lines += $info | ForEach-Object { "  $_" }; $lines += '' }
if ($errors.Count) { $lines += 'COULD NOT CHECK (so this report is incomplete)'; $lines += $errors | ForEach-Object { "  $_" }; $lines += '' }
if (-not ($act.Count + $read.Count + $rebuild.Count + $age.Count + $errors.Count)) { $lines += 'Nothing needs attention.' }
$dir = Split-Path $Report; if (-not (Test-Path $dir)) { New-Item -ItemType Directory $dir | Out-Null }
[IO.File]::WriteAllLines($Report, $lines)

# Notify only about new things. Two failed runs in a row are worth knowing about too.
$bits = @()
$n = @($act | Where-Object New).Count; if ($n) { $bits += "$n security fix$(if ($n -ne 1) { 'es' })" }
$n = @($read | Where-Object New).Count; if ($n) { $bits += "$n news item$(if ($n -ne 1) { 's' })" }
$n = @($rebuild | Where-Object New).Count; if ($n) { $bits += "$n package$(if ($n -ne 1) { 's' }) to rebuild for" }
if (@($age | Where-Object New).Count) { $bits += "ISO is $days days old" }
$state.failures = if ($errors.Count) { $state.failures + 1 } else { 0 }
if ($state.failures -ge 2) { $bits += 'some checks are failing' }
if ($bits.Count) {
  $title = if (@($act | Where-Object New).Count) { 'nOS: security update needed' } else { 'nOS: updates to look at' }
  Show-Toast $title ($bits -join ', ')
}

# Saved last, so a crash means the notice is repeated rather than lost. Old keys are dropped after 400.
$state.seen = @(@($state.seen) + $new | Select-Object -Unique | Select-Object -Last 400)
$dir = Split-Path $StatePath; if (-not (Test-Path $dir)) { New-Item -ItemType Directory $dir | Out-Null }
[IO.File]::WriteAllText($StatePath, ($state | ConvertTo-Json))
if ($Show) { $lines; "Notification: $(if ($bits.Count) { $bits -join ', ' } else { 'none' })" }

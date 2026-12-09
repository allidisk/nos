# Drives a VM started with: boot.ps1 -MonitorPort 45551
#   vm.ps1 -Type 'uname -r'   vm.ps1 -Key ctrl-c   vm.ps1 -Shot out\a.png   vm.ps1 -Quit
#   vm.ps1 -Click 640,400   (pixels on a 1280x800 screen; also -RightClick, -Hover, -Drag x1,y1,x2,y2)
#   vm.ps1 -Scroll 640,400,5   (mouse wheel there: positive scrolls down, negative up)
param([string]$Scroll, [string]$Drag, [string]$Click, [string]$RightClick, [string]$Hover, [string]$Type, [string]$Key, [string]$Shot, [switch]$Quit, [int]$Wait = 0, [int]$Hold = 0, [int]$Port = 45551)
$ErrorActionPreference = 'Stop'
$map = @{ ' '='spc'; '-'='minus'; '.'='dot'; '/'='slash'; ';'='semicolon'; '='='equal'; ','='comma'; "'"='apostrophe'
  '|'='shift-backslash'; '&'='shift-7'; '*'='shift-8'; '@'='shift-2'; '$'='shift-4'; '('='shift-9'; ')'='shift-0'
  '_'='shift-minus'; ':'='shift-semicolon'; '"'='shift-apostrophe'; '?'='shift-slash'; '~'='shift-grave_accent'; '>'='shift-dot'; '<'='shift-comma'; '['='bracket_left'; ']'='bracket_right'; '\'='backslash'; '{'='shift-bracket_left'; '}'='shift-bracket_right'; '+'='shift-equal'; '%'='shift-5'; '#'='shift-3'; '!'='shift-1' }
$cmds = @()
if ($Type) {
  foreach ($c in $Type.ToCharArray()) {
    $s = "$c"
    if ($map.ContainsKey($s)) { $k = $map[$s] } elseif ($s -cmatch '[A-Z]') { $k = "shift-$($s.ToLower())" } else { $k = $s }
    $cmds += "sendkey $k"
  }
  $cmds += 'sendkey ret'
}
if ($Key) { $cmds += "sendkey $Key" }
function Send($list) {
  $c = New-Object Net.Sockets.TcpClient('127.0.0.1', $Port)
  $s = $c.GetStream(); Start-Sleep -Milliseconds 300
  foreach ($x in $list) { $b = [Text.Encoding]::ASCII.GetBytes("$x`n"); $s.Write($b, 0, $b.Length); Start-Sleep -Milliseconds 150 }
  Start-Sleep -Milliseconds 900; $c.Close()
}
function Mouse($at, $button) {
  $x, $y = $at.Split(',') | ForEach-Object { [int]$_ }
  $c = New-Object Net.Sockets.TcpClient('127.0.0.1', ($Port + 1))
  $s = $c.GetStream(); Start-Sleep -Milliseconds 200
  function Put($j) { $b = [Text.Encoding]::ASCII.GetBytes("$j`n"); $s.Write($b, 0, $b.Length); Start-Sleep -Milliseconds 150 }
  Put '{"execute":"qmp_capabilities"}'
  $ax = [int]($x * 32767 / 1279); $ay = [int]($y * 32767 / 799)
  Put ('{"execute":"input-send-event","arguments":{"events":[{"type":"abs","data":{"axis":"x","value":' + $ax + '}},{"type":"abs","data":{"axis":"y","value":' + $ay + '}}]}}')
  if ($button) { foreach ($d in 'true', 'false') { Put ('{"execute":"input-send-event","arguments":{"events":[{"type":"btn","data":{"down":' + $d + ',"button":"' + $button + '"}}]}}') } }
  Start-Sleep -Milliseconds 300; $c.Close()
}
function Drag($spec) {
  $n = $spec.Split(',') | ForEach-Object { [int]$_ }
  $c = New-Object Net.Sockets.TcpClient('127.0.0.1', ($Port + 1))
  $s = $c.GetStream(); Start-Sleep -Milliseconds 200
  function Put($j) { $b = [Text.Encoding]::ASCII.GetBytes("$j`n"); $s.Write($b, 0, $b.Length); Start-Sleep -Milliseconds 60 }
  function Abs($x, $y) { Put ('{"execute":"input-send-event","arguments":{"events":[{"type":"abs","data":{"axis":"x","value":' + [int]($x * 32767 / 1279) + '}},{"type":"abs","data":{"axis":"y","value":' + [int]($y * 32767 / 799) + '}}]}}') }
  function Btn($d) { Put ('{"execute":"input-send-event","arguments":{"events":[{"type":"btn","data":{"down":' + $d + ',"button":"left"}}]}}') }
  Put '{"execute":"qmp_capabilities"}'
  Abs $n[0] $n[1]; Start-Sleep -Milliseconds 300; Btn 'true'; Start-Sleep -Milliseconds 300
  1..20 | ForEach-Object { Abs ($n[0] + ($n[2] - $n[0]) * $_ / 20) ($n[1] + ($n[3] - $n[1]) * $_ / 20) }
  Start-Sleep -Milliseconds (500 + $Hold); Btn 'false'; Start-Sleep -Milliseconds 400; $c.Close()
}
if ($Drag) { Drag $Drag }
if ($Hover) { Mouse $Hover $null }
if ($Click) { Mouse $Click 'left' }
if ($RightClick) { Mouse $RightClick 'right' }
if ($Scroll) {
  $p = $Scroll.Split(','); $n = [int]$p[2]
  for ($i = 0; $i -lt [Math]::Abs($n); $i++) { Mouse "$($p[0]),$($p[1])" $(if ($n -gt 0) { 'wheel-down' } else { 'wheel-up' }) }
}
if ($cmds) { Send $cmds }
if ($Wait) { Start-Sleep -Seconds $Wait }
if ($Shot) { $p = [IO.Path]::GetFullPath([IO.Path]::Combine((Split-Path $PSScriptRoot), $Shot)) -replace '\\', '/'; Send @("screendump $p -f png") }
if ($Quit) { Send @('quit') }

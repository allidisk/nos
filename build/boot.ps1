# Boots the newest ISO from out\ in QEMU (UEFI).
param(
  [string]$Iso,
  [string]$Qemu = "$env:ProgramFiles\qemu",
  [int]$MemoryMB = 6144,
  [int]$MonitorPort,  # QEMU monitor on 127.0.0.1, for screenshots and automation; off by default
  [int]$DataDiskGB,   # attach an empty disk of this size (out\data.qcow2, kept between runs)
  [string[]]$Disk,   # qcow2 files to attach as disks, in this order
  [switch]$NoIso,    # start from the disks
  [switch]$Quiet,    # sound goes nowhere instead of to this PC's speakers; the microphone hears silence
  [switch]$Bios,     # old-style BIOS instead of UEFI
  [switch]$Headless   # no window; serial output goes to out\serial.log
)
$ErrorActionPreference = 'Stop'
$out = Join-Path (Split-Path $PSScriptRoot) 'out'

if (-not $Iso -and -not $NoIso) {
  $newest = Get-ChildItem -Path $out -Filter *.iso -ErrorAction SilentlyContinue | Sort-Object LastWriteTime | Select-Object -Last 1
  if (-not $newest) { throw "No ISO in $out. Build one first." }
  $Iso = $newest.FullName
}
$exe = Join-Path $Qemu 'qemu-system-x86_64.exe'
if (-not (Test-Path $exe)) { throw "QEMU not found in $Qemu." }
$code = Join-Path $Qemu 'share\edk2-x86_64-code.fd'
$varsSource = Join-Path $Qemu 'share\edk2-i386-vars.fd'
$vars = Join-Path $out 'uefi-vars.fd'
if (-not (Test-Path $vars)) { Copy-Item $varsSource $vars }

# Use the Windows hypervisor (WHPX) when Windows says it is available. Ask the API: either the Hyper-V or the
# Hypervisor Platform feature can provide it. Otherwise fall back to slow emulation.
$whpx = $false
try {
  Add-Type -Namespace Nos -Name Whp -MemberDefinition '[DllImport("WinHvPlatform.dll")] public static extern int WHvGetCapability(int code, out int value, uint size, out uint written);'
  $value = 0; $written = [uint32]0
  $whpx = ([Nos.Whp]::WHvGetCapability(0, [ref]$value, 4, [ref]$written) -eq 0) -and ($value -ne 0)
} catch { }
if ($whpx) { $accel = 'whpx,kernel-irqchip=off' } else { $accel = 'tcg,thread=multi'; Write-Warning 'The Windows hypervisor is not available, so this will be slow.' }

# A processor as old as games still allow: the plain one QEMU pretends to have lacks SSE4.2.
$qargs = @(
  '-accel', $accel, '-machine', 'q35', '-cpu', 'Nehalem', '-m', $MemoryMB, '-smp', '3',
  '-boot', 'menu=on',
  '-display', 'gtk,zoom-to-fit=off', '-device', 'virtio-vga,xres=1280,yres=800', '-device', 'qemu-xhci', '-device', 'usb-tablet',
  '-nic', 'user,model=virtio-net-pci',
  '-audiodev', $(if ($Quiet) { 'none,id=snd' } else { 'dsound,id=snd' }), '-device', 'intel-hda', '-device', $(if ($Quiet) { 'hda-duplex,audiodev=snd' } else { 'hda-output,audiodev=snd' })
)
if (-not $NoIso) { $qargs += @('-drive', "if=none,id=cd,media=cdrom,readonly=on,file=`"$Iso`"", '-device', 'ide-cd,drive=cd,bootindex=0') }
$n = 0
foreach ($d in $Disk) { $qargs += @('-drive', "if=none,id=hd$n,format=qcow2,file=`"$d`"", '-device', "virtio-blk-pci,drive=hd$n,serial=NOSTEST$n"); $n++ }
if ($DataDiskGB) {
  $disk = Join-Path $out 'data.qcow2'
  if (-not (Test-Path $disk)) { & (Join-Path $Qemu 'qemu-img.exe') create -f qcow2 $disk "${DataDiskGB}G" | Out-Null }
  $qargs += @('-drive', "if=virtio,format=qcow2,file=`"$disk`"")
}
if (-not $Bios) { $qargs += @('-drive', "if=pflash,format=raw,readonly=on,file=`"$code`"", '-drive', "if=pflash,format=raw,file=`"$vars`"") }
if ($Headless) { $qargs += @('-display', 'none', '-serial', "file:`"$(Join-Path $out 'serial.log')`"") }
if ($MonitorPort) { $qargs += @("-monitor", "tcp:127.0.0.1:$MonitorPort,server,nowait", "-qmp", "tcp:127.0.0.1:$($MonitorPort + 1),server,nowait") }
Write-Host "Booting $(if ($NoIso) { 'from disk' } else { $Iso }) ($accel)"
$log = Join-Path $out "qemu.log"
$p = Start-Process -FilePath $exe -ArgumentList $qargs -Wait -PassThru -RedirectStandardError $log
if ($p.ExitCode) { Get-Content $log -Tail 20; throw "QEMU exited with code $($p.ExitCode)." }

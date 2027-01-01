# Runs the real app next to a made-up browser, takes pictures, and checks what it logged. Used by the Windows workflow.
param([string]$Part, [string]$Family)   # with a family name: the installed Store package instead of the loose exe
$ErrorActionPreference = 'Stop'
try { Set-DisplayResolution -Width 1920 -Height 1080 -Force; Start-Sleep 1 } catch { }
New-Item -ItemType Directory -Force out/shots | Out-Null
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
Add-Type @"
using System; using System.Runtime.InteropServices;
public static class U { [DllImport("user32.dll")] public static extern bool SetProcessDPIAware(); [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern bool SystemParametersInfo(int a, int b, string c, int d);
  [DllImport("user32.dll", EntryPoint = "SystemParametersInfoW")] public static extern bool Set(int a, int b, IntPtr c, int d); [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern IntPtr FindWindow(string c, string t); [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, int m, IntPtr w, IntPtr l); }
"@
[U]::SetProcessDPIAware() | Out-Null
function Shot($n) {
  $b = [Windows.Forms.Screen]::PrimaryScreen.Bounds; $i = New-Object Drawing.Bitmap $b.Width, $b.Height; $g = [Drawing.Graphics]::FromImage($i)
  $g.CopyFromScreen(0, 0, 0, 0, $i.Size); $g.Dispose(); $script:film += , @($n, $i); Say "picture $n"
}
$film = @()   # kept until the end: saving takes too long on a busy machine
[U]::Set(0x1043, 0, [IntPtr]1, 3) | Out-Null   # this server has animations off; people mostly have them on
$d = [U]::FindWindow($null, 'System Properties'); if ($d -ne [IntPtr]::Zero) { [U]::PostMessage($d, 0x10, [IntPtr]::Zero, [IntPtr]::Zero) | Out-Null }
if ($Part -eq 'dark') { $k = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize'; Set-ItemProperty $k AppsUseLightTheme 0; Set-ItemProperty $k SystemUsesLightTheme 0 }
# a quiet wallpaper
$b = [Windows.Forms.Screen]::PrimaryScreen.Bounds; $w = New-Object Drawing.Bitmap $b.Width, $b.Height; $g = [Drawing.Graphics]::FromImage($w)
$br = New-Object Drawing.Drawing2D.LinearGradientBrush((New-Object Drawing.Point 0, 0), (New-Object Drawing.Point $b.Width, $b.Height), [Drawing.Color]::FromArgb(251, 227, 214), [Drawing.Color]::FromArgb(169, 189, 240)); $g.FillRectangle($br, $b); $w.Save("$pwd/out/wall.bmp", [Drawing.Imaging.ImageFormat]::Bmp)
[U]::SystemParametersInfo(20, 0, "$pwd\out\wall.bmp", 3) | Out-Null
(New-Object -ComObject Shell.Application).MinimizeAll(); Start-Sleep 1
Write-Host "screen $($b.Width)x$($b.Height)"
$global:log = "$pwd/out/shots/log.txt"; $load = "$pwd/out/load.txt"
function Ember($more) {
  if ($Family) { Invoke-CommandInDesktopPackage -PackageFamilyName $Family -AppId Ember -Command Ember.exe -Args ((@("--fast", "--only=Browser", "--log=$log", "--load=$load") + $more) -join ' '); for ($i = 0; $i -lt 50 -and -not ($p = Get-Process Ember -ErrorAction Ignore); $i++) { Start-Sleep -Milliseconds 100 }; return $p }
  Start-Process out/ember/Ember.exe -ArgumentList (@("--fast", "--only=Browser", "--log=$log", "--load=$load") + $more) -PassThru
}
function Say($t) { Add-Content $log "$(Get-Date -Format HH:mm:ss.f) == $t" }

if ($Part -eq 'heat') {
Say 'heat'; Set-Content $load 50
$t = Start-Process out/toaster/Browser.exe -ArgumentList '3', '0' -PassThru; $e = Ember @('--menu')
Shot 'before'
for ($i = 0; $i -lt 150 -and -not ([IO.File]::ReadAllText($log).Contains('shown Browser heat')); $i++) { Start-Sleep -Milliseconds 60 }
Start-Sleep -Milliseconds 700; Shot 'heat-1'; Start-Sleep -Milliseconds 400; Shot 'heat-2'; Start-Sleep -Milliseconds 500; Shot 'heat-3'; Start-Sleep 5; Shot 'label'
Start-Sleep 8; Shot 'gone'; $c = (Get-Process -Id $e.Id); Say "cost cpu $($c.CPU) memory $([int]($c.PrivateMemorySize64 / 1MB)) MB"
Stop-Process $e; Stop-Process $t; Start-Sleep 1
}
if ($Part -eq 'memory') {
Say 'memory, open, quit'; Set-Content $load 95
$t = Start-Process out/toaster/Browser.exe -ArgumentList '0', '2200' -PassThru; Start-Sleep 2; $e = Ember @('--open', '--quit-hot')
for ($i = 0; $i -lt 40 -and -not (Select-String -Path $log -Pattern 'shown Browser memory' -Quiet); $i++) { Start-Sleep -Milliseconds 250 }
Start-Sleep -Milliseconds 1300; Shot 'memory'; Start-Sleep 3; Shot 'card'; Start-Sleep -Milliseconds 2100; Shot 'cooling'; Start-Sleep 4; Shot 'after'
Say "browser closed: $($t.HasExited)"; if (-not $t.HasExited) { Stop-Process $t }; Stop-Process $e; Start-Sleep 1
}
if ($Part -eq 'welcome') {
Say 'welcome'; $e = Start-Process out/ember/Ember.exe -ArgumentList '--welcome', "--log=$log" -PassThru; Start-Sleep -Milliseconds 3200; Shot 'welcome'; Start-Sleep 8
$x = Get-Process -Id $e.Id; $a = $x.CPU; Start-Sleep 12; $x.Refresh(); Say "resting: $([math]::Round(($x.CPU - $a) / 12 * 100, 2))% of one thread, $([int]($x.PrivateMemorySize64 / 1MB)) MB"; Stop-Process $e
}
if ($Part -eq 'dark') {
Say 'dark, memory'; Set-Content $load 95
$t = Start-Process out/toaster/Browser.exe -ArgumentList '0', '2200' -PassThru; Start-Sleep 2; $e = Ember @('--open')
for ($i = 0; $i -lt 40 -and -not (Select-String -Path $log -Pattern 'shown Browser memory' -Quiet); $i++) { Start-Sleep -Milliseconds 250 }
Start-Sleep -Milliseconds 1300; Shot 'dark'; Stop-Process $e; $e = Start-Process out/ember/Ember.exe -ArgumentList '--welcome', "--log=$log" -PassThru; Start-Sleep -Milliseconds 2600; Shot 'dark-welcome'; Stop-Process $e; Stop-Process $t
}
foreach ($f in $film) { $f[1].Save("$pwd/out/shots/$($f[0]).png") }
Get-Content $log
$l = Get-Content $log -Raw; $want = @{ heat = 'shown Browser heat home True[\s\S]*gone'; memory = 'shown Browser memory home True[\s\S]*browser closed: True'; welcome = 'resting'; dark = 'shown Browser memory home True' }[$Part]
if ($l -match 'error ' -or $l -notmatch $want) { throw 'Ember did not do what it should' }

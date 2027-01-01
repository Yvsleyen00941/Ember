# Installs the Store package on this machine the way a user gets it, and checks it. Used by the Windows workflow.
# It signs a copy with a certificate that only this machine trusts; the package for the Store stays unsigned.
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes, System.Windows.Forms, System.Drawing
Add-Type 'using System; using System.Runtime.InteropServices; public static class M { [DllImport("user32.dll")] public static extern bool SetProcessDPIAware(); [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y); [DllImport("user32.dll")] public static extern void mouse_event(int f, int x, int y, int d, IntPtr e); }'
[M]::SetProcessDPIAware() | Out-Null
$msix = Get-Item out/Ember-Store-v*.msix; $manifest = [xml](Get-Content out/pack/AppxManifest.xml); $id = $manifest.Package.Identity
$kit = Get-ChildItem "${env:ProgramFiles(x86)}\Windows Kits\10\bin\10.*\x64\signtool.exe" | Sort-Object { [version]$_.Directory.Parent.Name } | Select-Object -Last 1 -ExpandProperty FullName
$cert = New-SelfSignedCertificate -Type Custom -Subject $id.Publisher -KeyUsage DigitalSignature -CertStoreLocation Cert:\CurrentUser\My -TextExtension '2.5.29.37={text}1.3.6.1.5.5.7.3.3', '2.5.29.19={text}'
Export-Certificate -Cert $cert -FilePath out/try.cer | Out-Null; Import-Certificate out/try.cer -CertStoreLocation Cert:\LocalMachine\TrustedPeople | Out-Null
Copy-Item $msix out/try.msix; & $kit sign /fd SHA256 /sha1 $cert.Thumbprint out/try.msix; if ($LASTEXITCODE) { exit 1 }
Add-AppxPackage out/try.msix; $pkg = Get-AppxPackage $id.Name; Write-Host "installed $($pkg.PackageFullName), $($pkg.Status)"

$failed = 0
function Is($got, $want, $what) { if ("$got" -eq "$want") { Write-Host "ok   $what" } else { Write-Host "FAIL ${what}: got $got, want $want"; $script:failed++ } }
# what Windows itself has written down about "open when Windows starts": 0 and 1 are off, 2 is on
function Task { $k = "HKCU:\Software\Classes\Local Settings\Software\Microsoft\Windows\CurrentVersion\AppModel\SystemAppData\$($pkg.PackageFamilyName)\EmberStartup"; $s = (Get-ItemProperty $k -ErrorAction Ignore).State; if ($s -eq 2) { 'on' } else { 'off' } }
function RunKey { [bool](Get-ItemProperty HKCU:\Software\Microsoft\Windows\CurrentVersion\Run -ErrorAction Ignore).Ember }
function Box {
  $w = [Windows.Automation.AutomationElement]::RootElement.FindFirst('Children', (New-Object Windows.Automation.PropertyCondition([Windows.Automation.AutomationElement]::NameProperty, 'Welcome to Ember')))
  if ($w) { $w.FindFirst('Descendants', (New-Object Windows.Automation.PropertyCondition([Windows.Automation.AutomationElement]::ControlTypeProperty, [Windows.Automation.ControlType]::CheckBox))) }
}
function Checked { (Box).GetCurrentPattern([Windows.Automation.TogglePattern]::Pattern).Current.ToggleState }
function Click { $r = (Box).Current.BoundingRectangle; [M]::SetCursorPos([int]($r.X + 8), [int]($r.Y + $r.Height / 2)) | Out-Null; Start-Sleep -Milliseconds 200; [M]::mouse_event(2, 0, 0, 0, [IntPtr]::Zero); [M]::mouse_event(4, 0, 0, 0, [IntPtr]::Zero); Start-Sleep 3 }
function Open { (New-Object -ComObject Shell.Application).MinimizeAll(); Start-Sleep 1; Start-Process "shell:AppsFolder\$($pkg.PackageFamilyName)!Ember"; for ($i = 0; $i -lt 60 -and -not (Box); $i++) { Start-Sleep -Milliseconds 500 }; Start-Sleep 2 }
function Shot($n) { New-Item -ItemType Directory -Force out/shots | Out-Null; $b = [Windows.Forms.Screen]::PrimaryScreen.Bounds; $i = New-Object Drawing.Bitmap $b.Width, $b.Height; $g = [Drawing.Graphics]::FromImage($i); $g.CopyFromScreen(0, 0, 0, 0, $i.Size); $i.Save("$pwd/out/shots/$n.png") }

Is (Task) 'off' 'off after installing'
Open; $e = Get-Process Ember
Is ([bool]$e.Path.StartsWith($pkg.InstallLocation)) True 'runs from the package'
Is (Checked) 'Off' 'the box is off at first'
Click; Is (Task) 'on' 'Windows knows it after a click'; Is (Checked) 'On' 'and the box shows it'; Shot 'store-on'
Is (RunKey) False 'nothing in the Run key'
Click; Is (Task) 'off' 'a second click switches it off'; Click; Is (Task) 'on' 'and a third on again'
Stop-Process $e; Start-Sleep 1; Open
if (-not (Box)) { Open }   # the welcome only comes by itself the first time; opening Ember twice shows it again
Is (Checked) 'On' 'still on after a restart'
Click; Is (Task) 'off' 'and off again'; Is (Checked) 'Off' 'the box too'
Get-Process Ember | Stop-Process; Start-Sleep 1
if ($failed) { throw "$failed failed" }
Set-Content out/family.txt $pkg.PackageFamilyName

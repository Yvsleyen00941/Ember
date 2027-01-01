# Makes the package for the Microsoft Store: out/Ember-Store-v<version>.msix, not signed (the Store does that).
# Name and publisher come from Partner Center > Product identity. Without them it is a package to try things with.
$ErrorActionPreference = 'Stop'
$name = if ($env:STORE_IDENTITY_NAME) { $env:STORE_IDENTITY_NAME } else { 'Ember.TestBuild' }
$publisher = if ($env:STORE_PUBLISHER) { $env:STORE_PUBLISHER } else { 'CN=EmberTestBuild' }
$display = if ($env:STORE_DISPLAY_NAME) { $env:STORE_DISPLAY_NAME } else { 'Ember' }
$version = ([xml](Get-Content windows/Ember/Ember.csproj)).SelectSingleNode("//Version").InnerText
$kit = Get-ChildItem "${env:ProgramFiles(x86)}\Windows Kits\10\bin\10.*\x64\makeappx.exe" | Sort-Object { [version]$_.Directory.Parent.Name } | Select-Object -Last 1 -ExpandProperty DirectoryName
Write-Host "tools $kit"
Remove-Item -Recurse -Force out/store, out/pack -ErrorAction Ignore; New-Item -ItemType Directory -Force out/pack | Out-Null
dotnet build windows/Ember -c Release -v q -p:Store=true -o out/store; if ($LASTEXITCODE) { exit 1 }
Get-ChildItem out/store | Format-Table Name, Length | Out-Host
Copy-Item out/store/Ember.exe out/pack; Copy-Item -Recurse windows/Store/Assets out/pack
$m = (Get-Content windows/Store/AppxManifest.xml -Raw).Replace('#NAME#', $name).Replace('#PUBLISHER#', $publisher).Replace('#DISPLAYNAME#', $display).Replace('#VERSION#', "$version.0")
[IO.File]::WriteAllText("$pwd/out/pack/AppxManifest.xml", $m)
# the index Windows uses to pick the sharpest icon; one file for all sizes
& "$kit\makepri.exe" createconfig /cf out/pri.xml /dq en-us /o | Out-Null; if ($LASTEXITCODE) { exit 1 }
$c = [xml](Get-Content out/pri.xml); $p = $c.resources.SelectSingleNode('packaging'); if ($p) { $c.resources.RemoveChild($p) | Out-Null }; $c.Save("$pwd/out/pri.xml")
& "$kit\makepri.exe" new /pr out/pack /cf out/pri.xml /mn out/pack/AppxManifest.xml /of out/pack/resources.pri /o; if ($LASTEXITCODE) { exit 1 }
& "$kit\makeappx.exe" pack /d out/pack /p "out/Ember-Store-v$version.msix" /o; if ($LASTEXITCODE) { exit 1 }

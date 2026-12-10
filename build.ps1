# Builds CPU-Anzeige.exe with the C# compiler that ships with Windows (.NET Framework 4.x).
# No Visual Studio or SDK needed.
#
# The program itself is the PowerShell script src\CpuAnzeige.ps1. The build embeds it into a small
# C# starter (src\Programm.cs) and compiles the C# classes from the script into the exe.
#
# Usage:  powershell -ExecutionPolicy Bypass -File build.ps1
# Needs:  the libraries listed in lib\README.md inside the lib folder.
# Result: dist\CPU-Anzeige\ and dist\CPU-Anzeige.zip
param([string]$Ebene = "requireAdministrator")
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSCommandPath
$lib = Join-Path $root "lib"
$dist = Join-Path $root "dist"
$csc = Join-Path $env:WINDIR "Microsoft.NET\Framework64\v4.0.30319\csc.exe"
$sma = Join-Path $env:WINDIR "Microsoft.NET\assembly\GAC_MSIL\System.Management.Automation\v4.0_3.0.0.0__31bf3856ad364e35\System.Management.Automation.dll"
$benoetigt = "LibreHardwareMonitorLib.dll", "HidSharp.dll", "BlackSharp.Core.dll", "DiskInfoToolkit.dll", "RAMSPDToolkit-NDD.dll",
             "System.Buffers.dll", "System.Memory.dll", "System.Numerics.Vectors.dll", "System.Runtime.CompilerServices.Unsafe.dll"
foreach ($d in $benoetigt) { if (-not (Test-Path (Join-Path $lib $d))) { throw "Missing lib\$d (see lib\README.md)" } }
if (-not (Test-Path $csc)) { throw "C# compiler not found: $csc" }
if (-not (Test-Path $sma)) { throw "System.Management.Automation.dll not found: $sma" }

$arbeit = Join-Path $env:TEMP ("cpuanzeige-build-" + [guid]::NewGuid().ToString("N"))
[void](New-Item -ItemType Directory -Force $arbeit)
$utf8bom = New-Object System.Text.UTF8Encoding($true)

# 1) Take the C# classes out of the script; the exe gets the script without them
$text = [IO.File]::ReadAllText((Join-Path $root "src\CpuAnzeige.ps1"))
$start = $text.IndexOf("-TypeDefinition @'")
if ($start -lt 0) { throw "Class block not found in src\CpuAnzeige.ps1" }
$blockStart = $text.IndexOf("`n", $start) + 1
$blockEnde = $text.IndexOf("`n'@", $blockStart)
$klassen = $text.Substring($blockStart, $blockEnde - $blockStart)
$addTypeStart = $text.LastIndexOf("Add-Type", $start)
$skript = $text.Substring(0, $addTypeStart) + "# (Klassen fuer das Aussehen stecken in der Exe)" + $text.Substring($blockEnde + 3)
[IO.File]::WriteAllText((Join-Path $arbeit "Klassen.cs"), $klassen, $utf8bom)
[IO.File]::WriteAllText((Join-Path $arbeit "CpuAnzeige.ps1"), $skript, $utf8bom)

# 2) Manifest: administrator rights (needed for the sensors), DPI aware, Windows 10/11
$manifest = @"
<?xml version="1.0" encoding="utf-8"?>
<assembly manifestVersion="1.0" xmlns="urn:schemas-microsoft-com:asm.v1">
  <assemblyIdentity version="1.0.0.0" name="CpuAnzeige.App" type="win32" />
  <trustInfo xmlns="urn:schemas-microsoft-com:asm.v2">
    <security><requestedPrivileges xmlns="urn:schemas-microsoft-com:asm.v3">
      <requestedExecutionLevel level="$Ebene" uiAccess="false" />
    </requestedPrivileges></security>
  </trustInfo>
  <compatibility xmlns="urn:schemas-microsoft-com:compatibility.v1">
    <application><supportedOS Id="{8e0f7a12-bfb3-4fe8-b9a5-48fd50a15a9a}" /></application>
  </compatibility>
  <application xmlns="urn:schemas-microsoft-com:asm.v3">
    <windowsSettings><dpiAware xmlns="http://schemas.microsoft.com/SMI/2005/WindowsSettings">true</dpiAware></windowsSettings>
  </application>
</assembly>
"@
$mf = Join-Path $arbeit "app.manifest"
[IO.File]::WriteAllText($mf, $manifest, (New-Object System.Text.UTF8Encoding($false)))

# 3) Compile
$ziel = Join-Path $dist "CPU-Anzeige"
if (Test-Path $ziel) { Remove-Item $ziel -Recurse -Force }
[void](New-Item -ItemType Directory -Force $ziel)
$out = & $csc /nologo /target:winexe "/out:$ziel\CPU-Anzeige.exe" "/win32icon:$(Join-Path $root 'src\CPU-Anzeige.ico')" "/win32manifest:$mf" `
    "/resource:$(Join-Path $arbeit 'CpuAnzeige.ps1'),CpuAnzeige.ps1" `
    "/reference:System.Windows.Forms.dll" "/reference:System.Drawing.dll" "/reference:System.Management.dll" `
    "/reference:System.Windows.Forms.DataVisualization.dll" "/reference:$sma" `
    (Join-Path $root "src\Programm.cs") (Join-Path $arbeit "Klassen.cs") 2>&1
if ($LASTEXITCODE -ne 0) { $out | ForEach-Object { Write-Host $_ }; throw "Compiler error" }
Remove-Item $arbeit -Recurse -Force -ErrorAction SilentlyContinue

# 4) Libraries, licenses, zip
foreach ($d in $benoetigt) { Copy-Item (Join-Path $lib $d) $ziel }
Copy-Item (Join-Path $root "LICENSE"), (Join-Path $root "THIRD-PARTY-NOTICES.md") $ziel
Copy-Item (Join-Path $root "licenses") $ziel -Recurse
Add-Type -AssemblyName System.IO.Compression.FileSystem
$zip = "$ziel.zip"
if (Test-Path $zip) { Remove-Item $zip }
[IO.Compression.ZipFile]::CreateFromDirectory($ziel, $zip, [IO.Compression.CompressionLevel]::Optimal, $false)
"Built: $zip (" + [int]((Get-Item $zip).Length / 1KB) + " KB)"

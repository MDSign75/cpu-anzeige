# lib

Put these libraries here before running `build.ps1`. They are not part of the repository.
The release zips already contain them.

| File | Version | Source | License |
|---|---|---|---|
| LibreHardwareMonitorLib.dll | 0.9.6 | NuGet `LibreHardwareMonitorLib` or the LibreHardwareMonitor release | MPL-2.0 |
| HidSharp.dll | 2.6.4 | NuGet `HidSharp` | Apache-2.0 |
| BlackSharp.Core.dll | 1.0.7 | NuGet (dependency of LibreHardwareMonitorLib) | MPL-2.0 |
| DiskInfoToolkit.dll | 1.1.2 | NuGet (dependency of LibreHardwareMonitorLib) | MPL-2.0 |
| RAMSPDToolkit-NDD.dll | 1.4.2 | NuGet (dependency of LibreHardwareMonitorLib) | MPL-2.0 |
| System.Buffers.dll, System.Memory.dll, System.Numerics.Vectors.dll, System.Runtime.CompilerServices.Unsafe.dll | net461/netstandard2.0 builds | NuGet | MIT |

Use the .NET Framework (net472 / net461) builds of each package.

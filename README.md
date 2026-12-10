# CPU-Anzeige

Windows program that shows live CPU values with history graphs: temperature, load, clock, power and voltage.
It also lists the three programs with the highest CPU load and the three with the most memory.

[Deutsche Beschreibung](README.de.md)

| View A (one graph) | View B (stacked graphs) |
|---|---|
| ![View A](screenshots/ansicht-a.png) | ![View B](screenshots/ansicht-b.png) |

## Features

- Two views: **A** shows one graph with a switch for the value group, **B** shows one graph per group, stacked.
- Tiles with the current values. The "Auswahl" (selection) dialog sets which values appear as a tile and which in a graph.
- Graphs for 5 minutes up to 24 hours. Zoom with the mouse wheel or by dragging a frame, double-click goes back to live view. Hovering shows all values at that time.
- Measuring interval 1, 5, 10, 30 or 60 seconds (default 5).
- Scaling per graph: fixed, dynamic, or dynamic without spikes.
- Top 3 programs by CPU load and by memory in the header, counted like Task Manager (private working set, child processes added to their program).
- History is saved to one CSV file per day and loaded again at start, so the graphs continue after a restart. "Graphen neu beginnen" clears the graphs and keeps the files.
- Light or dark, following the Windows setting. Starts maximized, F11 toggles full screen.

## Requirements

- Windows 10 or 11 with .NET Framework 4.7.2 or newer (included in current Windows versions).
- Administrator rights. Windows asks once at every start, because the sensors can only be read with them.
- The [PawnIO](https://pawnio.eu) driver. LibreHardwareMonitor uses it to read temperatures, power and voltage. Without it, those values stay empty.

Tested on an Intel Core i5-5300U and an Intel Core i7-4810MQ.

## Install

1. Download `CPU-Anzeige.zip` from the [releases](https://github.com/MDSign75/cpu-anzeige/releases) and unpack it to a permanent folder, for example `C:\Tools\CPU-Anzeige`.
2. Start `CPU-Anzeige.exe` and confirm the administrator prompt. A desktop shortcut is handy.
3. To update, close the program and replace `CPU-Anzeige.exe`. Settings and history stay.

The program writes `einstellungen.json` (settings) and the folder `verlauf` (history) next to the exe. Old history files are not deleted automatically. At a 1 second interval they grow by about 11 MB per day, so delete old days now and then.

The user interface is in German.

## Antivirus warnings

The exe is new and not code-signed. It requests administrator rights, reads hardware sensors and runs an embedded PowerShell script. Some antivirus programs flag this as suspicious. The full source is in `src`, and you can build it yourself. If needed, add an exception for the program folder.

## Build

The build uses the C# compiler that ships with Windows (.NET Framework 4.x). No Visual Studio needed.

1. Put the libraries listed in `lib/README.md` into `lib`.
2. Run `powershell -ExecutionPolicy Bypass -File build.ps1`.
3. The program and the release zip are in `dist`.

## How it is built

The program logic is the PowerShell script `src/CpuAnzeige.ps1`. The build takes the C# classes for drawing out of the script, compiles them together with the small starter `src/Programm.cs`, and embeds the rest of the script in the exe. At start, the exe runs the script in its own PowerShell runspace. The sensors come from [LibreHardwareMonitor](https://github.com/LibreHardwareMonitor/LibreHardwareMonitor), and only its CPU section is switched on.

## License

The code in this repository is under the MIT license, see `LICENSE`. The bundled libraries keep their own licenses, see `THIRD-PARTY-NOTICES.md`.

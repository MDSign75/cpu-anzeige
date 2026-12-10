# CPU-Anzeige

Windows-Programm, das die Werte der CPU live mit Verlaufsgraphen zeigt: Temperatur, Auslastung, Takt, Leistung und Spannung.
Dazu nennt es die drei Programme mit der größten CPU-Last und die drei mit dem meisten Arbeitsspeicher.

[English description](README.md)

| Ansicht A (ein Graph) | Ansicht B (gestapelt) |
|---|---|
| ![Ansicht A](screenshots/ansicht-a.png) | ![Ansicht B](screenshots/ansicht-b.png) |

## Was es kann

- Zwei Ansichten: **A** zeigt einen Graphen mit Umschalter für die Wertegruppe, **B** einen Graphen pro Gruppe untereinander.
- Kacheln mit den aktuellen Werten. Im Fenster „Auswahl“ legst du fest, welcher Wert als Kachel und welcher im Graphen erscheint.
- Graphen von 5 Minuten bis 24 Stunden. Zoom mit dem Mausrad oder durch Aufziehen eines Rahmens, Doppelklick führt zurück zur Live-Ansicht. Beim Überfahren mit der Maus stehen alle Werte zu diesem Zeitpunkt in einer Tafel.
- Messintervall 1, 5, 10, 30 oder 60 Sekunden (Standard 5).
- Skalierung je Graph: fest, dynamisch oder dynamisch ohne Spitzen.
- Top 3 der Programme nach CPU-Last und nach Arbeitsspeicher in der Kopfzeile, gezählt wie im Task-Manager (privater Arbeitsspeicher, Unterprozesse zum Programm gerechnet).
- Der Verlauf wird pro Tag in eine CSV-Datei geschrieben und beim Start wieder geladen. Die Graphen laufen nach einem Neustart also weiter. „Graphen neu beginnen“ leert die Anzeige, die Dateien bleiben.
- Hell oder dunkel nach der Windows-Einstellung. Startet maximiert, F11 schaltet auf Vollbild.

## Voraussetzungen

- Windows 10 oder 11 mit .NET Framework 4.7.2 oder neuer (in aktuellen Windows-Versionen enthalten).
- Administratorrechte. Windows fragt bei jedem Start einmal nach, weil sich die Sensoren nur so auslesen lassen.
- Der Treiber [PawnIO](https://pawnio.eu). LibreHardwareMonitor liest damit Temperatur, Leistung und Spannung. Ohne ihn bleiben diese Werte leer.

Getestet auf einem Intel Core i5-5300U und einem Intel Core i7-4810MQ.

## Einrichten

1. `CPU-Anzeige.zip` aus den [Releases](https://github.com/MDSign75/cpu-anzeige/releases) laden und in einen festen Ordner entpacken, zum Beispiel `C:\Tools\CPU-Anzeige`.
2. `CPU-Anzeige.exe` starten und die Nachfrage nach Administratorrechten bestätigen. Eine Verknüpfung auf dem Desktop ist praktisch.
3. Für ein Update das Programm beenden und `CPU-Anzeige.exe` ersetzen. Einstellungen und Verlauf bleiben erhalten.

Das Programm legt neben der Exe die Datei `einstellungen.json` und den Ordner `verlauf` an. Alte Verlaufsdateien werden nicht automatisch gelöscht. Bei 1 Sekunde Messintervall kommen etwa 11 MB pro Tag dazu, alte Tage also ab und zu löschen.

## Warnungen von Virenscannern

Die Exe ist neu und nicht signiert. Sie verlangt Administratorrechte, liest Hardware-Sensoren und führt ein eingebettetes PowerShell-Skript aus. Manche Virenscanner halten das für verdächtig. Der komplette Quelltext liegt in `src`, du kannst das Programm selbst bauen. Notfalls eine Ausnahme für den Programmordner eintragen.

## Selbst bauen

Gebaut wird mit dem C#-Compiler, der in Windows steckt (.NET Framework 4.x). Visual Studio ist nicht nötig.

1. Die Bibliotheken aus `lib/README.md` in den Ordner `lib` legen.
2. `powershell -ExecutionPolicy Bypass -File build.ps1` ausführen.
3. Programm und Release-Zip liegen danach in `dist`.

## Aufbau

Die Programmlogik ist das PowerShell-Skript `src/CpuAnzeige.ps1`. Beim Bauen werden die C#-Klassen für die Darstellung aus dem Skript gelöst und zusammen mit dem kleinen Startprogramm `src/Programm.cs` übersetzt. Den Rest des Skripts bettet der Bau in die Exe ein. Beim Start führt die Exe das Skript in einer eigenen PowerShell-Umgebung aus. Die Sensoren liefert [LibreHardwareMonitor](https://github.com/LibreHardwareMonitor/LibreHardwareMonitor), davon ist nur der Bereich CPU eingeschaltet.

## Lizenz

Der Code in diesem Projekt steht unter der MIT-Lizenz, siehe `LICENSE`. Die mitgelieferten Bibliotheken behalten ihre eigenen Lizenzen, siehe `THIRD-PARTY-NOTICES.md`.

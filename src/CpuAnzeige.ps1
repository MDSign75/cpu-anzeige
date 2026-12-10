# CPU-Anzeige (final) im hellen/dunklen "Apple"-Look, Ansicht A (ein Graph mit Umschalter) oder B (gestapelte Graphen): Kacheln, Verlaufsgraph, Speicherung, Zoom und frei waehlbare Werte
# (nutzt LibreHardwareMonitorLib). Startet sich bei Bedarf selbst als Administrator.
# Verlauf:   alle 5 Sekunden in .\verlauf\temperaturverlauf-JJJJ-MM-TT.csv, beim Start werden die letzten 24 Stunden geladen.
# Auswahl:   Knopf "Auswahl" oben - je Wert Haken fuer Kachel und/oder Graph. Gespeichert in einstellungen.json.
# Zoom:      Mausrad = Zeitachse, Rahmen ziehen = Ausschnitt, Doppelklick oder "Zoom zuruecksetzen" = Live-Ansicht.
# Farben:    folgt automatisch dem hellen/dunklen Modus von Windows.

# Eigener Pfad: als Skript $PSCommandPath, als Exe die von der Exe gesetzte Variable ExePfad
$meinPfad = $PSCommandPath
if (-not $meinPfad -and $global:ExePfad) { $meinPfad = $global:ExePfad }
$istAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $istAdmin) {
    Start-Process powershell.exe -Verb RunAs -ArgumentList "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$meinPfad`""
    exit
}

$ordner = Split-Path -Parent $meinPfad
Get-ChildItem $ordner -Filter *.dll | ForEach-Object { try { [void][Reflection.Assembly]::LoadFrom($_.FullName) } catch {} }

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Windows.Forms.DataVisualization
Add-Type -AssemblyName System.Drawing

Add-Type -ReferencedAssemblies System.Windows.Forms, System.Drawing, System.Management, System.Windows.Forms.DataVisualization -TypeDefinition @'
using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Text;
using System.Drawing.Imaging;
using System.Diagnostics;
using System.Collections.Generic;
using System.Management;
using System.Windows.Forms;
using System.Runtime.InteropServices;

public static class Sys {
    [DllImport("dwmapi.dll")] static extern int DwmSetWindowAttribute(IntPtr h, int a, ref int v, int s);
    [DllImport("user32.dll")] static extern bool SetProcessDPIAware();
    public static void Dunkel(IntPtr h, bool d) { int v = d ? 1 : 0; try { DwmSetWindowAttribute(h, 20, ref v, 4); } catch { } }
    public static void Scharf() { try { SetProcessDPIAware(); } catch { } }
}

public static class Rund {
    public static GraphicsPath Pfad(Rectangle r, int rad) {
        GraphicsPath p = new GraphicsPath();
        int d = rad * 2;
        p.AddArc(r.X, r.Y, d, d, 180, 90);
        p.AddArc(r.Right - d, r.Y, d, d, 270, 90);
        p.AddArc(r.Right - d, r.Bottom - d, d, d, 0, 90);
        p.AddArc(r.X, r.Bottom - d, d, d, 90, 90);
        p.CloseFigure();
        return p;
    }
}

public class KartePanel : Panel {
    public Color Fuell = Color.White;
    public Color Rand = Color.Transparent;
    public Color Hintergrund = Color.White;
    public int Radius = 14;
    public KartePanel() {
        SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.UserPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw, true);
    }
    protected override void OnPaint(PaintEventArgs e) {
        Graphics g = e.Graphics;
        g.Clear(Hintergrund);
        g.SmoothingMode = SmoothingMode.AntiAlias;
        Rectangle r = new Rectangle(0, 0, Width - 1, Height - 1);
        using (GraphicsPath p = Rund.Pfad(r, Radius))
        using (SolidBrush b = new SolidBrush(Fuell))
        using (Pen pen = new Pen(Rand)) {
            g.FillPath(b, p);
            g.DrawPath(pen, p);
        }
    }
}

public class PillButton : Control {
    public bool Aktiv = false;
    public Color FarbeAktiv = Color.White;
    public Color FarbeHover = Color.Gainsboro;
    public Color FarbeText = Color.Black;
    public Color FarbeTextAktiv = Color.Black;
    public Color Hintergrund = Color.White;
    public int Radius = 9;
    bool hover = false;
    public PillButton() {
        SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.UserPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw, true);
        Cursor = Cursors.Hand;
    }
    protected override void OnMouseEnter(EventArgs e) { hover = true; Invalidate(); base.OnMouseEnter(e); }
    protected override void OnMouseLeave(EventArgs e) { hover = false; Invalidate(); base.OnMouseLeave(e); }
    protected override void OnPaint(PaintEventArgs e) {
        Graphics g = e.Graphics;
        g.Clear(Hintergrund);
        g.SmoothingMode = SmoothingMode.AntiAlias;
        g.TextRenderingHint = TextRenderingHint.ClearTypeGridFit;
        Rectangle r = new Rectangle(0, 0, Width - 1, Height - 1);
        if (Aktiv || hover) {
            using (GraphicsPath p = Rund.Pfad(r, Radius))
            using (SolidBrush b = new SolidBrush(Aktiv ? FarbeAktiv : FarbeHover)) {
                g.FillPath(b, p);
            }
        }
        StringFormat sf = new StringFormat();
        sf.Alignment = StringAlignment.Center;
        sf.LineAlignment = StringAlignment.Center;
        using (SolidBrush t = new SolidBrush(Aktiv ? FarbeTextAktiv : FarbeText)) {
            g.DrawString(Text, Font, t, new RectangleF(0, 0, Width, Height), sf);
        }
    }
}
// Zeichnet die kleine Wertetafel (Namen links, Werte rechts) in ein Bild mit Transparenz
public class TipBild {
    public Color Fuell = Color.White;
    public Color Rand = Color.Gray;
    public Color FarbeN = Color.Gray;
    public Color FarbeW = Color.Black;
    public Color[] NamenFarben = null;
    public Font FontN = null;
    public Font FontW = null;
    public string[] Namen = new string[0];
    public string[] Werte = new string[0];
    public int Radius = 8;
    public int PadX = 10;
    public int PadY = 7;
    public int Abstand = 18;
    public int Alpha = 240;
    public float Dpi = 96f;

    public Bitmap Erzeuge() {
        Font fn = FontN;
        Font fw = FontW;
        StringFormat sf = StringFormat.GenericTypographic;
        sf.FormatFlags |= StringFormatFlags.MeasureTrailingSpaces;
        float bn = 0, bw = 0, zeile;
        using (Bitmap m = new Bitmap(1, 1))
        using (Graphics g0 = Graphics.FromImage(m)) {
            m.SetResolution(Dpi, Dpi);
            g0.TextRenderingHint = TextRenderingHint.AntiAliasGridFit;
            foreach (string s in Namen) { float w = g0.MeasureString(s, fn, 4000, sf).Width; if (w > bn) bn = w; }
            foreach (string s in Werte) { float w = g0.MeasureString(s, fw, 4000, sf).Width; if (w > bw) bw = w; }
            zeile = Math.Max(fn.GetHeight(g0), fw.GetHeight(g0)) + 2;
        }
        int breite = (int)Math.Ceiling(PadX * 2 + bn + (Werte.Length > 0 ? Abstand + bw : 0));
        int hoehe = (int)Math.Ceiling(PadY * 2 + zeile * Math.Max(Namen.Length, 1));
        Bitmap bmp = new Bitmap(breite, hoehe, PixelFormat.Format32bppArgb);
        bmp.SetResolution(Dpi, Dpi);
        using (Graphics g = Graphics.FromImage(bmp)) {
            g.SmoothingMode = SmoothingMode.AntiAlias;
            g.TextRenderingHint = TextRenderingHint.AntiAliasGridFit;
            using (GraphicsPath p = Rund.Pfad(new Rectangle(0, 0, breite - 1, hoehe - 1), Radius))
            using (SolidBrush b = new SolidBrush(Color.FromArgb(Alpha, Fuell)))
            using (Pen pen = new Pen(Rand)) {
                g.FillPath(b, p);
                g.DrawPath(pen, p);
            }
            using (SolidBrush bwB = new SolidBrush(FarbeW)) {
                for (int i = 0; i < Namen.Length; i++) {
                    Color fc = (NamenFarben != null && i < NamenFarben.Length) ? NamenFarben[i] : FarbeN;
                    using (SolidBrush bnB = new SolidBrush(fc)) { g.DrawString(Namen[i], fn, bnB, PadX, PadY + i * zeile, sf); }
                }
                for (int i = 0; i < Werte.Length; i++) { g.DrawString(Werte[i], fw, bwB, PadX + bn + Abstand, PadY + i * zeile, sf); }
            }
        }
        return bmp;
    }

    // schmale senkrechte Linie
    public static Bitmap LinieBild(int hoehe, Color farbe, int alpha) {
        Bitmap bmp = new Bitmap(1, Math.Max(1, hoehe), PixelFormat.Format32bppArgb);
        for (int y = 0; y < bmp.Height; y++) { bmp.SetPixel(0, y, Color.FromArgb(alpha, farbe)); }
        return bmp;
    }
}

// Durchsichtiges Fenster ohne Rahmen, das Maus und Fokus nicht abfaengt. Es liegt ueber dem Hauptfenster und
// wird mit UpdateLayeredWindow gezeichnet: Verschieben kostet nichts und hinterlaesst keine Spuren im Diagramm.
public class SchwebeFenster : Form {
    [StructLayout(LayoutKind.Sequential)] struct POINT { public int x, y; public POINT(int a, int b) { x = a; y = b; } }
    [StructLayout(LayoutKind.Sequential)] struct SIZE { public int cx, cy; public SIZE(int a, int b) { cx = a; cy = b; } }
    [StructLayout(LayoutKind.Sequential, Pack = 1)] struct BLENDFUNCTION { public byte BlendOp, BlendFlags, SourceConstantAlpha, AlphaFormat; }
    [DllImport("user32.dll")] static extern bool UpdateLayeredWindow(IntPtr hwnd, IntPtr hdcDst, ref POINT pptDst, ref SIZE psize, IntPtr hdcSrc, ref POINT pptSrc, int crKey, ref BLENDFUNCTION pblend, int dwFlags);
    [DllImport("user32.dll")] static extern IntPtr GetDC(IntPtr hWnd);
    [DllImport("user32.dll")] static extern int ReleaseDC(IntPtr hWnd, IntPtr hDC);
    [DllImport("gdi32.dll")] static extern IntPtr CreateCompatibleDC(IntPtr hDC);
    [DllImport("gdi32.dll")] static extern bool DeleteDC(IntPtr hdc);
    [DllImport("gdi32.dll")] static extern IntPtr SelectObject(IntPtr hDC, IntPtr hObject);
    [DllImport("gdi32.dll")] static extern bool DeleteObject(IntPtr hObject);

    Form besitzer;
    bool gezeigt = false;

    public SchwebeFenster(Form owner) {
        besitzer = owner;
        FormBorderStyle = FormBorderStyle.None;
        ShowInTaskbar = false;
        StartPosition = FormStartPosition.Manual;
    }
    protected override CreateParams CreateParams {
        get {
            CreateParams cp = base.CreateParams;
            cp.ExStyle |= 0x00080000 | 0x00000020 | 0x08000000 | 0x00000080; // LAYERED | TRANSPARENT | NOACTIVATE | TOOLWINDOW
            return cp;
        }
    }
    protected override bool ShowWithoutActivation { get { return true; } }

    public void Setze(Bitmap bmp, int x, int y) {
        if (!gezeigt) { Show(besitzer); gezeigt = true; }
        else if (!Visible) { Visible = true; }
        IntPtr screenDc = GetDC(IntPtr.Zero);
        IntPtr memDc = CreateCompatibleDC(screenDc);
        IntPtr hBmp = IntPtr.Zero;
        IntPtr alt = IntPtr.Zero;
        try {
            hBmp = bmp.GetHbitmap(Color.FromArgb(0));
            alt = SelectObject(memDc, hBmp);
            SIZE groesse = new SIZE(bmp.Width, bmp.Height);
            POINT quelle = new POINT(0, 0);
            POINT ziel = new POINT(x, y);
            BLENDFUNCTION bf = new BLENDFUNCTION();
            bf.BlendOp = 0; bf.BlendFlags = 0; bf.SourceConstantAlpha = 255; bf.AlphaFormat = 1;
            UpdateLayeredWindow(Handle, screenDc, ref ziel, ref groesse, memDc, ref quelle, 0, ref bf, 2);
        } finally {
            if (hBmp != IntPtr.Zero) { SelectObject(memDc, alt); DeleteObject(hBmp); }
            DeleteDC(memDc);
            ReleaseDC(IntPtr.Zero, screenDc);
        }
    }
    public void Verbergen() { if (gezeigt && Visible) { Visible = false; } }
}
// Eigene Legende in einer Zeile (Farblinie + Name je Eintrag), exakt gemessen. Laesst die Maus durch.
public class LegendenZeile : Control {
    public string[] Namen = new string[0];
    public Color[] Farben = new Color[0];
    public float[] Staerken = new float[0];
    public Color FarbeText = Color.White;
    public Font Schrift = null;
    public int Linie = 20;
    public int Luecke = 6;
    public int Abstand = 18;
    public float Skala = 1f;
    public LegendenZeile() {
        SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.UserPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw, true);
        SetStyle(ControlStyles.Selectable, false);
    }
    const TextFormatFlags Flags = TextFormatFlags.NoPadding | TextFormatFlags.NoPrefix | TextFormatFlags.SingleLine;
    public void Anpassen() {
        int x = 0;
        for (int i = 0; i < Namen.Length; i++) {
            int w = TextRenderer.MeasureText(Namen[i], Schrift, new Size(4000, 100), Flags).Width;
            x += Linie + Luecke + w;
            if (i < Namen.Length - 1) { x += Abstand; }
        }
        Size = new Size(Math.Max(1, x + 2), Schrift.Height + 2);
        Invalidate();
    }
    protected override void OnPaint(PaintEventArgs e) {
        Graphics g = e.Graphics;
        g.Clear(BackColor);
        g.SmoothingMode = SmoothingMode.AntiAlias;
        int x = 0;
        int mitte = Height / 2;
        for (int i = 0; i < Namen.Length; i++) {
            Color c = i < Farben.Length ? Farben[i] : FarbeText;
            float s = (i < Staerken.Length ? Staerken[i] : 2f) * Skala;
            using (Pen pen = new Pen(c, s)) { g.DrawLine(pen, x, mitte, x + Linie, mitte); }
            int tw = TextRenderer.MeasureText(Namen[i], Schrift, new Size(4000, 100), Flags).Width;
            TextRenderer.DrawText(g, Namen[i], Schrift, new Point(x + Linie + Luecke, (Height - Schrift.Height) / 2), FarbeText, Flags);
            x += Linie + Luecke + tw + Abstand;
        }
    }
    protected override void WndProc(ref Message m) {
        if (m.Msg == 0x84) { m.Result = (IntPtr)(-1); return; }
        base.WndProc(ref m);
    }
}
// Misst im Hintergrund (alle 1,5 s), welche Programme gerade am meisten CPU und Arbeitsspeicher brauchen.
// Zusammengefasst wird wie im Task-Manager: Unterprozesse zaehlen zum Programm, das sie gestartet hat (z. B. WebView2 zu Teams).
// Speicher = "privater Arbeitssatz" (wie die Spalte "Arbeitsspeicher" im Task-Manager), ohne gemeinsam genutzte Bereiche.
public class TopErgebnis {
    public string[] CpuNamen = new string[0];
    public double[] CpuWerte = new double[0];
    public string[] RamNamen = new string[0];
    public double[] RamWerte = new double[0];
}

public static class ProzessMessung {
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    struct PROCESSENTRY32 {
        public uint dwSize; public uint cntUsage; public uint th32ProcessID; public IntPtr th32DefaultHeapID;
        public uint th32ModuleID; public uint cntThreads; public uint th32ParentProcessID; public int pcPriClassBase; public uint dwFlags;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 260)] public string szExeFile;
    }
    [DllImport("kernel32.dll")] static extern IntPtr CreateToolhelp32Snapshot(uint flags, uint pid);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern bool Process32FirstW(IntPtr h, ref PROCESSENTRY32 e);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern bool Process32NextW(IntPtr h, ref PROCESSENTRY32 e);
    [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);
    [StructLayout(LayoutKind.Sequential)]
    struct PMC2 {
        public uint cb; public uint PageFaultCount;
        public UIntPtr PeakWorkingSetSize; public UIntPtr WorkingSetSize; public UIntPtr QuotaPeakPagedPoolUsage; public UIntPtr QuotaPagedPoolUsage;
        public UIntPtr QuotaPeakNonPagedPoolUsage; public UIntPtr QuotaNonPagedPoolUsage; public UIntPtr PagefileUsage; public UIntPtr PeakPagefileUsage;
        public UIntPtr PrivateUsage; public UIntPtr PrivateWorkingSetSize; public ulong SharedCommitUsage;
    }
    [DllImport("kernel32.dll")] static extern IntPtr OpenProcess(uint access, bool inherit, int pid);
    [DllImport("kernel32.dll", EntryPoint = "K32GetProcessMemoryInfo")] static extern bool GetProcessMemoryInfo(IntPtr h, ref PMC2 c, uint cb);

    public static volatile TopErgebnis Aktuell = null;
    static Dictionary<int, long> alt = new Dictionary<int, long>();
    static DateTime altZeit = DateTime.MinValue;
    static Dictionary<string, string> namen = new Dictionary<string, string>();
    static System.Threading.Timer timer = null;
    static int laeuft = 0;
    static readonly string[] Wurzelstopp = new string[] { "explorer", "services", "svchost", "wininit", "winlogon", "csrss", "smss", "system", "userinit", "runtimebroker", "sihost", "taskhostw", "dllhost", "wmiprvse", "fontdrvhost", "dwm", "conhost", "ctfmon", "searchhost", "startmenuexperiencehost", "shellexperiencehost" };
    static readonly string[] Ausblenden = new string[] { "idle", "system", "memory compression", "registry", "secure system", "interrupts", "system interrupts" };

    public static void Starten() {
        if (timer != null) { return; }
        timer = new System.Threading.Timer(delegate(object s) { Zyklus(); }, null, 0, 2000);
    }
    public static void Stoppen() {
        if (timer != null) { timer.Dispose(); timer = null; }
    }
    static void Zyklus() {
        if (System.Threading.Interlocked.Exchange(ref laeuft, 1) == 1) { return; }
        try { Messen(3); } catch { }
        finally { laeuft = 0; }
    }

    static bool In(string[] liste, string name) {
        for (int i = 0; i < liste.Length; i++) { if (liste[i] == name) { return true; } }
        return false;
    }

    static string Saeubern(string s) {
        if (s == null) { return ""; }
        System.Text.StringBuilder sb = new System.Text.StringBuilder();
        foreach (char c in s) {
            if (char.IsControl(c)) { continue; }
            if ((c >= (char)0x200B && c <= (char)0x200F) || c == (char)0xFEFF || c == (char)0x00A0 || c == (char)0x202A || c == (char)0x202C) { continue; }
            sb.Append(c);
        }
        return sb.ToString().Trim();
    }

    static string Anzeigename(string key, int pid) {
        string d;
        if (namen.TryGetValue(key, out d)) { return d; }
        string r = key.Length > 0 ? char.ToUpper(key[0]) + key.Substring(1) : key;
        if (key == "svchost") { r = "Windows-Dienste"; }
        else if (key == "cpu-anzeige") { r = "CPU-Anzeige"; }
        else {
            try {
                using (Process p = Process.GetProcessById(pid)) {
                    string datei = p.MainModule.FileName;
                    string beschr = Saeubern(FileVersionInfo.GetVersionInfo(datei).FileDescription);
                    if (beschr.Length > 0 && beschr.Length <= 40) { r = beschr; }
                }
            } catch { }
        }
        r = Saeubern(r);
        if (r.Length == 0) { r = key; }
        namen[key] = r;
        return r;
    }

    static void Top(Dictionary<string, double> d, Dictionary<string, int> repr, int n, out string[] ns, out double[] ws) {
        List<KeyValuePair<string, double>> l = new List<KeyValuePair<string, double>>(d);
        l.Sort(delegate(KeyValuePair<string, double> a, KeyValuePair<string, double> b) { return b.Value.CompareTo(a.Value); });
        int m = Math.Min(n, l.Count);
        ns = new string[m]; ws = new double[m];
        for (int i = 0; i < m; i++) { ns[i] = Anzeigename(l[i].Key, repr[l[i].Key]); ws[i] = l[i].Value; }
    }

    [DllImport("ntdll.dll")] static extern int NtQuerySystemInformation(int klasse, IntPtr puffer, int laenge, out int rueck);
    static IntPtr ntPuffer = IntPtr.Zero;
    static int ntGroesse = 0;

    // Schnelle Messung: alle Prozesse mit einem Aufruf (Name, Eltern, CPU-Zeit, privater Arbeitssatz). Liefert false, wenn das nicht klappt.
    static bool MessenNt(int anzahl) {
        if (IntPtr.Size != 8) { return false; }
        if (ntPuffer == IntPtr.Zero) { ntGroesse = 1 << 20; ntPuffer = Marshal.AllocHGlobal(ntGroesse); }
        int status = -1;
        int rueck = 0;
        for (int versuch = 0; versuch < 6; versuch++) {
            status = NtQuerySystemInformation(5, ntPuffer, ntGroesse, out rueck);
            if (status == unchecked((int)0xC0000004)) {
                Marshal.FreeHGlobal(ntPuffer);
                ntGroesse = Math.Max(rueck + 65536, ntGroesse * 2);
                ntPuffer = Marshal.AllocHGlobal(ntGroesse);
                continue;
            }
            break;
        }
        if (status != 0) { return false; }

        DateTime jetzt = DateTime.UtcNow;
        double sek = altZeit == DateTime.MinValue ? 0 : (jetzt - altZeit).TotalSeconds;
        Dictionary<int, int> eltern = new Dictionary<int, int>();
        Dictionary<int, string> exe = new Dictionary<int, string>();
        Dictionary<int, long> cpuT = new Dictionary<int, long>();
        Dictionary<int, double> pws = new Dictionary<int, double>();
        long off = 0;
        while (true) {
            IntPtr e = new IntPtr(ntPuffer.ToInt64() + off);
            int next = Marshal.ReadInt32(e, 0);
            long pw = Marshal.ReadInt64(e, 8);
            long user = Marshal.ReadInt64(e, 40);
            long kern = Marshal.ReadInt64(e, 48);
            int nlen = (ushort)Marshal.ReadInt16(e, 56);
            IntPtr nbuf = Marshal.ReadIntPtr(e, 64);
            int pid = (int)Marshal.ReadIntPtr(e, 80).ToInt64();
            int ppid = (int)Marshal.ReadIntPtr(e, 88).ToInt64();
            string name = (nlen > 0 && nbuf != IntPtr.Zero) ? Marshal.PtrToStringUni(nbuf, nlen / 2) : (pid == 0 ? "Idle" : "System");
            name = name.ToLower();
            if (name.EndsWith(".exe")) { name = name.Substring(0, name.Length - 4); }
            eltern[pid] = ppid; exe[pid] = name; cpuT[pid] = user + kern; pws[pid] = (double)pw;
            if (next == 0) { break; }
            off += next;
        }

        Dictionary<int, long> neu = new Dictionary<int, long>();
        Dictionary<string, double> cpu = new Dictionary<string, double>();
        Dictionary<string, double> ram = new Dictionary<string, double>();
        Dictionary<string, int> repr = new Dictionary<string, int>();
        foreach (KeyValuePair<int, string> kv in exe) {
            int pid = kv.Key;
            if (pid == 0) { continue; }
            int wurzel = pid;
            for (int tiefe = 0; tiefe < 12; tiefe++) {
                int el;
                if (!eltern.TryGetValue(wurzel, out el) || el == 0 || !exe.ContainsKey(el) || el == wurzel) { break; }
                if (In(Wurzelstopp, exe[el])) { break; }
                wurzel = el;
            }
            string key = exe[wurzel];
            if (In(Ausblenden, key)) { continue; }
            if (!repr.ContainsKey(key)) { repr[key] = wurzel; }
            double bisher;
            ram[key] = (ram.TryGetValue(key, out bisher) ? bisher : 0) + pws[pid];
            long ticks = cpuT[pid];
            neu[pid] = ticks;
            double c = 0;
            long vorher;
            if (sek > 0.2 && alt.TryGetValue(pid, out vorher)) {
                c = ((ticks - vorher) / 1e7) / (sek * Environment.ProcessorCount) * 100.0;
                if (c < 0) { c = 0; }
            }
            double cb;
            cpu[key] = (cpu.TryGetValue(key, out cb) ? cb : 0) + c;
        }
        alt = neu; altZeit = jetzt;
        TopErgebnis erg = new TopErgebnis();
        Top(cpu, repr, anzahl, out erg.CpuNamen, out erg.CpuWerte);
        Top(ram, repr, anzahl, out erg.RamNamen, out erg.RamWerte);
        Aktuell = erg;
        return true;
    }

    public static void Messen(int anzahl) {
        bool ok = false;
        try { ok = MessenNt(anzahl); } catch { ok = false; }
        if (!ok) { MessenAlt(anzahl); }
    }

    // Langsamere Ersatzmessung ueber die einzelnen Prozesse (falls der schnelle Weg nicht verfuegbar ist)
    static void MessenAlt(int anzahl) {
        DateTime jetzt = DateTime.UtcNow;
        double sek = altZeit == DateTime.MinValue ? 0 : (jetzt - altZeit).TotalSeconds;

        // Prozessbaum (wer hat wen gestartet)
        Dictionary<int, int> eltern = new Dictionary<int, int>();
        Dictionary<int, string> exe = new Dictionary<int, string>();
        IntPtr snap = CreateToolhelp32Snapshot(0x2, 0);
        if (snap != IntPtr.Zero && snap != new IntPtr(-1)) {
            PROCESSENTRY32 e = new PROCESSENTRY32();
            e.dwSize = (uint)Marshal.SizeOf(typeof(PROCESSENTRY32));
            if (Process32FirstW(snap, ref e)) {
                do {
                    string n = e.szExeFile == null ? "" : e.szExeFile.ToLower();
                    if (n.EndsWith(".exe")) { n = n.Substring(0, n.Length - 4); }
                    eltern[(int)e.th32ProcessID] = (int)e.th32ParentProcessID;
                    exe[(int)e.th32ProcessID] = n;
                } while (Process32NextW(snap, ref e));
            }
            CloseHandle(snap);
        }

        Dictionary<int, long> neu = new Dictionary<int, long>();
        Dictionary<string, double> cpu = new Dictionary<string, double>();
        Dictionary<string, double> ram = new Dictionary<string, double>();
        Dictionary<string, int> repr = new Dictionary<string, int>();
        foreach (Process p in Process.GetProcesses()) {
            try {
                int pid = p.Id;
                if (pid == 0) { continue; }
                // Wurzel des Programms suchen
                int wurzel = pid;
                for (int tiefe = 0; tiefe < 12; tiefe++) {
                    int el;
                    if (!eltern.TryGetValue(wurzel, out el) || el == 0 || !exe.ContainsKey(el) || el == wurzel) { break; }
                    if (In(Wurzelstopp, exe[el])) { break; }
                    wurzel = el;
                }
                string key = exe.ContainsKey(wurzel) ? exe[wurzel] : p.ProcessName.ToLower();
                if (In(Ausblenden, key)) { continue; }
                if (!repr.ContainsKey(key)) { repr[key] = wurzel; }

                // privater Arbeitssatz (wie die Spalte "Arbeitsspeicher" im Task-Manager); bei Fehler ersatzweise der normale Arbeitssatz
                double r = 0;
                IntPtr hp = OpenProcess(0x1000, false, pid);
                if (hp != IntPtr.Zero) {
                    PMC2 z = new PMC2();
                    z.cb = (uint)Marshal.SizeOf(typeof(PMC2));
                    if (GetProcessMemoryInfo(hp, ref z, z.cb)) { r = (double)(ulong)z.PrivateWorkingSetSize; }
                    CloseHandle(hp);
                }
                if (r <= 0) { try { r = (double)p.WorkingSet64; } catch { r = 0; } }
                double bisher;
                ram[key] = (ram.TryGetValue(key, out bisher) ? bisher : 0) + r;

                long ticks;
                try { ticks = p.TotalProcessorTime.Ticks; } catch { continue; }
                neu[pid] = ticks;
                double c = 0;
                long vorher;
                if (sek > 0.2 && alt.TryGetValue(pid, out vorher)) {
                    c = ((ticks - vorher) / 1e7) / (sek * Environment.ProcessorCount) * 100.0;
                    if (c < 0) { c = 0; }
                }
                double cb;
                cpu[key] = (cpu.TryGetValue(key, out cb) ? cb : 0) + c;
            } catch { }
            finally { p.Dispose(); }
        }
        alt = neu; altZeit = jetzt;
        TopErgebnis erg = new TopErgebnis();
        Top(cpu, repr, anzahl, out erg.CpuNamen, out erg.CpuWerte);
        Top(ram, repr, anzahl, out erg.RamNamen, out erg.RamWerte);
        Aktuell = erg;
    }
}
// Kleine Liste mit Kurzbezeichnung links ("CPU"/"RAM"), Programmnamen und rechtsbuendigen Werten
public class TopListe : Control {
    public string Kopf = "";
    public string[] Namen = new string[0];
    public string[] Werte = new string[0];
    public Color FarbeKopf = Color.Gray;
    public Color FarbeErste = Color.White;
    public Color FarbeRest = Color.Gray;
    public Color FarbeWert = Color.White;
    public Font FontText = null;
    public Font FontWert = null;
    public Font FontKopf = null;
    public int KopfBreite = 36;
    public int WertBreite = 62;
    public TopListe() {
        SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.UserPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw, true);
        SetStyle(ControlStyles.Selectable, false);
    }
    public int ZeilenHoehe { get { return FontText.Height + 1; } }
    protected override void OnPaint(PaintEventArgs e) {
        Graphics g = e.Graphics;
        g.Clear(BackColor);
        TextFormatFlags f = TextFormatFlags.NoPadding | TextFormatFlags.NoPrefix | TextFormatFlags.SingleLine | TextFormatFlags.EndEllipsis;
        int zh = ZeilenHoehe;
        int gesamt = zh * 3;
        TextRenderer.DrawText(g, Kopf, FontKopf, new Rectangle(0, 0, KopfBreite, Height), FarbeKopf, TextFormatFlags.NoPadding | TextFormatFlags.VerticalCenter | TextFormatFlags.Left);
        for (int i = 0; i < Namen.Length && i < 3; i++) {
            int y = i * zh;
            Color c = i == 0 ? FarbeErste : FarbeRest;
            int nb = Width - KopfBreite - WertBreite - 6;
            TextRenderer.DrawText(g, Namen[i], FontText, new Rectangle(KopfBreite, y, Math.Max(10, nb), zh), c, f);
            string w = i < Werte.Length ? Werte[i] : "";
            TextRenderer.DrawText(g, w, FontWert, new Rectangle(Width - WertBreite, y, WertBreite, zh), FarbeWert, TextFormatFlags.NoPadding | TextFormatFlags.NoPrefix | TextFormatFlags.SingleLine | TextFormatFlags.Right);
        }
    }
    protected override void WndProc(ref Message m) {
        if (m.Msg == 0x84) { m.Result = (IntPtr)(-1); return; }
        base.WndProc(ref m);
    }
}
// Ergebnis des Verlaufs-Lesens fuer eine Linie
public class KeyDaten {
    public List<double> X = new List<double>();
    public List<double> Y = new List<double>();
    public List<int> Luecken = new List<int>();   // Positionen der Luecken-Marken (leere Punkte)
    public double Max = double.MinValue;
    public double Min = double.MaxValue;
    public double LetzteX = double.NaN;
}

// Liest die Verlaufsdateien (letzte Stunden/Tage) schnell ein, duennt aeltere Daten aus und liefert fertige Punktlisten je Linie.
public static class VerlaufLeser {
    class Datei { public string Pfad; public DateTime Tag; public int N; }

    public static Dictionary<string, KeyDaten> Laden(string ordner, string[] keys, double maxMinuten, double lueckeSek, double abOA) {
        Dictionary<string, KeyDaten> erg = new Dictionary<string, KeyDaten>();
        Dictionary<string, bool> gesucht = new Dictionary<string, bool>();
        foreach (string k in keys) { gesucht[k] = true; }
        DateTime jetzt = DateTime.Now;
        DateTime grenze = jetzt.AddMinutes(-maxMinuten);
        if (abOA > 0) { DateTime ab = DateTime.FromOADate(abOA); if (ab > grenze) { grenze = ab; } }   // "Graphen neu beginnen": aelteres nicht laden
        DateTime grobAb = jetzt.AddHours(-2);
        DateTime mittelAb = jetzt.AddMinutes(-10);
        System.Globalization.CultureInfo inv = System.Globalization.CultureInfo.InvariantCulture;

        List<Datei> dateien = new List<Datei>();
        if (!System.IO.Directory.Exists(ordner)) { return erg; }
        foreach (string pfad in System.IO.Directory.GetFiles(ordner, "temperaturverlauf-*.csv")) {
            string name = System.IO.Path.GetFileNameWithoutExtension(pfad);
            if (name.Length < 28) { continue; }
            DateTime tag;
            if (!DateTime.TryParseExact(name.Substring(18, 10), "yyyy-MM-dd", inv, System.Globalization.DateTimeStyles.None, out tag)) { continue; }
            if (tag.AddDays(1) < grenze) { continue; }
            int n = 1;
            if (name.Length > 29 && name[28] == '_') { int.TryParse(name.Substring(29), out n); }
            Datei d = new Datei(); d.Pfad = pfad; d.Tag = tag; d.N = n;
            dateien.Add(d);
        }
        dateien.Sort(delegate(Datei a, Datei b) { int c = a.Tag.CompareTo(b.Tag); return c != 0 ? c : a.N.CompareTo(b.N); });

        foreach (Datei d in dateien) {
            string[] zeilen;
            try {
                using (System.IO.FileStream fs = new System.IO.FileStream(d.Pfad, System.IO.FileMode.Open, System.IO.FileAccess.Read, System.IO.FileShare.ReadWrite))
                using (System.IO.StreamReader sr = new System.IO.StreamReader(fs, System.Text.Encoding.UTF8)) {
                    List<string> l = new List<string>();
                    string z;
                    while ((z = sr.ReadLine()) != null) { l.Add(z); }
                    zeilen = l.ToArray();
                }
            } catch { continue; }
            if (zeilen.Length < 2) { continue; }
            string[] kopf = zeilen[0].Split(';');
            Dictionary<int, string> spalten = new Dictionary<int, string>();
            for (int c = 1; c < kopf.Length; c++) {
                string kn = kopf[c].Contains("|") ? kopf[c] : "Temperature|" + kopf[c];   // alte Dateien: nur Temperaturen ohne Typ-Praefix
                if (gesucht.ContainsKey(kn)) { spalten[c] = kn; }
            }
            if (spalten.Count == 0) { continue; }
            DateTime letzteZeile = DateTime.MinValue;
            for (int i = 1; i < zeilen.Length; i++) {
                string[] f = zeilen[i].Split(';');
                DateTime t;
                if (!DateTime.TryParseExact(f[0], "yyyy-MM-dd HH:mm:ss", inv, System.Globalization.DateTimeStyles.None, out t)) { continue; }
                if (t < grenze) { continue; }
                // aeltere Daten ausduennen (ab 2 h: 30 s, ab 10 min: 5 s Mindestabstand)
                int minAbstand = t < grobAb ? 30 : (t < mittelAb ? 5 : 0);
                if (minAbstand > 0 && (t - letzteZeile).TotalSeconds < minAbstand) { continue; }
                letzteZeile = t;
                double x = t.ToOADate();
                foreach (KeyValuePair<int, string> sp in spalten) {
                    if (sp.Key >= f.Length || f[sp.Key].Length == 0) { continue; }
                    double v;
                    if (!double.TryParse(f[sp.Key], System.Globalization.NumberStyles.Float, inv, out v)) { continue; }
                    if (double.IsNaN(v) || double.IsInfinity(v)) { continue; }
                    KeyDaten kd;
                    if (!erg.TryGetValue(sp.Value, out kd)) { kd = new KeyDaten(); erg[sp.Value] = kd; }
                    if (!double.IsNaN(kd.LetzteX) && (x - kd.LetzteX) > lueckeSek / 86400.0) {
                        kd.X.Add(kd.LetzteX + 1.0 / 86400.0); kd.Y.Add(0); kd.Luecken.Add(kd.X.Count - 1);
                    }
                    kd.X.Add(x); kd.Y.Add(v); kd.LetzteX = x;
                    if (v > kd.Max) { kd.Max = v; }
                    if (v < kd.Min) { kd.Min = v; }
                }
            }
        }
        return erg;
    }
}
public static class SerienHilfe {
    // Kleinster und groesster Wert einer Linie im Zeitfenster von..bis (Punkte sind nach Zeit sortiert; Luecken-Marken zaehlen nicht)
    public static double[] MinMax(System.Windows.Forms.DataVisualization.Charting.Series s, double von, double bis) {
        double mn = double.MaxValue;
        double mx = double.MinValue;
        System.Windows.Forms.DataVisualization.Charting.DataPointCollection pts = s.Points;
        for (int i = pts.Count - 1; i >= 0; i--) {
            System.Windows.Forms.DataVisualization.Charting.DataPoint p = pts[i];
            double x = p.XValue;
            if (x < von) { break; }
            if (x > bis || p.IsEmpty) { continue; }
            double y = p.YValues[0];
            if (y < mn) { mn = y; }
            if (y > mx) { mx = y; }
        }
        return new double[] { mn, mx };
    }

    // Bereich ohne Ausreisser: Werte aller angegebenen Linien im Zeitfenster, untere/obere Grenze als Anteil (z. B. 0.02 und 0.98)
    public static double[] BereichRobust(System.Windows.Forms.DataVisualization.Charting.Series[] reihen, double von, double bis, double pUnten, double pOben) {
        List<double> w = new List<double>();
        foreach (System.Windows.Forms.DataVisualization.Charting.Series s in reihen) {
            System.Windows.Forms.DataVisualization.Charting.DataPointCollection pts = s.Points;
            for (int i = pts.Count - 1; i >= 0; i--) {
                System.Windows.Forms.DataVisualization.Charting.DataPoint p = pts[i];
                double x = p.XValue;
                if (x < von) { break; }
                if (x > bis || p.IsEmpty) { continue; }
                w.Add(p.YValues[0]);
            }
        }
        if (w.Count == 0) { return new double[] { double.MaxValue, double.MinValue }; }
        w.Sort();
        int n = w.Count;
        int iu = (int)Math.Floor(pUnten * (n - 1));
        int io = (int)Math.Ceiling(pOben * (n - 1));
        return new double[] { w[iu], w[io] };
    }
}
'@

[Sys]::Scharf()

$inv = [System.Globalization.CultureInfo]::InvariantCulture
$logOrdner = Join-Path $ordner "verlauf"
$einstPfad = Join-Path $ordner "einstellungen.json"
[void](New-Item -ItemType Directory -Force $logOrdner)
$utf8 = New-Object System.Text.UTF8Encoding($false)

# ---------- Design ----------
$dunkel = $false
try {
    $v = Get-ItemPropertyValue "HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize" -Name AppsUseLightTheme -ErrorAction Stop
    if ($v -eq 0) { $dunkel = $true }
} catch {}
function Farbe($r, $g, $b) { [System.Drawing.Color]::FromArgb($r, $g, $b) }
if ($dunkel) {
    $cHinter = Farbe 28 28 30; $cKarte = Farbe 44 44 46; $cRand = Farbe 58 58 60
    $cText = Farbe 245 245 247; $cText2 = Farbe 152 152 157; $cGitter = Farbe 66 66 69
    $cSegment = Farbe 58 58 60; $cSegAktiv = Farbe 99 99 102
    $cGruen = Farbe 48 209 88; $cOrange = Farbe 255 159 10; $cRot = Farbe 255 69 58; $cBlau = Farbe 10 132 255
} else {
    $cHinter = Farbe 245 245 247; $cKarte = Farbe 255 255 255; $cRand = Farbe 229 229 234
    $cText = Farbe 29 29 31; $cText2 = Farbe 134 134 139; $cGitter = Farbe 233 233 238
    $cSegment = Farbe 229 229 234; $cSegAktiv = Farbe 255 255 255
    $cGruen = Farbe 52 199 89; $cOrange = Farbe 255 149 0; $cRot = Farbe 255 59 48; $cBlau = Farbe 0 122 255
}
$schrift = "Segoe UI"
try {
    $fam = (New-Object System.Drawing.Text.InstalledFontCollection).Families | ForEach-Object { $_.Name }
    if ($fam -contains "Segoe UI Variable Display") { $schrift = "Segoe UI Variable Display" }
} catch {}
$schriftDick = if ($schrift -eq "Segoe UI") { "Segoe UI Semibold" } else { $schrift }

$g0 = [System.Drawing.Graphics]::FromHwnd([IntPtr]::Zero)
$k = $g0.DpiX / 96.0
$g0.Dispose()
function S($n) { return [int][Math]::Round($n * $k) }
function Schrift($name, $pt, $stil) { return New-Object System.Drawing.Font($name, [single]$pt, $stil) }
$fReg = [System.Drawing.FontStyle]::Regular
$fBold = [System.Drawing.FontStyle]::Bold

$pc = New-Object LibreHardwareMonitor.Hardware.Computer
$pc.IsCpuEnabled = $true
try { $pc.Open() } catch {
    [System.Windows.Forms.MessageBox]::Show("Sensoren konnten nicht geoeffnet werden:`n$($_.Exception.Message)", "CPU-Anzeige") | Out-Null
    exit
}

# ---------- Katalog aller verfuegbaren Werte ----------
$typReihenfolge = @("Temperature", "Load", "Clock", "Power", "Voltage")
function GruppeName($typ) {
    switch ($typ) {
        "Temperature" { "Temperatur" } "Load" { "Auslastung" } "Clock" { "Takt" } "Power" { "Leistung" } "Voltage" { "Spannung" }
        default { $typ }
    }
}
function Freundlich($name) {
    if ($name -eq "CPU Package") { return "Gesamt (Package)" }
    if ($name -eq "Core Max" -or $name -eq "CPU Core Max") { return "Höchster Kern" }
    if ($name -eq "Core Average") { return "Durchschnitt" }
    if ($name -eq "CPU Total") { return "Gesamt" }
    if ($name -eq "CPU Cores") { return "Kerne" }
    if ($name -eq "CPU Memory") { return "Speicher" }
    if ($name -eq "CPU Platform") { return "Plattform" }
    if ($name -eq "Max") { return "Schnellster Kern" }
    if ($name -match '^CPU Core #(\d+) Distance to TjMax$') { return "Kern $($matches[1]) · Limitabstand" }
    if ($name -match '^CPU Core #(\d+) Thread #(\d+)$') { return "Kern $($matches[1]) · Thread $($matches[2])" }
    if ($name -match '^CPU Core #(\d+)$') { return "Kern $($matches[1])" }
    return $name
}
function KartenTitel($typ, $name) {
    if ($typ -eq "Temperature") { if ($name -eq "CPU Package") { return "Gesamt" } else { return (Freundlich $name) } }
    if ($typ -eq "Load" -and $name -eq "CPU Total") { return "Auslastung" }
    if ($typ -eq "Clock" -and $name -eq "Max") { return "Takt (schnellster Kern)" }
    if ($typ -eq "Power" -and $name -eq "CPU Package") { return "Leistung" }
    if ($typ -eq "Load") { return ("Last · " + (Freundlich $name)) }
    return ((GruppeName $typ) + " · " + (Freundlich $name))
}
function SensorRang($name) {
    if ($name -eq "CPU Package" -or $name -eq "CPU Total") { return 0 }
    if ($name -eq "Core Max" -or $name -eq "CPU Core Max" -or $name -eq "Max") { return 1 }
    if ($name -eq "Core Average") { return 2 }
    $r = 200
    if ($name -match '#(\d+)') { $r = 10 + 10 * [int]$matches[1]; if ($name -match 'Thread #(\d+)') { $r += [int]$matches[1] } }
    if ($name -match 'Distance') { $r += 100 }
    return $r
}

$katalog = New-Object System.Collections.ArrayList
$katIdx = @{}
$cpus0 = @($pc.Hardware | Where-Object { $_.HardwareType -eq [LibreHardwareMonitor.Hardware.HardwareType]::Cpu })
foreach ($cpu in $cpus0) {
    $cpu.Update()
    $hatTakt = $false
    foreach ($s in $cpu.Sensors) {
        $typ = $s.SensorType.ToString()
        $name = $s.Name
        if ($typ -eq "Clock" -and $name -match '^CPU Core #\d+$') { $hatTakt = $true }
        $key = "$typ|$name"
        if ($katIdx.ContainsKey($key)) { continue }
        $item = @{ Key = $key; Typ = $typ; Name = $name }
        $katIdx[$key] = $item; [void]$katalog.Add($item)
    }
    if ($hatTakt) {
        $item = @{ Key = "Clock|Max"; Typ = "Clock"; Name = "Max" }
        $katIdx["Clock|Max"] = $item; [void]$katalog.Add($item)
    }
}
foreach ($it in $katalog) {
    $ti = $typReihenfolge.IndexOf($it.Typ); if ($ti -lt 0) { $ti = 9 }
    $it.Rang = $ti * 1000 + (SensorRang $it.Name)
    $it.Titel = KartenTitel $it.Typ $it.Name
    $it.Anzeigename = Freundlich $it.Name
}
$katalog = @($katalog | Sort-Object { $_.Rang })

# ---------- Einstellungen (welche Werte als Kachel / im Graph) ----------
$kachelSet = @{}
$graphSet = @{}
function StandardSets {
    $kk = @{}; $gg = @{}
    foreach ($it in $katalog) {
        $key = $it.Key; $n = $it.Name
        if ($key -eq "Temperature|CPU Package" -or ($it.Typ -eq "Temperature" -and $n -match '^CPU Core #\d+$')) { $kk[$key] = $true; $gg[$key] = $true }
        if ($key -eq "Load|CPU Total" -or $key -eq "Clock|Max" -or $key -eq "Power|CPU Package") { $kk[$key] = $true }
    }
    return @{ K = $kk; G = $gg }
}
function EinstellungenSpeichern {
    try {
        $o = @{ kachel = @($kachelSet.Keys | Sort-Object); graph = @($graphSet.Keys | Sort-Object); ansicht = $script:ansicht; intervall = $script:intervall; top = $script:topAn; skala = $script:skala; ab = $(if ($script:ab) { $script:ab.ToString("o") } else { $null }) }
        [IO.File]::WriteAllText($einstPfad, ($o | ConvertTo-Json), $utf8)
    } catch {}
}
$script:ansicht = "A"
$script:intervall = 5
$script:topAn = $true
$script:ab = $null
# Skalierung je Wertegruppe: "fest" (feste Grenzen) oder "dynamisch" (eng um die Werte im sichtbaren Zeitfenster)
$script:skala = @{ Temperature = "fest"; Load = "fest"; Clock = "fest"; Power = "fest"; Voltage = "dynamisch" }
# Ansicht B: hoechstens zwei Zeilen Kacheln. Wie viele das sind, haengt von der Fensterbreite ab (bei 1920 Pixeln: 20).
function KachelGrenze {
    $breite = $form.ClientSize.Width - $form.Padding.Horizontal
    $proZeile = [Math]::Max(1, [int][Math]::Floor(($breite + (S 8)) / ((S 172) + (S 8))))
    return (2 * $proZeile)
}
$geladen = $false
if (Test-Path $einstPfad) {
    try {
        $j = [IO.File]::ReadAllText($einstPfad, $utf8) | ConvertFrom-Json
        foreach ($kx in @($j.kachel)) { if ($katIdx.ContainsKey([string]$kx)) { $kachelSet[[string]$kx] = $true } }
        foreach ($kx in @($j.graph)) { if ($katIdx.ContainsKey([string]$kx)) { $graphSet[[string]$kx] = $true } }
        if ([string]$j.ansicht -eq "B") { $script:ansicht = "B" }
        if (@(1, 5, 10, 30, 60) -contains [int]$j.intervall) { $script:intervall = [int]$j.intervall }
        if ($null -ne $j.top) { $script:topAn = [bool]$j.top }
        if ($j.skala) {
            foreach ($pr in $j.skala.PSObject.Properties) {
                if ($pr.Value -eq "fest" -or $pr.Value -eq "dynamisch" -or $pr.Value -eq "robust") { $script:skala[[string]$pr.Name] = [string]$pr.Value }
            }
        }
        if ($j.ab) {
            if ($j.ab -is [datetime]) { $script:ab = $j.ab }
            else { $script:ab = [DateTime]::Parse([string]$j.ab, [System.Globalization.CultureInfo]::InvariantCulture, [System.Globalization.DateTimeStyles]::RoundtripKind) }
        }
        $geladen = $true

    } catch {}
}
if (-not $geladen) {
    $d = StandardSets
    foreach ($kx in $d.K.Keys) { $kachelSet[$kx] = $true }
    foreach ($kx in $d.G.Keys) { $graphSet[$kx] = $true }
}

# ---------- Fenster ----------
$form = New-Object System.Windows.Forms.Form
$form.Text = "CPU-Anzeige"
try {
    if ($meinPfad -and $meinPfad.EndsWith(".exe")) { $form.Icon = [System.Drawing.Icon]::ExtractAssociatedIcon($meinPfad) }
    else { $icoPfad = Join-Path $ordner "build\CPU-Anzeige.ico"; if (Test-Path $icoPfad) { $form.Icon = New-Object System.Drawing.Icon($icoPfad) } }
} catch {}
$form.AutoScaleMode = "None"
$arbeit = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
$form.ClientSize = New-Object System.Drawing.Size(([Math]::Min((S 1140), $arbeit.Width - (S 20))), ([Math]::Min((S 900), $arbeit.Height - (S 70))))
$form.MinimumSize = New-Object System.Drawing.Size((S 760), (S 560))
$form.StartPosition = "CenterScreen"
$form.BackColor = $cHinter
$form.ForeColor = $cText
$form.Font = Schrift $schrift 10 $fReg
$form.Padding = New-Object System.Windows.Forms.Padding((S 24), (S 12), (S 24), (S 16))

# Reihenfolge beim Hinzufuegen: zuerst Fuellflaeche (Graph), dann die oberen Bereiche
$kartenGraph = New-Object KartePanel
$kartenGraph.Dock = "Fill"
$kartenGraph.Fuell = $cKarte; $kartenGraph.Rand = $cRand; $kartenGraph.Hintergrund = $cHinter; $kartenGraph.Radius = (S 16)
$kartenGraph.Padding = New-Object System.Windows.Forms.Padding((S 14), (S 4), (S 14), (S 6))

# Ansicht A: ein Diagramm mit Umschalter fuer die Wertegruppe
$auswahlFarbe = [System.Drawing.Color]::FromArgb(50, $cBlau.R, $cBlau.G, $cBlau.B)
$chart = New-Object System.Windows.Forms.DataVisualization.Charting.Chart
$chart.Dock = "Fill"
$chart.BackColor = $cKarte
$chart.AntiAliasing = [System.Windows.Forms.DataVisualization.Charting.AntiAliasingStyles]::All
$chart.TextAntiAliasingQuality = [System.Windows.Forms.DataVisualization.Charting.TextAntiAliasingQuality]::High
$flaeche = New-Object System.Windows.Forms.DataVisualization.Charting.ChartArea "Haupt"
$flaeche.BackColor = $cKarte
$flaeche.BorderWidth = 0
$flaeche.AxisX.LabelStyle.Format = "HH:mm"
$flaeche.AxisX.LabelStyle.ForeColor = $cText2
$flaeche.AxisX.LabelStyle.Font = Schrift $schrift 9 $fReg
$flaeche.AxisX.LineColor = $cGitter
$flaeche.AxisX.MajorGrid.Enabled = $false
$flaeche.AxisX.MajorTickMark.Enabled = $false
$flaeche.AxisX.IntervalAutoMode = "VariableCount"
$flaeche.AxisY.LabelStyle.Format = "0°"
$flaeche.AxisY.LabelStyle.ForeColor = $cText2
$flaeche.AxisY.LabelStyle.Font = Schrift $schrift 9 $fReg
$flaeche.AxisY.LabelStyle.Angle = 0
$flaeche.AxisY.IsLabelAutoFit = $false
$flaeche.AxisY.LineColor = [System.Drawing.Color]::Transparent
$flaeche.AxisY.MajorGrid.LineColor = $cGitter
$flaeche.AxisY.MajorTickMark.Enabled = $false
$flaeche.AxisY.IntervalAutoMode = "VariableCount"
$flaeche.AxisY.Minimum = 20
$flaeche.AxisY.Maximum = 100
foreach ($c in @($flaeche.CursorX, $flaeche.CursorY)) {
    $c.IsUserEnabled = $true
    $c.IsUserSelectionEnabled = $true
    $c.SelectionColor = $auswahlFarbe
}
$flaeche.AxisX.ScaleView.Zoomable = $true
$flaeche.AxisY.ScaleView.Zoomable = $true
[void]$chart.ChartAreas.Add($flaeche)
$legende = New-Object System.Windows.Forms.DataVisualization.Charting.Legend "Legende"
$legende.Docking = "Top"
$legende.Alignment = "Near"
$legende.BackColor = $cKarte
$legende.ForeColor = $cText
$legende.Font = Schrift $schrift 9.5 $fReg
[void]$chart.Legends.Add($legende)
$kartenGraph.Controls.Add($chart)

# Ansicht B: Graphen stehen untereinander, je Wertegruppe ein eigenes Diagramm in dieser Spalte
$stapel = New-Object System.Windows.Forms.TableLayoutPanel
$stapel.Dock = "Fill"
$stapel.BackColor = $cKarte
$stapel.ColumnCount = 1
$stapel.Padding = New-Object System.Windows.Forms.Padding(0)
[void]$stapel.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Percent, 100)))
$auswahlFarbe = [System.Drawing.Color]::FromArgb(50, $cBlau.R, $cBlau.G, $cBlau.B)
$stapel.Visible = $false
$kartenGraph.Controls.Add($stapel)

# Leiste ueber dem Graph: Umschalter fuer die Werte-Gruppe (Temperatur / Auslastung / ...)
$grLeiste = New-Object System.Windows.Forms.Panel
$grLeiste.Dock = "Top"
$grLeiste.Height = (S 42)
$grLeiste.BackColor = $cKarte
$grSeg = New-Object KartePanel
$grSeg.Fuell = $cSegment; $grSeg.Rand = $cSegment; $grSeg.Hintergrund = $cKarte; $grSeg.Radius = (S 10)
$grSeg.Location = New-Object System.Drawing.Point(0, (S 4))
$grSeg.Size = New-Object System.Drawing.Size((S 200), (S 34))
$grHinweis = New-Object System.Windows.Forms.Label
$grHinweis.Text = "Kein Wert für den Graph ausgewählt. Über den Knopf Auswahl oben kannst du Werte hinzufügen."
$grHinweis.ForeColor = $cText2; $grHinweis.BackColor = $cKarte; $grHinweis.Font = Schrift $schrift 10 $fReg
$grHinweis.AutoSize = $true
$grHinweis.Location = New-Object System.Drawing.Point((S 2), (S 10))
$grHinweis.Visible = $false
$grLeiste.Controls.Add($grSeg)
$grLeiste.Controls.Add($grHinweis)
$kartenGraph.Controls.Add($grLeiste)
$form.Controls.Add($kartenGraph)

# Kacheln mit den Messwerten
$fluss = New-Object System.Windows.Forms.Panel
$fluss.Dock = "Top"
$fluss.Height = 0
$fluss.BackColor = $cHinter
$form.Controls.Add($fluss)

# Kopfzeile
$kopfPanel = New-Object System.Windows.Forms.Panel
$kopfPanel.Dock = "Top"
$kopfPanel.Height = (S 56)
$kopfPanel.BackColor = $cHinter
$titel = New-Object System.Windows.Forms.Label
$titel.Text = "CPU-Anzeige"
$titel.Font = Schrift $schriftDick 20 $fReg
$titel.ForeColor = $cText
$titel.BackColor = $cHinter
$titel.AutoSize = $true
$titel.Location = New-Object System.Drawing.Point(0, 0)
$kopf = New-Object System.Windows.Forms.Label
$kopf.Font = Schrift $schrift 10 $fReg
$kopf.ForeColor = $cText2
$kopf.BackColor = $cHinter
$kopf.AutoSize = $true
$kopf.Location = New-Object System.Drawing.Point((S 2), (S 38))
$kopfPanel.Controls.Add($titel)
$kopfPanel.Controls.Add($kopf)

$bereiche = @(@("5 Min", 5), @("15 Min", 15), @("1 Std", 60), @("6 Std", 360), @("24 Std", 1440))
$script:bereichIdx = 1
$segBreite = (S (4 + 66 * $bereiche.Count + 4))
$segment = New-Object KartePanel
$segment.Fuell = $cSegment; $segment.Rand = $cSegment; $segment.Hintergrund = $cHinter; $segment.Radius = (S 10)
$segment.Size = New-Object System.Drawing.Size($segBreite, (S 34))
$segment.Location = New-Object System.Drawing.Point(0, (S 6))
$pillen = @()
for ($i = 0; $i -lt $bereiche.Count; $i++) {
    $pb = New-Object PillButton
    $pb.Text = $bereiche[$i][0]
    $pb.Tag = $i
    $pb.Size = New-Object System.Drawing.Size((S 66), (S 26))
    $pb.Location = New-Object System.Drawing.Point((S (4 + 66 * $i)), (S 4))
    $pb.Font = Schrift $schrift 9.5 $fReg
    $pb.Hintergrund = $cSegment; $pb.FarbeAktiv = $cSegAktiv; $pb.FarbeHover = $cSegment
    $pb.FarbeText = $cText2; $pb.FarbeTextAktiv = $cText; $pb.Radius = (S 8)
    $pb.Aktiv = ($i -eq $script:bereichIdx)
    $segment.Controls.Add($pb)
    $pillen += $pb
}
$kopfPanel.Controls.Add($segment)

$abBreite = (S (4 + 100 * 2 + 4))
$abSeg = New-Object KartePanel
$abSeg.Fuell = $cSegment; $abSeg.Rand = $cSegment; $abSeg.Hintergrund = $cHinter; $abSeg.Radius = (S 10)
$abSeg.Size = New-Object System.Drawing.Size($abBreite, (S 34))
$abSeg.Location = New-Object System.Drawing.Point(0, (S 6))
$abPillen = @()
$abDef = @(@("A", "A · Einzeln"), @("B", "B · Gestapelt"))
for ($i = 0; $i -lt 2; $i++) {
    $pb = New-Object PillButton
    $pb.Text = $abDef[$i][1]
    $pb.Tag = $abDef[$i][0]
    $pb.Size = New-Object System.Drawing.Size((S 100), (S 26))
    $pb.Location = New-Object System.Drawing.Point((S (4 + 100 * $i)), (S 4))
    $pb.Font = Schrift $schrift 9.5 $fReg
    $pb.Hintergrund = $cSegment; $pb.FarbeAktiv = $cSegAktiv; $pb.FarbeHover = $cSegment
    $pb.FarbeText = $cText2; $pb.FarbeTextAktiv = $cText; $pb.Radius = (S 8)
    $pb.Aktiv = ($abDef[$i][0] -eq $script:ansicht)
    $pb.Add_Click({ param($sender, $e) AnsichtSetzen ([string]$sender.Tag) })
    $abSeg.Controls.Add($pb)
    $abPillen += $pb
}
$kopfPanel.Controls.Add($abSeg)

$knopfAuswahl = New-Object PillButton
$knopfAuswahl.Text = "Auswahl"
$knopfAuswahl.Size = New-Object System.Drawing.Size((S 100), (S 34))
$knopfAuswahl.Location = New-Object System.Drawing.Point(0, (S 6))
$knopfAuswahl.Font = Schrift $schrift 9.5 $fReg
$knopfAuswahl.Hintergrund = $cHinter; $knopfAuswahl.Aktiv = $true; $knopfAuswahl.FarbeAktiv = $cSegment
$knopfAuswahl.FarbeTextAktiv = $cText; $knopfAuswahl.Radius = (S 10)
$kopfPanel.Controls.Add($knopfAuswahl)

$knopf = New-Object PillButton
$knopf.Text = "Zoom zurücksetzen"
$knopf.Size = New-Object System.Drawing.Size((S 150), (S 34))
$knopf.Location = New-Object System.Drawing.Point(0, (S 6))
$knopf.Font = Schrift $schrift 9.5 $fReg
$knopf.Hintergrund = $cHinter; $knopf.Aktiv = $true; $knopf.FarbeAktiv = $cBlau
$knopf.FarbeTextAktiv = [System.Drawing.Color]::White; $knopf.Radius = (S 10)
$knopf.Visible = $false
$kopfPanel.Controls.Add($knopf)

# Top 3 Programme nach CPU-Last und nach Arbeitsspeicher (Kopfzeile, zwischen Titel und Schaltern)
function NeueTopListe($kopfText) {
    $tl = New-Object TopListe
    $tl.Kopf = $kopfText
    $tl.BackColor = $cHinter
    $tl.FarbeKopf = $cText2; $tl.FarbeErste = $cText; $tl.FarbeRest = $cText2; $tl.FarbeWert = $cText
    $tl.FontText = Schrift $schrift 9 $fReg; $tl.FontWert = Schrift $schrift 9 $fBold; $tl.FontKopf = Schrift $schrift 8.5 $fBold
    $tl.KopfBreite = (S 36); $tl.WertBreite = (S 62)
    $tl.Size = New-Object System.Drawing.Size((S 210), (3 * $tl.ZeilenHoehe))
    $tl.Location = New-Object System.Drawing.Point(0, (S 5))
    $tl.Visible = $false
    $kopfPanel.Controls.Add($tl)
    return $tl
}
$topCpu = NeueTopListe "CPU"
$topRam = NeueTopListe "RAM"
$script:topZaehler = 0

function RamText([double]$bytes) {
    if ($bytes -ge 1GB) { return [string]::Format("{0:0.0} GB", $bytes / 1GB) }
    return [string]::Format("{0:0} MB", $bytes / 1MB)
}

function TopAktualisieren {
    $erg = [ProzessMessung]::Aktuell
    if ($null -eq $erg -or [object]::ReferenceEquals($erg, $script:letztesTop)) { return }
    $script:letztesTop = $erg
    $cn = $erg.CpuNamen; $cw = $erg.CpuWerte
    $rn = $erg.RamNamen; $rw = $erg.RamWerte
    $topCpu.Namen = [string[]]$cn
    $topCpu.Werte = [string[]]@(for ($i = 0; $i -lt $cw.Count; $i++) { [string]::Format("{0:0.0} %", $cw[$i]) })
    $topRam.Namen = [string[]]$rn
    $topRam.Werte = [string[]]@(for ($i = 0; $i -lt $rw.Count; $i++) { RamText $rw[$i] })
    $topCpu.Invalidate(); $topRam.Invalidate()
}

function KopfPositionieren {
    $segment.Left = $kopfPanel.ClientSize.Width - $segment.Width
    $knopfAuswahl.Left = $segment.Left - (S 12) - $knopfAuswahl.Width
    $abSeg.Left = $knopfAuswahl.Left - (S 12) - $abSeg.Width
    $knopf.Left = $abSeg.Left - (S 12) - $knopf.Width
    # Top-Listen in den freien Platz zwischen Titel und Schaltern (die Stelle des Zoom-Knopfes bleibt frei)
    $links = [Math]::Max($titel.Right, $kopf.Right) + (S 28)
    $rechtsKante = $knopf.Left - (S 16)
    $frei = $rechtsKante - $links
    $breite = [Math]::Min((S 280), [int](($frei - (S 12)) / 2))
    $zeigen = ($script:topAn -and $breite -ge (S 170))
    $topCpu.Visible = $zeigen; $topRam.Visible = $zeigen
    # Messung im Hintergrund nur laufen lassen, wenn die Listen auch zu sehen sind
    if ($zeigen) { [ProzessMessung]::Starten() } else { [ProzessMessung]::Stoppen() }
    if ($zeigen) {
        foreach ($tl in @($topCpu, $topRam)) { $tl.Width = $breite }
        $topRam.Left = $rechtsKante - $breite
        $topCpu.Left = $topRam.Left - (S 12) - $breite
    }
}
$kopfPanel.Add_Resize({ KopfPositionieren })
$form.Controls.Add($kopfPanel)

# ---------- Kacheln ----------
$karten = @{}
$minmax = @{}

function Einheit($typ) {
    switch ($typ) { "Temperature" { "°C" } "Load" { "%" } "Clock" { "MHz" } "Power" { "W" } "Voltage" { "V" } default { "" } }
}
function WertText($typ, [double]$w) {
    switch ($typ) {
        "Temperature" { return [string]::Format("{0:0} °C", $w) }
        "Load" { return [string]::Format("{0:0} %", $w) }
        "Clock" { return [string]::Format("{0:0.00} GHz", $w / 1000.0) }
        "Power" { return [string]::Format("{0:0.0} W", $w) }
        "Voltage" { return [string]::Format("{0:0.000} V", $w) }
        default { return [string]::Format("{0:0.##}", $w) }
    }
}
function SubFormat($typ) {
    switch ($typ) {
        "Temperature" { "Min {0:0}° · Max {1:0}°" } "Load" { "Min {0:0} % · Max {1:0} %" } "Clock" { "Min {0:0} · Max {1:0} MHz" }
        "Power" { "Min {0:0.0} · Max {1:0.0} W" } "Voltage" { "Min {0:0.000} · Max {1:0.000} V" } default { "Min {0:0.##} · Max {1:0.##}" }
    }
}

function KachelnLayout {
    $brt = $fluss.ClientSize.Width
    if ($brt -lt (S 100)) { return }
    $gap = S 8; $minW = S 172; $hoehe = S 72; $zeilenAbstand = S 6
    $pro = [Math]::Max(1, [int][Math]::Floor(($brt + $gap) / ($minW + $gap)))
    $sortiert = @($fluss.Controls | Sort-Object { [int]$_.Tag })
    for ($i = 0; $i -lt $sortiert.Count; $i++) {
        $zeile = [int][Math]::Floor($i / $pro); $spalte = $i % $pro
        # Spalten gleichmaessig auf die volle Breite verteilen (Rundungsreste gehen nicht verloren)
        $links = [int][Math]::Floor($spalte * ($brt + $gap) / $pro)
        $rechts = [int][Math]::Floor(($spalte + 1) * ($brt + $gap) / $pro) - $gap
        $w = $rechts - $links
        $pn = $sortiert[$i]
        $pn.SetBounds($links, $zeile * ($hoehe + $zeilenAbstand), $w, $hoehe)
        $pn.Controls[0].Width = $w - (S 28)
        $pn.Controls[1].Width = $w - (S 28)
        $pn.Controls[2].Width = $w - (S 20)
    }
    $zeilen = [int][Math]::Ceiling($sortiert.Count / $pro)
    $fluss.Height = [Math]::Max(0, $zeilen * ($hoehe + $zeilenAbstand))
}

function KarteErzeugen($it) {
    $gross = $false
    $breite = if ($gross) { S 250 } else { S 172 }
    $p = New-Object KartePanel
    $p.Size = New-Object System.Drawing.Size($breite, (S 72))
    $p.Fuell = $cKarte; $p.Rand = $cRand; $p.Hintergrund = $cHinter; $p.Radius = (S 14)
    $p.Tag = $it.Rang
    $l1 = New-Object System.Windows.Forms.Label
    $l1.Text = $it.Titel; $l1.Font = Schrift $schrift 9 $fReg; $l1.ForeColor = $cText2; $l1.BackColor = $cKarte
    $l1.Location = New-Object System.Drawing.Point((S 16), (S 5)); $l1.Size = New-Object System.Drawing.Size(($breite - (S 28)), (S 16))
    $l2 = New-Object System.Windows.Forms.Label
    $l2.Font = Schrift $schriftDick $(if ($gross) { 28 } else { 20 }) $fReg
    $l2.ForeColor = $cText; $l2.BackColor = $cKarte; $l2.Text = "-"
    $l2.Location = New-Object System.Drawing.Point((S 14), (S 19)); $l2.Size = New-Object System.Drawing.Size(($breite - (S 28)), (S 33))
    $l3 = New-Object System.Windows.Forms.Label
    $l3.Font = Schrift $schrift 9 $fReg; $l3.ForeColor = $cText2; $l3.BackColor = $cKarte
    $l3.Location = New-Object System.Drawing.Point((S 16), (S 52)); $l3.Size = New-Object System.Drawing.Size(($breite - (S 20)), (S 17))
    $p.Controls.Add($l1); $p.Controls.Add($l2); $p.Controls.Add($l3)
    $fluss.Controls.Add($p)
    $karten[$it.Key] = @{ Panel = $p; Wert = $l2; Sub = $l3 }
    KachelnLayout
}

function KarteAktualisieren($key, [double]$wert) {
    $it = $katIdx[$key]
    if (-not $karten.ContainsKey($key)) { KarteErzeugen $it }
    if (-not $minmax.ContainsKey($key)) { $minmax[$key] = @($wert, $wert) }
    $mm = $minmax[$key]
    if ($wert -lt $mm[0]) { $mm[0] = $wert }
    if ($wert -gt $mm[1]) { $mm[1] = $wert }
    $kt = $karten[$key]
    $kt.Wert.Text = WertText $it.Typ $wert
    $kt.Sub.Text = [string]::Format((SubFormat $it.Typ), $mm[0], $mm[1])
    if ($it.Typ -eq "Temperature" -and $it.Name -notmatch "Distance") {
        if ($wert -ge 85) { $kt.Wert.ForeColor = $cRot } elseif ($wert -ge 70) { $kt.Wert.ForeColor = $cOrange } else { $kt.Wert.ForeColor = $cGruen }
    }
}

# Liefert $false, wenn die Obergrenze erreicht ist und die Kachel deshalb nicht hinzukommt
# Welche Kacheln werden gerade gezeigt? Ansicht A: alle gewaehlten. Ansicht B: hoechstens zwei Zeilen (die ersten nach Reihenfolge der Liste).
function KachelAnzeige {
    $alle = @($katalog | Where-Object { $kachelSet.ContainsKey($_.Key) } | ForEach-Object { $_.Key })
    $g = KachelGrenze
    if ($script:ansicht -eq "B" -and $alle.Count -gt $g) { return @($alle | Select-Object -First $g) }
    return $alle
}

# Kacheln entfernen, die in der aktuellen Ansicht nicht (mehr) gezeigt werden sollen
function KachelnAbgleichen {
    $soll = @{}
    foreach ($kx in @(KachelAnzeige)) { $soll[$kx] = $true }
    foreach ($key in @($karten.Keys)) {
        if (-not $soll.ContainsKey($key)) {
            $fluss.Controls.Remove($karten[$key].Panel)
            $karten[$key].Panel.Dispose()
            $karten.Remove($key); $minmax.Remove($key)
        }
    }
    KachelnLayout
}

function IntervallText {
    switch ($script:intervall) {
        1 { return "1 Sekunde: sehr genau, aber ca. 11 MB Verlauf pro Tag und mehr Rechenaufwand. Im Graph sind dann etwa 5,5 Stunden sichtbar." }
        5 { return "5 Sekunden (Standard): ausgewogen, ca. 2 MB Verlauf pro Tag." }
        10 { return "10 Sekunden: ca. 1 MB Verlauf pro Tag." }
        30 { return "30 Sekunden: grob, ca. 0,4 MB Verlauf pro Tag." }
        60 { return "60 Sekunden: sehr grob, ca. 0,2 MB Verlauf pro Tag." }
    }
    return ""
}

function KachelZaehlerText {
    $g = KachelGrenze
    if ($script:ansicht -eq "B") {
        if ($kachelSet.Count -gt $g) { return "$($kachelSet.Count) gewählt, Ansicht B zeigt nur $g" }
        return "Kacheln: $($kachelSet.Count) von $g (Ansicht B)"
    }
    return "Kacheln: $($kachelSet.Count)  (Ansicht B zeigt max. $g)"
}

# Liefert $false, wenn in Ansicht B die Obergrenze erreicht ist und die Kachel deshalb nicht hinzukommt
function KachelSetzen($key, $an) {
    if ($an) {
        if ($script:ansicht -eq "B" -and -not $kachelSet.ContainsKey($key) -and $kachelSet.Count -ge (KachelGrenze)) { return $false }
        $kachelSet[$key] = $true
    } else {
        $kachelSet.Remove($key)
        if ($karten.ContainsKey($key)) {
            $fluss.Controls.Remove($karten[$key].Panel)
            $karten[$key].Panel.Dispose()
            $karten.Remove($key); $minmax.Remove($key)
        }
        KachelnLayout
    }
    EinstellungenSpeichern
    return $true
}

# ---------- Graph und Verlauf ----------
$serien = @{}
$letzteX = @{}
$maxKey = @{}
$minKey = @{}
$maxMinuten = 1440
# So viele Punkte pro Linie bleiben hoechstens im Speicher (bei 1 s Intervall entspricht das ca. 5,5 Stunden)
function RetentionSetzen { $script:maxMinuten = [Math]::Min(1440, [int][Math]::Floor(20000.0 * $script:intervall / 60.0)) }
RetentionSetzen
$script:takt = 0
$script:cpuName = ""
$script:achsenErzwingen = $true
$script:achsenCache = @{}
$script:achsenTakt = 0
$script:letztesTop = $null
$areaListe = @(); $areaTyp = @{}; $charts = @{}; $serienB = @{}
$script:gen = 0
$script:sync = $false
$kernFarben = @{ 1 = (Farbe 255 149 0); 2 = (Farbe 52 199 89); 3 = (Farbe 175 82 222); 4 = (Farbe 255 45 85); 5 = (Farbe 90 200 250); 6 = (Farbe 255 204 0); 7 = (Farbe 88 86 214); 8 = (Farbe 162 132 94) }
$palette = @($cBlau, (Farbe 255 149 0), (Farbe 52 199 89), (Farbe 175 82 222), (Farbe 255 45 85), (Farbe 90 200 250), (Farbe 255 204 0), (Farbe 88 86 214), (Farbe 162 132 94))

function TypVon($key) { return $key.Substring(0, $key.IndexOf('|')) }

# Neue Linie an der Stelle einsetzen, die der Reihenfolge in der Auswahlliste entspricht (Gesamt, Hoechster Kern, Durchschnitt, Kern 1, Kern 2 ...),
# damit Legende und Hover-Tafel immer in derselben Reihenfolge stehen, egal in welcher Reihenfolge angehakt wurde
function SerieEinfuegen($sammlung, $serie, $key) {
    $rang = if ($katIdx.ContainsKey($key)) { $katIdx[$key].Rang } else { 99999 }
    $idx = 0
    foreach ($s in $sammlung) {
        $r2 = if ($katIdx.ContainsKey($s.Name)) { $katIdx[$s.Name].Rang } else { 99999 }
        if ($r2 -le $rang) { $idx++ } else { break }
    }
    $sammlung.Insert($idx, $serie)
}

# Jede Linie gibt es zweimal: einmal fuer Ansicht A (ein Diagramm), einmal fuer Ansicht B (gestapelt)
function NeueSerie($key) {
    $it = $katIdx[$key]
    $typ = TypVon $key
    $r = New-Object System.Windows.Forms.DataVisualization.Charting.Series $key
    $r.ChartType = "Line"
    $r.XValueType = "DateTime"
    $r.BorderWidth = 2
    $r.LegendText = if ($it) { if ($it.Key -eq "Temperature|CPU Package") { "Gesamt" } else { $it.Anzeigename } } else { $key }
    if ($key -eq "Temperature|CPU Package") { $r.Color = $cBlau; $r.BorderWidth = 3 }
    elseif ($typ -eq "Temperature" -and $key -match '\|CPU Core #(\d+)$' -and $kernFarben.ContainsKey([int]$matches[1])) { $r.Color = $kernFarben[[int]$matches[1]] }
    else {
        $anzahl = @($serien.Keys | Where-Object { $_.StartsWith("$typ|") }).Count
        $r.Color = $palette[$anzahl % $palette.Count]
    }
    $r.BorderDashStyle = "Solid"
    # Luecken (Programm war zu): Linie unterbrechen statt verbinden
    $r["EmptyPointValue"] = "Zero"
    $r.EmptyPointStyle.Color = [System.Drawing.Color]::Transparent
    $r.EmptyPointStyle.BorderWidth = 0
    return $r
}

function Reihe($key) {
    if (-not $serien.ContainsKey($key)) {
        $typ = TypVon $key
        $a = NeueSerie $key
        $b = NeueSerie $key
        $serien[$key] = $a
        $serienB[$key] = $b
        SerieEinfuegen $chart.Series $a $key
        $a.ChartArea = "Haupt"; $a.Legend = "Legende"
        $a.Enabled = ($typ -eq $script:graphGruppe)
        $cb = ChartFuer $typ
        SerieEinfuegen $cb.Series $b $key
        $b.ChartArea = "A_$typ"; $b.Legend = "L"
    }
    return $serien[$key]
}

function PunktHinzu($key, [double]$zeitOA, [double]$wert) {
    [void](Reihe $key)
    foreach ($r in @($serien[$key], $serienB[$key])) {
        if ($letzteX.ContainsKey($key) -and ($zeitOA - $letzteX[$key]) -gt ([Math]::Max(120.0, 3.0 * $script:intervall) / 86400.0)) {
            [void]$r.Points.AddXY($letzteX[$key] + (1.0 / 86400.0), 0)
            $r.Points[$r.Points.Count - 1].IsEmpty = $true
        }
        [void]$r.Points.AddXY($zeitOA, $wert)
    }
    $letzteX[$key] = $zeitOA
    if (-not $maxKey.ContainsKey($key) -or $wert -gt $maxKey[$key]) { $maxKey[$key] = $wert }
    if (-not $minKey.ContainsKey($key) -or $wert -lt $minKey[$key]) { $minKey[$key] = $wert }
}

# Verlauf aus den gespeicherten Dateien laden (nur fuer die angegebenen Werte)
function VerlaufLaden($keys) {
    if ($keys.Count -eq 0) { return }
    $schluessel = [string[]]@($keys.Keys)
    $luecke = [Math]::Max(120.0, 3.0 * $script:intervall)
    $abOA = if ($script:ab) { $script:ab.ToOADate() } else { 0.0 }
    $daten = [VerlaufLeser]::Laden($logOrdner, $schluessel, [double]$maxMinuten, [double]$luecke, [double]$abOA)
    foreach ($key in @($daten.Keys)) {
        $d = $daten[$key]
        [void](Reihe $key)
        foreach ($r in @($serien[$key], $serienB[$key])) {
            $r.Points.DataBindXY($d.X, $d.Y)
            foreach ($i in $d.Luecken) { $r.Points[$i].IsEmpty = $true }
        }
        $letzteX[$key] = $d.LetzteX
        $maxKey[$key] = $d.Max
        $minKey[$key] = $d.Min
    }
}

# Speichern: alle Werte in eine Tabelle; bei geaendertem Wertesatz wird eine neue Datei (_2, _3 ...) begonnen
$script:logTag = ""
$script:logKopfText = ""
$script:logPfad = ""
$script:logKeys = @()
# Wie genau wird ein Wert in der Verlaufsdatei gespeichert? Spannung schwankt nur um Millivolt und braucht mehr Stellen als Temperatur oder Last.
function LogFormat($key) {
    if ($key.StartsWith("Voltage|")) { return "0.####" }
    if ($key.StartsWith("Power|")) { return "0.##" }
    return "0.0"
}

function Speichern($zeit, $werte) {
    if ($werte.Count -eq 0) { return }
    $tag = $zeit.ToString("yyyy-MM-dd", $inv)
    $keys = @($werte.Keys | Sort-Object)
    $kopfText = "Zeit;" + ($keys -join ';')
    if ($script:logTag -ne $tag -or $script:logKopfText -ne $kopfText) {
        $n = 1
        while ($true) {
            $suffix = if ($n -gt 1) { "_$n" } else { "" }
            $pfad = Join-Path $logOrdner ("temperaturverlauf-" + $tag + $suffix + ".csv")
            if (-not (Test-Path $pfad)) { [IO.File]::WriteAllText($pfad, ($kopfText + "`r`n"), $utf8); break }
            $erste = [IO.File]::ReadAllLines($pfad) | Select-Object -First 1
            if ($erste -eq $kopfText) { break }
            $n++
        }
        $script:logTag = $tag; $script:logKopfText = $kopfText; $script:logPfad = $pfad; $script:logKeys = $keys
        $script:logFormate = @($keys | ForEach-Object { LogFormat $_ })
    }
    $teile = @()
    for ($i = 0; $i -lt $script:logKeys.Count; $i++) {
        $kk = $script:logKeys[$i]
        if ($werte.ContainsKey($kk)) { $teile += ([double]$werte[$kk]).ToString($script:logFormate[$i], $inv) } else { $teile += "" }
    }
    [IO.File]::AppendAllText($script:logPfad, ($zeit.ToString("yyyy-MM-dd HH:mm:ss", $inv) + ";" + ($teile -join ';') + "`r`n"), $utf8)
}

function ZoomZuruecksetzen {
    $script:achsenErzwingen = $true
    $script:achsenCache = @{}
    $script:sync = $true
    try { foreach ($a in $areaListe) { $a.AxisX.ScaleView.ZoomReset(0); $a.AxisY.ScaleView.ZoomReset(0) } } finally { $script:sync = $false }
}

# Welche Wertegruppen haben mindestens einen Wert im Graph?
function AktiveGruppen {
    $res = @()
    foreach ($typ in $typReihenfolge) { if (@($graphSet.Keys | Where-Object { $_.StartsWith("$typ|") }).Count -gt 0) { $res += $typ } }
    foreach ($kk in $graphSet.Keys) { $t = TypVon $kk; if ($res -notcontains $t) { $res += $t } }
    return $res
}

# Zeichenflaeche fuer einen Graphen (eine Wertegruppe)
function NeueFlaeche($name) {
    $a = New-Object System.Windows.Forms.DataVisualization.Charting.ChartArea $name
    $a.BackColor = $cKarte
    $a.BorderWidth = 0
    $a.AxisX.LabelStyle.Format = "HH:mm"
    $a.AxisX.LabelStyle.ForeColor = $cText2
    $a.AxisX.LabelStyle.Font = Schrift $schrift 9 $fReg
    $a.AxisX.LineColor = $cGitter
    $a.AxisX.MajorGrid.LineColor = $cGitter
    $a.AxisX.MajorTickMark.Enabled = $false
    $a.AxisX.IntervalAutoMode = "VariableCount"
    $a.AxisY.LabelStyle.ForeColor = $cText2
    $a.AxisY.LabelStyle.Font = Schrift $schrift 9 $fReg
    $a.AxisY.LabelStyle.Angle = 0
    $a.AxisY.IsLabelAutoFit = $false
    $a.AxisY.LineColor = [System.Drawing.Color]::Transparent
    $a.AxisY.MajorGrid.LineColor = $cGitter
    $a.AxisY.MajorTickMark.Enabled = $false
    $a.AxisY.IntervalAutoMode = "VariableCount"
    foreach ($c in @($a.CursorX, $a.CursorY)) {
        $c.IsUserEnabled = $true
        $c.IsUserSelectionEnabled = $true
        $c.SelectionColor = $auswahlFarbe
    }
    $a.AxisX.ScaleView.Zoomable = $true
    $a.AxisY.ScaleView.Zoomable = $true
    $a.AxisX.ScrollBar.Enabled = $false
    $a.AxisY.ScrollBar.Enabled = $false
    return $a
}

# Mausrad: Zeitachse rein/raus in allen Graphen gleichzeitig, um die Mausposition herum
function RadZoom($chartObj, $e) {
    if ($areaListe.Count -eq 0) { return }
    $ax = $chartObj.ChartAreas[0].AxisX
    try { $xw = $ax.PixelPositionToValue($e.X) } catch { return }
    $vollVon = $ax.Minimum
    $vollBis = $ax.Maximum
    if ([double]::IsNaN($vollVon) -or [double]::IsNaN($vollBis)) { return }
    if ($ax.ScaleView.IsZoomed) { $von = $ax.ScaleView.ViewMinimum; $bis = $ax.ScaleView.ViewMaximum } else { $von = $vollVon; $bis = $vollBis }
    if ($xw -lt $von) { $xw = $von }
    if ($xw -gt $bis) { $xw = $bis }
    $faktor = if ($e.Delta -gt 0) { 0.7 } else { 1.0 / 0.7 }
    $neuVon = $xw - ($xw - $von) * $faktor
    $neuBis = $xw + ($bis - $xw) * $faktor
    if (($neuBis - $neuVon) -ge ($vollBis - $vollVon) * 0.999) { ZoomZuruecksetzen; return }
    if (($neuBis - $neuVon) -lt (10.0 / 86400.0)) { return }
    if ($neuVon -lt $vollVon) { $neuBis += ($vollVon - $neuVon); $neuVon = $vollVon }
    if ($neuBis -gt $vollBis) { $neuVon -= ($neuBis - $vollBis); $neuBis = $vollBis }
    $script:sync = $true
    try { foreach ($a in $areaListe) { $a.AxisX.ScaleView.Zoom($neuVon, $neuBis) } } finally { $script:sync = $false }
}

# Rahmen in einem Graphen ziehen: die Zeitachse der anderen Graphen folgt
function AnsichtSync($e) {
    if ($script:sync) { return }
    if ([string]$e.Axis.AxisName -ne "X") { return }
    $script:sync = $true
    try {
        $src = $e.Axis
        foreach ($a in $areaListe) {
            if ([object]::ReferenceEquals($a.AxisX, $src)) { continue }
            if ($src.ScaleView.IsZoomed) { $a.AxisX.ScaleView.Zoom($src.ScaleView.ViewMinimum, $src.ScaleView.ViewMaximum) } else { $a.AxisX.ScaleView.ZoomReset(0) }
        }
    } finally { $script:sync = $false }
}

# ---------- Mauszeiger: exakte Werte an der Mausposition ----------
$cTip = if ($dunkel) { Farbe 72 72 74 } else { Farbe 250 250 252 }
$script:hover = $null

function WertFormat($typ, [double]$v) {
    switch ($typ) {
        "Temperature" { return [string]::Format("{0:0.0} °C", $v) }
        "Load" { return [string]::Format("{0:0.0} %", $v) }
        "Clock" { return [string]::Format("{0:0} MHz", $v) }
        "Power" { return [string]::Format("{0:0.00} W", $v) }
        "Voltage" { return [string]::Format("{0:0.000} V", $v) }
        default { return [string]::Format("{0:0.##}", $v) }
    }
}

# Index des Punkts mit dem naechsten Zeitwert (Punkte sind nach Zeit sortiert), -1 wenn keine Punkte da sind
function NaechsterPunkt($r, [double]$x) {
    $n = $r.Points.Count
    if ($n -eq 0) { return -1 }
    $lo = 0; $hi = $n - 1
    while ($hi - $lo -gt 1) {
        $mid = [int][Math]::Floor(($lo + $hi) / 2)
        if ($r.Points[$mid].XValue -lt $x) { $lo = $mid } else { $hi = $mid }
    }
    if ([Math]::Abs($r.Points[$lo].XValue - $x) -le [Math]::Abs($r.Points[$hi].XValue - $x)) { return $lo }
    return $hi
}

# Linie, Wertetafel und Uhrzeit-Marke sind eigene durchsichtige Fenster ueber dem Hauptfenster
# (dadurch keine Zeichenspuren im Diagramm, und die Tafel darf ueber Graphen-Grenzen hinausragen)
function HoverInstallieren($c) {
    if (-not $script:hover) {
        $tipR = New-Object TipBild
        $tipR.Fuell = $cTip; $tipR.Rand = $cText2; $tipR.FarbeN = $cText2; $tipR.FarbeW = $cText
        $tipR.FontN = Schrift $schrift 9.5 $fReg; $tipR.FontW = Schrift $schrift 9.5 $fBold
        $tipR.Radius = (S 8); $tipR.PadX = (S 10); $tipR.PadY = (S 7); $tipR.Abstand = (S 18); $tipR.Dpi = [single](96.0 * $k)
        $zeitR = New-Object TipBild
        $zeitR.Fuell = $cTip; $zeitR.Rand = $cText2; $zeitR.FarbeN = $cText; $zeitR.FarbeW = $cText
        $zeitR.FontN = Schrift $schrift 9 $fReg; $zeitR.FontW = Schrift $schrift 9 $fReg
        $zeitR.Radius = (S 7); $zeitR.PadX = (S 8); $zeitR.PadY = (S 3); $zeitR.Dpi = [single](96.0 * $k)
        $script:hover = @{
            Linie = (New-Object SchwebeFenster $form); Tip = (New-Object SchwebeFenster $form); Zeit = (New-Object SchwebeFenster $form)
            TipR = $tipR; ZeitR = $zeitR; LinieH = 0; Schluessel = ""; TipBmp = $null; ZeitBmp = $null
        }
    }
    $c.Add_MouseMove({ param($s, $e) HoverZeigen $s $e })
    $c.Add_MouseLeave({ param($s, $e) HoverVerbergen })
}

function HoverVerbergen {
    $ov = $script:hover
    if ($ov) { $ov.Linie.Verbergen(); $ov.Tip.Verbergen(); $ov.Zeit.Verbergen() }
}

# Oberkante und Unterkante des Zeichenbereichs eines Diagramms in Pixeln (beruecksichtigt einen Zoom)
function PlotRand($a) {
    $ay = $a.AxisY
    $z = $ay.ScaleView.IsZoomed
    $oben = if ($z) { $ay.ScaleView.ViewMaximum } else { $ay.Maximum }
    $unten = if ($z) { $ay.ScaleView.ViewMinimum } else { $ay.Minimum }
    return @{ Oben = $ay.ValueToPixelPosition($oben); Unten = $ay.ValueToPixelPosition($unten) }
}

# Punkt im Diagramm -> Punkt auf dem Bildschirm
function ZuBildschirm($c, $x, $y) { return $c.PointToScreen((New-Object System.Drawing.Point([int]$x, [int]$y))) }

function HoverZeigen($c, $e) {
    $ov = $script:hover
    if (-not $ov) { return }
    if ($c.ChartAreas.Count -eq 0 -or $e.Button -ne [System.Windows.Forms.MouseButtons]::None) { HoverVerbergen; return }
    $a = $c.ChartAreas[0]
    try {
        $ax = $a.AxisX; $ay = $a.AxisY
        $zx = $ax.ScaleView.IsZoomed; $zy = $ay.ScaleView.IsZoomed
        $vx0 = if ($zx) { $ax.ScaleView.ViewMinimum } else { $ax.Minimum }
        $vx1 = if ($zx) { $ax.ScaleView.ViewMaximum } else { $ax.Maximum }
        $vy0 = if ($zy) { $ay.ScaleView.ViewMinimum } else { $ay.Minimum }
        $vy1 = if ($zy) { $ay.ScaleView.ViewMaximum } else { $ay.Maximum }
        $px0 = $ax.ValueToPixelPosition($vx0); $px1 = $ax.ValueToPixelPosition($vx1)
        $py0 = $ay.ValueToPixelPosition($vy1); $py1 = $ay.ValueToPixelPosition($vy0)
        if ($e.X -lt $px0 -or $e.X -gt $px1 -or $e.Y -lt $py0 -or $e.Y -gt $py1) { HoverVerbergen; return }
        $xv = $ax.PixelPositionToValue($e.X)
    } catch { HoverVerbergen; return }
    # Auf den naechsten Messpunkt einrasten: Linie, Uhrzeit und Werte gehoeren immer zu einer echten Messung.
    # Gibt es in der Naehe keine Messung (Luecke), bleibt die Linie frei an der Mausposition und die Werte zeigen einen Strich.
    $tol = [Math]::Max(60.0, 2.0 * $script:intervall) / 86400.0
    $xs = $xv; $besterAbstand = [double]::MaxValue
    foreach ($r in $c.Series) {
        if (-not $r.Enabled) { continue }
        $i = NaechsterPunkt $r $xv
        if ($i -lt 0) { continue }
        $pt = $r.Points[$i]
        if ($pt.IsEmpty) { continue }
        $dx = [Math]::Abs($pt.XValue - $xv)
        if ($dx -lt $besterAbstand) { $besterAbstand = $dx; $xs = $pt.XValue }
    }
    if ($besterAbstand -gt $tol) { $xs = $xv }
    $ex = [int][Math]::Round($ax.ValueToPixelPosition($xs))
    $zeitpunkt = [DateTime]::FromOADate($xs)
    $zeitText = if (($vx1 - $vx0) -gt 1.0) { $zeitpunkt.ToString("dd.MM. HH:mm:ss") } else { $zeitpunkt.ToString("HH:mm:ss") }
    $namen = @(); $werte = @(); $farben = @(); $zahlen = @()
    foreach ($r in $c.Series) {
        if (-not $r.Enabled) { continue }
        $i = NaechsterPunkt $r $xs
        $txt = "–"
        $zahl = [double]::NegativeInfinity
        if ($i -ge 0) {
            $pt = $r.Points[$i]
            if (-not $pt.IsEmpty -and [Math]::Abs($pt.XValue - $xs) -le $tol) { $zahl = [double]$pt.YValues[0]; $txt = WertFormat (TypVon $r.Name) $zahl }
        }
        $namen += $(if ($r.LegendText) { $r.LegendText } else { $r.Name })
        $farben += $r.Color
        $werte += $txt
        $zahlen += $zahl
    }
    # Wertetafel nach Groesse sortieren (groesster Wert oben, Linien ohne Wert am Ende); die Legende behaelt ihre feste Reihenfolge
    if ($namen.Count -gt 1) {
        $reihenfolge = @(0..($namen.Count - 1) | Sort-Object -Property @{ Expression = { $zahlen[$_] }; Descending = $true }, @{ Expression = { $_ }; Descending = $false })
        $namen = @($reihenfolge | ForEach-Object { $namen[$_] })
        $werte = @($reihenfolge | ForEach-Object { $werte[$_] })
        $farben = @($reihenfolge | ForEach-Object { $farben[$_] })
    }
    # Hilfslinie: in Ansicht B ueber alle Graphen, von der Oberkante des ersten bis zur Unterkante des letzten Zeichenbereichs.
    # Die Uhrzeit-Marke sitzt unten auf der Zeitleiste (dort, wo sonst die Uhrzeiten stehen).
    $c0 = $c; $cl = $c
    if ($script:ansicht -eq "B" -and $areaListe.Count -gt 1) {
        $k0 = $charts[$areaTyp[$areaListe[0].Name]]
        $kl = $charts[$areaTyp[$areaListe[$areaListe.Count - 1].Name]]
        if ($k0 -and $kl) { $c0 = $k0; $cl = $kl }
    }
    $r0 = PlotRand $c0.ChartAreas[0]
    $rl = PlotRand $cl.ChartAreas[0]
    $pm = ZuBildschirm $c $ex $e.Y
    $po = ZuBildschirm $c0 $ex $r0.Oben
    $pu = ZuBildschirm $cl $ex $rl.Unten
    $bs = [System.Windows.Forms.Screen]::FromControl($form).Bounds
    $randR = $bs.Right - (S 4); $randU = $bs.Bottom - (S 4)

    # Linie (Bild nur neu erzeugen, wenn sich die Hoehe aendert)
    $hl = [int]($pu.Y - $po.Y)
    if ($hl -lt 2) { HoverVerbergen; return }
    if ($ov.LinieH -ne $hl) {
        if ($ov.LinieBmp) { $ov.LinieBmp.Dispose() }
        $ov.LinieBmp = [TipBild]::LinieBild($hl, $cText2, 200)
        $ov.LinieH = $hl
    }
    $ov.Linie.Setze($ov.LinieBmp, [int]$pm.X, [int]$po.Y)

    # Bilder von Tafel und Uhrzeit nur neu erzeugen, wenn sich Messpunkt oder Diagramm geaendert haben
    $schluessel = [string]$c.GetHashCode() + "|" + [string]$xs + "|" + ($werte -join ";")
    if ($ov.Schluessel -ne $schluessel) {
        if ($ov.TipBmp) { $ov.TipBmp.Dispose() }
        if ($ov.ZeitBmp) { $ov.ZeitBmp.Dispose() }
        $tr = $ov.TipR
        $tr.Namen = [string[]]$namen; $tr.Werte = [string[]]$werte
        $tr.NamenFarben = [System.Drawing.Color[]]$farben
        $ov.TipBmp = $tr.Erzeuge()
        $zr = $ov.ZeitR
        $zr.Namen = [string[]]@($zeitText); $zr.Werte = [string[]]@()
        $ov.ZeitBmp = $zr.Erzeuge()
        $ov.Schluessel = $schluessel
    }
    $bt = $ov.TipBmp; $bz = $ov.ZeitBmp

    # Wertetafel neben der Linie, am Bildschirmrand auf die andere Seite
    $tx = $pm.X + (S 16)
    if ($tx + $bt.Width -gt $randR) { $tx = $pm.X - (S 16) - $bt.Width }
    $ty = $pm.Y + (S 16)
    if ($ty + $bt.Height -gt $randU) { $ty = $pm.Y - (S 16) - $bt.Height }
    if ($tx -lt $bs.Left) { $tx = $bs.Left }
    if ($ty -lt $bs.Top) { $ty = $bs.Top }
    $ov.Tip.Setze($bt, [int]$tx, [int]$ty)

    # Uhrzeit-Marke unten auf der Zeitleiste
    $zx0 = $pm.X - [int]($bz.Width / 2)
    if ($zx0 -lt $bs.Left) { $zx0 = $bs.Left }
    if ($zx0 + $bz.Width -gt $randR) { $zx0 = $randR - $bz.Width }
    $zy0 = $pu.Y + (S 4)
    if ($zy0 + $bz.Height -gt $randU) { $zy0 = $randU - $bz.Height }
    $ov.Zeit.Setze($bz, [int]$zx0, [int]$zy0)
}
# Nach dem Ziehen eines Zoom-Rahmens: Zeitachse der anderen Graphen angleichen
$script:quelleChart = $null
$abgleichTimer = New-Object System.Windows.Forms.Timer
$abgleichTimer.Interval = 80
function AnsichtAbgleichen($chartObj) {
    if ($script:sync -or $null -eq $chartObj -or $chartObj.ChartAreas.Count -eq 0) { return }
    $src = $chartObj.ChartAreas[0].AxisX
    $script:sync = $true
    try {
        foreach ($a in $areaListe) {
            if ([object]::ReferenceEquals($a.AxisX, $src)) { continue }
            if ($src.ScaleView.IsZoomed) { $a.AxisX.ScaleView.Zoom($src.ScaleView.ViewMinimum, $src.ScaleView.ViewMaximum) }
            elseif ($a.AxisX.ScaleView.IsZoomed) { $a.AxisX.ScaleView.ZoomReset(0) }
        }
    } finally { $script:sync = $false }
}
$abgleichTimer.Add_Tick({ $abgleichTimer.Stop(); AnsichtAbgleichen $script:quelleChart })

# Ein eigenes Diagramm pro Wertegruppe (Legende oben, eigene Skala)
function ChartFuer($typ) {
    if ($charts.ContainsKey($typ)) { return $charts[$typ] }
    $c = New-Object System.Windows.Forms.DataVisualization.Charting.Chart
    $c.Dock = "Fill"
    $c.BackColor = $cKarte
    $c.AntiAliasing = [System.Windows.Forms.DataVisualization.Charting.AntiAliasingStyles]::All
    $c.TextAntiAliasingQuality = [System.Windows.Forms.DataVisualization.Charting.TextAntiAliasingQuality]::High
    $a = NeueFlaeche ("A_" + $typ)
    $a.Position.Auto = $false
    $a.Position.X = 0; $a.Position.Y = 0; $a.Position.Width = 100; $a.Position.Height = 100
    [void]$c.ChartAreas.Add($a)
    # Gruppenname senkrecht am linken Rand (immer in derselben Spalte, unabhaengig von der Breite der Skala)
    $ti = New-Object System.Windows.Forms.DataVisualization.Charting.Title
    $ti.Text = GruppeName $typ
    $ti.Font = Schrift $schrift 9 $fBold
    $ti.ForeColor = $cText2
    $ti.Alignment = [System.Drawing.ContentAlignment]::MiddleCenter
    $ti.TextOrientation = [System.Windows.Forms.DataVisualization.Charting.TextOrientation]::Rotated270
    [void]$c.Titles.Add($ti)
    $lg = New-Object System.Windows.Forms.DataVisualization.Charting.Legend "L"
    # Legende oben rechts (automatisch rechtsbuendig am oberen Rand des Diagramms), im freien Streifen ueber dem Zeichenbereich
    $lg.Docking = "Top"
    $lg.Alignment = "Far"
    $lg.LegendStyle = [System.Windows.Forms.DataVisualization.Charting.LegendStyle]::Row
    $lg.TableStyle = [System.Windows.Forms.DataVisualization.Charting.LegendTableStyle]::Wide
    $lg.Position.Auto = $false
    $lg.BackColor = [System.Drawing.Color]::Transparent
    $lg.ForeColor = $cText
    $lg.Font = Schrift $schrift 9 $fReg
    $lg.Enabled = $false   # die Legende zeichnet die eigene Legendenzeile (siehe LegendeAktualisieren)
    [void]$c.Legends.Add($lg)
    $lz = New-Object LegendenZeile
    $lz.BackColor = $cKarte; $lz.FarbeText = $cText; $lz.Schrift = Schrift $schrift 9 $fReg
    $lz.Linie = (S 20); $lz.Luecke = (S 6); $lz.Abstand = (S 18); $lz.Skala = [single]$k
    $c.Controls.Add($lz)
    $c.Tag = $lz
    $c.Add_MouseEnter({ param($s, $e) $s.Focus() })
    $c.Add_MouseWheel({ param($s, $e) RadZoom $s $e })
    $c.Add_DoubleClick({ ZoomZuruecksetzen })
    $c.Add_AxisViewChanged({ param($s, $e) AnsichtSync $e })
    $c.Add_Resize({ param($s, $e) try { InnerPlotSetzen $s } catch {} })
    $c.Add_MouseUp({ param($s, $e) $script:quelleChart = $s; $abgleichTimer.Stop(); $abgleichTimer.Start() })
    HoverInstallieren $c
    $charts[$typ] = $c
    $areaTyp[$a.Name] = $typ
    return $c
}

# Legendenzeile eines gestapelten Diagramms neu aufbauen und rechtsbuendig an $rechtsX (Pixel) setzen
function LegendeAktualisieren($c, $rechtsX) {
    $lz = $c.Tag
    if ($null -eq $lz -or $lz.GetType().Name -ne "LegendenZeile") { return }
    $namen = @(); $farben = @(); $staerken = @()
    foreach ($sr in $c.Series) {
        if (-not $sr.Enabled) { continue }
        $namen += $(if ($sr.LegendText) { $sr.LegendText } else { $sr.Name })
        $farben += $sr.Color
        $staerken += [single]$sr.BorderWidth
    }
    $lz.Namen = [string[]]$namen
    $lz.Farben = [System.Drawing.Color[]]$farben
    $lz.Staerken = [single[]]$staerken
    $lz.Anpassen()
    $lz.Left = [Math]::Max(0, [int]($rechtsX - $lz.Width))
    $lz.Top = (S 3)
    $lz.BringToFront()
}

# Zeichenbereich eines Diagramms: links nur so viel Rand, wie Skala und Achsentitel brauchen (in Pixeln, unabhaengig von der Fensterbreite)
function InnerPlotSetzen($c) {
    if ($null -eq $c -or $c.ChartAreas.Count -eq 0) { return }
    $w = $c.ClientSize.Width
    if ($w -lt (S 200)) { return }
    $a = $c.ChartAreas[0]
    $einzel = [object]::ReferenceEquals($c, $chart)
    $links = if ($einzel) { S 46 } else { S 70 }
    $x = 100.0 * $links / $w
    $unten = $true
    if (-not $einzel -and $areaListe.Count -gt 0) { $unten = [object]::ReferenceEquals($a, $areaListe[$areaListe.Count - 1]) }
    $a.InnerPlotPosition.Auto = $false
    $a.InnerPlotPosition.X = $x
    $rechts = S 12
    $a.InnerPlotPosition.Width = 100.0 - $x - 100.0 * $rechts / $w
    # Gruppenname: feste Spalte ganz links (in Pixeln), Text senkrecht und mittig
    if (-not $einzel -and $c.Titles.Count -gt 0) {
        $ti = $c.Titles[0]
        $ti.Position.Auto = $false
        $ti.Position.X = 100.0 * (S 2) / $w
        $ti.Position.Y = 0
        $ti.Position.Width = 100.0 * (S 22) / $w
        $ti.Position.Height = 100
    }
    $h = $c.ClientSize.Height
    if ($h -gt 0) {
        if ($einzel) { $y = 4.0; $hoehe = 88.0 }
        else {
            # Legende: eigene Zeile oben rechts, exakt rechtsbuendig zum Zeichenbereich. Der Zeichenbereich beginnt knapp darunter;
            # die oberste Zahl der Skala sitzt links, die Legende rechts: beide teilen sich den Streifen.
            LegendeAktualisieren $c ($w - $rechts)
            $lh = S 17
            $y = 100.0 * ((S 4) + $lh + (S 10)) / $h
            $unterRand = if ($unten) { S 28 } else { S 12 }
            $hoehe = 100.0 - $y - 100.0 * $unterRand / $h
        }
        $a.InnerPlotPosition.Y = $y
        $a.InnerPlotPosition.Height = [Math]::Max(10.0, $hoehe)
    }
}

# Graphen untereinander anordnen (nur Gruppen mit Auswahl); Zeitbeschriftung nur beim untersten
function AreasBauen {
    $aktive = @(AktiveGruppen)
    $n = $aktive.Count
    $grHinweis.Visible = ($n -eq 0)
    $grLeiste.Visible = ($n -eq 0)
    foreach ($typ in @($charts.Keys)) {
        if ($aktive -notcontains $typ) { $stapel.Controls.Remove($charts[$typ]); $charts[$typ].Dispose(); $charts.Remove($typ) }
    }
    $stapel.SuspendLayout()
    $stapel.Controls.Clear()
    $stapel.RowStyles.Clear()
    $stapel.RowCount = [Math]::Max(1, $n)
    $liste = @()
    for ($i = 0; $i -lt $n; $i++) {
        $c = ChartFuer $aktive[$i]
        [void]$stapel.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Percent, (100.0 / $n))))
        $stapel.Controls.Add($c, 0, $i)
        $a = $c.ChartAreas[0]
        $unten = ($i -eq $n - 1)
        $a.AxisX.LabelStyle.Enabled = $unten

        $liste += $a
    }
    $stapel.ResumeLayout()
    $script:areaListe = $liste
    foreach ($typ in $aktive) { InnerPlotSetzen $charts[$typ] }
}

# ---- Ansichtsverwaltung: A = ein Diagramm mit Umschalter, B = gestapelte Diagramme ----






function SerienSichtbarkeit {
    foreach ($key in @($serien.Keys)) { $serien[$key].Enabled = ((TypVon $key) -eq $script:graphGruppe) }
    $areaTyp["Haupt"] = $script:graphGruppe
}

# Ansicht A: Umschalter (Temperatur / Auslastung / ...) ueber dem Graph
function GruppenLeisteBauen {
    $aktive = @(AktiveGruppen)
    if ($aktive.Count -gt 0 -and $aktive -notcontains $script:graphGruppe) { $script:graphGruppe = $aktive[0] }
    if ($aktive.Count -eq 0) { $script:graphGruppe = $null }
    $grLeiste.Visible = $true
    $grSeg.Controls.Clear()
    $grHinweis.Visible = ($aktive.Count -eq 0)
    $grSeg.Visible = ($aktive.Count -gt 0)
    $breitePill = S 104
    for ($i = 0; $i -lt $aktive.Count; $i++) {
        $pb = New-Object PillButton
        $pb.Text = GruppeName $aktive[$i]
        $pb.Tag = $aktive[$i]
        $pb.Size = New-Object System.Drawing.Size($breitePill, (S 26))
        $pb.Location = New-Object System.Drawing.Point(((S 4) + $breitePill * $i), (S 4))
        $pb.Font = Schrift $schrift 9.5 $fReg
        $pb.Hintergrund = $cSegment; $pb.FarbeAktiv = $cSegAktiv; $pb.FarbeHover = $cSegment
        $pb.FarbeText = $cText2; $pb.FarbeTextAktiv = $cText; $pb.Radius = (S 8)
        $pb.Aktiv = ($aktive[$i] -eq $script:graphGruppe)
        $pb.Add_Click({
            param($sender, $e)
            $script:graphGruppe = [string]$sender.Tag
            foreach ($q in $grSeg.Controls) { $q.Aktiv = ([string]$q.Tag -eq $script:graphGruppe); $q.Invalidate() }
            SerienSichtbarkeit
            ZoomZuruecksetzen
            if ($form.Visible) { Aktualisieren }
        })
        $grSeg.Controls.Add($pb)
    }
    $grSeg.Width = (S 8) + $breitePill * $aktive.Count
    $script:areaListe = @($flaeche)
    SerienSichtbarkeit
}

function GraphLayout { if ($script:ansicht -eq "A") { GruppenLeisteBauen } else { AreasBauen } }

function AnsichtSetzen($modus) {
    $script:ansicht = $modus
    foreach ($pb in $abPillen) { $pb.Aktiv = ([string]$pb.Tag -eq $modus); $pb.Invalidate() }
    $chart.Visible = ($modus -eq "A")
    $stapel.Visible = ($modus -eq "B")
    KachelnAbgleichen
    if ($modus -eq "A") { GruppenLeisteBauen; InnerPlotSetzen $chart } else { AreasBauen }
    ZoomZuruecksetzen
    EinstellungenSpeichern
    if ($form.Visible) { Aktualisieren }
}

function GraphSetzen($key, $an) {
    if ($an) {
        $graphSet[$key] = $true
        if ($script:ansicht -eq "A") { $script:graphGruppe = TypVon $key }
        if (-not $serien.ContainsKey($key)) { VerlaufLaden @{ $key = $true } }
        [void](Reihe $key)
    } else {
        $graphSet.Remove($key)
        if ($serien.ContainsKey($key)) {
            [void]$chart.Series.Remove($serien[$key])
            $cb = $charts[(TypVon $key)]
            if ($cb) { [void]$cb.Series.Remove($serienB[$key]) }
            $serien.Remove($key); $serienB.Remove($key)
        }
        $letzteX.Remove($key); $maxKey.Remove($key); $minKey.Remove($key)
    }
    GraphLayout
    ZoomZuruecksetzen
    EinstellungenSpeichern
    if ($form.Visible) { Aktualisieren }
}
# Graphen und Kachel-Min/Max zuruecksetzen: ab jetzt neu zeichnen. Die gespeicherten Verlaufsdateien bleiben erhalten.
function GraphenZuruecksetzen {
    $script:ab = Get-Date
    foreach ($key in @($serien.Keys)) {
        $serien[$key].Points.Clear()
        $serienB[$key].Points.Clear()
    }
    $letzteX.Clear(); $maxKey.Clear(); $minKey.Clear()
    $minmax.Clear()
    ZoomZuruecksetzen
    EinstellungenSpeichern
    if ($form.Visible) { Aktualisieren }
}

# Skala eng um die Werte im sichtbaren Zeitfenster: Rand 15 %, Mindestspanne je Gruppe, Schrittweite 1/2/5 x 10^n.
# Gibt $null zurueck, wenn im Fenster noch keine Werte da sind (dann gilt die feste Skala).
function DynamischeSkala($typ, $a, $robust) {
    $vMin = [double]::MaxValue; $vMax = [double]::MinValue
    $xVon = $a.AxisX.Minimum; $xBis = $a.AxisX.Maximum
    if ($robust) {
        # "ohne Spitzen": 2. bis 98. Perzentil aller Werte dieser Gruppe im sichtbaren Fenster
        $reihen = [System.Windows.Forms.DataVisualization.Charting.Series[]]@(@($serien.Keys) | Where-Object { $_.StartsWith("$typ|") } | ForEach-Object { $serien[$_] })
        if ($reihen.Count -gt 0) { $mm = [SerienHilfe]::BereichRobust($reihen, $xVon, $xBis, 0.02, 0.98); $vMin = $mm[0]; $vMax = $mm[1] }
    } else {
        foreach ($kk in @($serien.Keys)) {
            if (-not $kk.StartsWith("$typ|")) { continue }
            $mm = [SerienHilfe]::MinMax($serien[$kk], $xVon, $xBis)
            if ($mm[0] -lt $vMin) { $vMin = $mm[0] }
            if ($mm[1] -gt $vMax) { $vMax = $mm[1] }
        }
    }
    if ($vMin -gt $vMax) { return $null }
    $minSpanne = switch ($typ) { "Temperature" { 8.0 } "Load" { 10.0 } "Clock" { 200.0 } "Power" { 2.0 } "Voltage" { 0.004 } default { 1.0 } }
    $spanne = [Math]::Max($vMax - $vMin, $minSpanne)
    $mitte = ($vMin + $vMax) / 2.0
    $lo = $mitte - $spanne / 2.0 - $spanne * 0.15
    $hi = $mitte + $spanne / 2.0 + $spanne * 0.15
    if ($typ -eq "Load" -or $typ -eq "Clock" -or $typ -eq "Power") { if ($lo -lt 0) { $lo = 0 } }
    if ($typ -eq "Load" -and $hi -gt 100) { $hi = 100 }
    # Auslastung, die fast den ganzen Bereich nutzt (Spitzen bis 100 %), bleibt bei 0 bis 100 % mit 25er-Schritten
    if ($typ -eq "Load" -and ($hi - $lo) -ge 70) { $lo = 0; $hi = 100 }
    $roh = [Math]::Max(($hi - $lo) / 4.0, 1e-9)
    $pot = [Math]::Pow(10, [Math]::Floor([Math]::Log10($roh)))
    $f = $roh / $pot
    $schritt = $pot * $(if ($f -le 1) { 1 } elseif ($f -le 2) { 2 } elseif ($f -le 2.5) { 2.5 } elseif ($f -le 5) { 5 } else { 10 })
    # Nachkommastellen: so viele, dass die Schrittweite exakt dargestellt wird (mindestens 2 bei Spannung)
    $dez = if ($typ -eq "Voltage") { 2 } else { 0 }
    while ($dez -lt 6 -and [Math]::Abs([Math]::Round($schritt * [Math]::Pow(10, $dez)) - $schritt * [Math]::Pow(10, $dez)) -gt 1e-6) { $dez++ }
    $mn = [Math]::Round([Math]::Floor($lo / $schritt) * $schritt, $dez + 1)
    $mx = [Math]::Round([Math]::Ceiling($hi / $schritt) * $schritt, $dez + 1)
    if ($typ -eq "Load" -and $mx -gt 100) { $mx = 100 }
    $zahl = if ($dez -gt 0) { "0." + ("0" * $dez) } else { "0" }
    $fmt = switch ($typ) { "Temperature" { $zahl + "°" } "Load" { $zahl + ' \%' } "Power" { $zahl + ' \W' } default { $zahl } }
    return @{ Mn = $mn; Mx = $mx; Schritt = $schritt; Fmt = $fmt }
}

# Achsen eines Graphen passend zu seiner Wertegruppe
function AchsenSetzen($a) {
    $typ = $areaTyp[$a.Name]
    if (-not $typ) { return }
    $hm = 0
    foreach ($kk in $serien.Keys) { if ($kk.StartsWith("$typ|") -and $maxKey.ContainsKey($kk) -and $maxKey[$kk] -gt $hm) { $hm = $maxKey[$kk] } }
    $vSchritt = 0
    try {
        $dynErg = $null
        $modus = $script:skala[$typ]
        if ($modus -eq "dynamisch" -or $modus -eq "robust") { $dynErg = DynamischeSkala $typ $a ($modus -eq "robust") }
        if ($dynErg) { $mn = $dynErg.Mn; $mx = $dynErg.Mx; $fmt = $dynErg.Fmt; $vSchritt = $dynErg.Schritt }
        else { switch ($typ) {
            "Temperature" { $mn = 20; $mx = [Math]::Max(100, [Math]::Ceiling(($hm + 5) / 10) * 10); $fmt = "0°" }
            "Load" { $mn = 0; $mx = 100; $fmt = '0 \%' }
            "Clock" { $mn = 0; $mx = [Math]::Max(1000, [Math]::Ceiling($hm * 1.1 / 1000) * 1000); $fmt = "0" }
            "Power" { $mn = 0; $mx = [Math]::Max(8, [Math]::Ceiling(($hm + 1) / 4) * 4); $fmt = '0 \W' }
            "Voltage" { $mn = 0; $mx = 2; $fmt = "0.00" }
            default { $mn = 0; $mx = [Math]::Max(1, [Math]::Ceiling($hm * 1.2)); $fmt = "0.##" }
        } }
        $cx = if ($script:ansicht -eq "B" -and $charts.ContainsKey($typ)) { $charts[$typ] } else { $chart }
        $plotPx = $a.InnerPlotPosition.Height / 100.0 * $cx.ClientSize.Height
        $teile = if ($plotPx -ge (S 88)) { 4 } elseif ($plotPx -ge (S 44)) { 2 } else { 1 }
        $intervall = ($mx - $mn) / $teile
        if ($vSchritt -gt 0) {
            $anzSchritte = [Math]::Max(1, [int][Math]::Round(($mx - $mn) / $vSchritt))
            $k = [Math]::Max(1, [int][Math]::Ceiling($anzSchritte / $teile))
            $intervall = $vSchritt * $k
            $mx = [Math]::Round($mn + $intervall * [Math]::Ceiling($anzSchritte / $k), 6)
        }
        $sig = "$mn|$mx|$fmt|$intervall"
        if ($script:achsenCache[$a.Name] -eq $sig) { return }
        $script:achsenCache[$a.Name] = $sig
        $a.AxisY.Minimum = $mn
        $a.AxisY.Maximum = $mx
        $a.AxisY.LabelStyle.Format = $fmt
        $a.AxisY.Interval = $intervall
    } catch {}
}

function Aktualisieren {
    $jetzt = [DateTime]::Now
    $jetztOA = $jetzt.ToOADate()
    $imTakt = ($script:takt % $script:intervall -eq 0)
    $script:takt++
    $sichtbar = ($form.WindowState -ne [System.Windows.Forms.FormWindowState]::Minimized)
    # Die Zeitachse laeuft so oft weiter, wie man es sieht: mindestens ein Bildpunkt Verschiebung. Kurze Zeitraeume (5/15 Min) laufen
    # jede Sekunde, lange (6/24 Std) verschieben sich pro Sekunde nur Bruchteile eines Bildpunkts und werden entsprechend seltener gezeichnet.
    $minutenX = $bereiche[$script:bereichIdx][1]
    $pxProSek = [Math]::Max(300, $form.ClientSize.Width - (S 160)) / ($minutenX * 60.0)
    $achsenAlle = [Math]::Max(1, [int][Math]::Ceiling(1.0 / $pxProSek))
    $script:achsenTakt++
    $achsen = ($imTakt -or $script:achsenErzwingen -or ($script:achsenTakt % $achsenAlle -eq 0))
    $werte = @{}
    $cpus = @($pc.Hardware | Where-Object { $_.HardwareType -eq [LibreHardwareMonitor.Hardware.HardwareType]::Cpu })
    if ($cpus.Count -gt 0) { $script:cpuName = $cpus[0].Name }
    foreach ($cpu in $cpus) {
        $cpu.Update()
        $takteMax = $null
        foreach ($s in $cpu.Sensors) {
            if ($null -eq $s.Value) { continue }
            $typ = $s.SensorType.ToString()
            $v = [double]$s.Value
            if ([double]::IsNaN($v) -or [double]::IsInfinity($v)) { continue }
            $werte["$typ|$($s.Name)"] = $v
            if ($typ -eq "Clock" -and $s.Name -match '^CPU Core #\d+$') { if ($null -eq $takteMax -or $v -gt $takteMax) { $takteMax = $v } }
        }
        if ($null -ne $takteMax) { $werte["Clock|Max"] = $takteMax }
    }
    $kopf.Text = $script:cpuName
    if ($sichtbar -and $script:topAn -and $topCpu.Visible) {
        try { TopAktualisieren } catch {}
    }

    if ($sichtbar) {
        foreach ($key in @(KachelAnzeige)) {
            if ($werte.ContainsKey($key)) { KarteAktualisieren $key $werte[$key] }
        }
    }

    if ($imTakt) {
        $g = $jetzt.AddMinutes(-$maxMinuten).ToOADate()
        foreach ($key in @($graphSet.Keys)) {
            if (-not $werte.ContainsKey($key)) { continue }
            PunktHinzu $key $jetztOA $werte[$key]
            foreach ($r in @($serien[$key], $serienB[$key])) {
                while ($r.Points.Count -gt 0 -and $r.Points[0].XValue -lt $g) { $r.Points.RemoveAt(0) }
            }
        }
        try { Speichern $jetzt $werte } catch {}
    }

    $gezoomt = $false
    foreach ($a in $areaListe) { if ($a.AxisX.ScaleView.IsZoomed -or $a.AxisY.ScaleView.IsZoomed) { $gezoomt = $true } }
    $knopf.Visible = $gezoomt
    if ($sichtbar -and $achsen -and -not $gezoomt) {
        $minuten = $bereiche[$script:bereichIdx][1]
        $fmtX = if ($minuten -le 15) { "HH:mm:ss" } else { "HH:mm" }
        foreach ($a in $areaListe) {
            $a.AxisX.Minimum = $jetzt.AddMinutes(-$minuten).ToOADate()
            $a.AxisX.Maximum = $jetztOA
            if ($a.AxisX.LabelStyle.Format -ne $fmtX) { $a.AxisX.LabelStyle.Format = $fmtX }
            AchsenSetzen $a
        }
        $script:achsenErzwingen = $false
    }
}

# ---------- Auswahl-Fenster ----------
function AuswahlOeffnen {
    do {
        $script:dlgNeu = $false
        $dlg = New-Object System.Windows.Forms.Form
        $dlg.Text = "Anzeige auswählen"
        if ($form.Icon) { $dlg.Icon = $form.Icon }
        $dlg.AutoScaleMode = "None"
        $dlg.ClientSize = New-Object System.Drawing.Size((S 580), ([Math]::Min((S 780), $arbeit.Height - (S 80))))
        $dlg.StartPosition = "CenterParent"
        $dlg.FormBorderStyle = "FixedDialog"
        $dlg.MaximizeBox = $false; $dlg.MinimizeBox = $false; $dlg.ShowInTaskbar = $false
        $dlg.BackColor = $cHinter; $dlg.ForeColor = $cText
        $dlg.Font = Schrift $schrift 10 $fReg
        $dlg.Padding = New-Object System.Windows.Forms.Padding((S 24), (S 18), (S 24), (S 18))
        $dlg.Add_HandleCreated({ param($s, $e) [Sys]::Dunkel($s.Handle, $dunkel) })

        $aussen = New-Object KartePanel
        $aussen.Dock = "Fill"
        $aussen.Fuell = $cKarte; $aussen.Rand = $cRand; $aussen.Hintergrund = $cHinter; $aussen.Radius = (S 14)
        $aussen.Padding = New-Object System.Windows.Forms.Padding((S 10))
        $scroll = New-Object System.Windows.Forms.Panel
        $scroll.Dock = "Fill"
        $scroll.AutoScroll = $true
        $scroll.BackColor = $cKarte
        $aussen.Controls.Add($scroll)
        $dlg.Controls.Add($aussen)

        $unten = New-Object System.Windows.Forms.Panel
        $unten.Dock = "Bottom"; $unten.Height = (S 58); $unten.BackColor = $cHinter
        $bFertig = New-Object PillButton
        $bFertig.Text = "Fertig"; $bFertig.Size = New-Object System.Drawing.Size((S 110), (S 34))
        $bFertig.Location = New-Object System.Drawing.Point(($dlg.ClientSize.Width - (S 48) - (S 110)), (S 18))
        $bFertig.Font = Schrift $schrift 9.5 $fReg; $bFertig.Hintergrund = $cHinter
        $bFertig.Aktiv = $true; $bFertig.FarbeAktiv = $cBlau; $bFertig.FarbeTextAktiv = [System.Drawing.Color]::White; $bFertig.Radius = (S 10)
        $bFertig.Add_Click({ param($s, $e) $s.FindForm().Close() })
        $bStandard = New-Object PillButton
        $bStandard.Text = "Standard wiederherstellen"; $bStandard.Size = New-Object System.Drawing.Size((S 210), (S 34))
        $bStandard.Location = New-Object System.Drawing.Point(0, (S 18))
        $bStandard.Font = Schrift $schrift 9.5 $fReg; $bStandard.Hintergrund = $cHinter
        $bStandard.Aktiv = $true; $bStandard.FarbeAktiv = $cSegment; $bStandard.FarbeTextAktiv = $cText; $bStandard.Radius = (S 10)
        $bStandard.Add_Click({
            param($s, $e)
            $d = StandardSets
            $script:skala = @{ Temperature = "fest"; Load = "fest"; Clock = "fest"; Power = "fest"; Voltage = "dynamisch" }
            $script:achsenCache = @{}; $script:achsenErzwingen = $true
            # erst abwaehlen, dann anwaehlen, damit die Obergrenze nie im Weg ist
            foreach ($it in $katalog) { if (-not $d.K.ContainsKey($it.Key)) { [void](KachelSetzen $it.Key $false) } }
            foreach ($it in $katalog) { if ($d.K.ContainsKey($it.Key)) { [void](KachelSetzen $it.Key $true) } }
            foreach ($it in $katalog) {
                if ($d.G.ContainsKey($it.Key) -ne $graphSet.ContainsKey($it.Key)) { GraphSetzen $it.Key $d.G.ContainsKey($it.Key) }
            }
            $script:dlgNeu = $true
            $s.FindForm().Close()
        })
        $unten.Controls.Add($bFertig); $unten.Controls.Add($bStandard)
        # Messintervall fuer Graph und Verlauf
        $ivPanel = New-Object System.Windows.Forms.Panel
        $ivPanel.Dock = "Bottom"; $ivPanel.Height = (S 200); $ivPanel.BackColor = $cHinter
        $ivT = New-Object System.Windows.Forms.Label
        $ivT.Text = "Messintervall für Graph und Verlauf"; $ivT.Font = Schrift $schrift 9.5 $fBold; $ivT.ForeColor = $cText; $ivT.BackColor = $cHinter
        $ivT.AutoSize = $true; $ivT.Location = New-Object System.Drawing.Point((S 2), (S 12))
        $ivSeg = New-Object KartePanel
        $ivSeg.Fuell = $cSegment; $ivSeg.Rand = $cSegment; $ivSeg.Hintergrund = $cHinter; $ivSeg.Radius = (S 10)
        $ivSeg.Size = New-Object System.Drawing.Size((S (4 + 66 * 5 + 4)), (S 34))
        $ivSeg.Location = New-Object System.Drawing.Point(0, (S 36))
        $script:dlgIvNote = New-Object System.Windows.Forms.Label
        $script:dlgIvNote.Text = IntervallText
        $script:dlgIvNote.ForeColor = $cText2; $script:dlgIvNote.BackColor = $cHinter; $script:dlgIvNote.Font = Schrift $schrift 9 $fReg
        $script:dlgIvNote.Location = New-Object System.Drawing.Point((S 2), (S 76)); $script:dlgIvNote.Size = New-Object System.Drawing.Size((S 530), (S 20))
        $iv = @(1, 5, 10, 30, 60)
        for ($q = 0; $q -lt $iv.Count; $q++) {
            $pb = New-Object PillButton
            $pb.Text = "$($iv[$q]) s"; $pb.Tag = $iv[$q]
            $pb.Size = New-Object System.Drawing.Size((S 66), (S 26))
            $pb.Location = New-Object System.Drawing.Point((S (4 + 66 * $q)), (S 4))
            $pb.Font = Schrift $schrift 9.5 $fReg
            $pb.Hintergrund = $cSegment; $pb.FarbeAktiv = $cSegAktiv; $pb.FarbeHover = $cSegment
            $pb.FarbeText = $cText2; $pb.FarbeTextAktiv = $cText; $pb.Radius = (S 8)
            $pb.Aktiv = ($iv[$q] -eq $script:intervall)
            $pb.Add_Click({
                param($sender, $e)
                $script:intervall = [int]$sender.Tag
                foreach ($z in $sender.Parent.Controls) { $z.Aktiv = ([int]$z.Tag -eq $script:intervall); $z.Invalidate() }
                $script:takt = 0
                RetentionSetzen
                EinstellungenSpeichern
                $script:dlgIvNote.Text = IntervallText
            })
            $ivSeg.Controls.Add($pb)
        }
        $cbTop = New-Object System.Windows.Forms.CheckBox
        $cbTop.Text = "Top 3 Programme (CPU und Arbeitsspeicher) in der Kopfzeile zeigen"
        $cbTop.AutoSize = $true; $cbTop.ForeColor = $cText; $cbTop.BackColor = $cHinter
        $cbTop.Location = New-Object System.Drawing.Point((S 2), (S 104))
        $cbTop.Checked = $script:topAn
        $cbTop.Add_CheckedChanged({
            param($s, $e)
            $script:topAn = $s.Checked
            EinstellungenSpeichern
            KopfPositionieren
            if ($script:topAn) { $script:topZaehler = 0 }
        })
        $script:dlgResetNote = New-Object System.Windows.Forms.Label
        $script:dlgResetNote.Text = "Neu beginnen löscht nur die Anzeige. Die gespeicherten Verlaufsdateien bleiben erhalten."
        $script:dlgResetNote.ForeColor = $cText2; $script:dlgResetNote.BackColor = $cHinter; $script:dlgResetNote.Font = Schrift $schrift 9 $fReg
        $script:dlgResetNote.Location = New-Object System.Drawing.Point((S 2), (S 172)); $script:dlgResetNote.Size = New-Object System.Drawing.Size((S 530), (S 20))
        $btnReset = New-Object PillButton
        $btnReset.Text = "Graphen neu beginnen (ab jetzt)"
        $btnReset.Size = New-Object System.Drawing.Size((S 250), (S 32)); $btnReset.Location = New-Object System.Drawing.Point(0, (S 136))
        $btnReset.Font = Schrift $schrift 9.5 $fReg; $btnReset.Hintergrund = $cHinter; $btnReset.Aktiv = $true
        $btnReset.FarbeAktiv = $cBlau; $btnReset.FarbeTextAktiv = [System.Drawing.Color]::White; $btnReset.Radius = (S 10)
        $btnReset.Add_Click({
            param($s, $e)
            GraphenZuruecksetzen
            $script:dlgResetNote.Text = "Erledigt: Die Graphen beginnen ab jetzt neu."
            $script:dlgBtnZeigen.Visible = $true
        })
        $btnZeigen = New-Object PillButton
        $script:dlgBtnZeigen = $btnZeigen
        $btnZeigen.Text = "Älteren Verlauf wieder zeigen"
        $btnZeigen.Size = New-Object System.Drawing.Size((S 230), (S 32)); $btnZeigen.Location = New-Object System.Drawing.Point((S 262), (S 136))
        $btnZeigen.Font = Schrift $schrift 9.5 $fReg; $btnZeigen.Hintergrund = $cHinter; $btnZeigen.Aktiv = $true
        $btnZeigen.FarbeAktiv = $cSegment; $btnZeigen.FarbeTextAktiv = $cText; $btnZeigen.Radius = (S 10)
        $btnZeigen.Visible = ($null -ne $script:ab)
        $btnZeigen.Add_Click({
            param($s, $e)
            $script:ab = $null
            EinstellungenSpeichern
            $script:dlgResetNote.Text = "Der ältere Verlauf erscheint beim nächsten Start wieder."
            $s.Visible = $false
        })
        $ivPanel.Controls.Add($ivT); $ivPanel.Controls.Add($ivSeg); $ivPanel.Controls.Add($script:dlgIvNote); $ivPanel.Controls.Add($cbTop)
        $ivPanel.Controls.Add($btnReset); $ivPanel.Controls.Add($btnZeigen); $ivPanel.Controls.Add($script:dlgResetNote)
        $dlg.Controls.Add($ivPanel)
        $dlg.Controls.Add($unten)

        $kopfD = New-Object System.Windows.Forms.Panel
        $kopfD.Dock = "Top"; $kopfD.Height = (S 78); $kopfD.BackColor = $cHinter
        $t1 = New-Object System.Windows.Forms.Label
        $t1.Text = "Anzeige auswählen"; $t1.Font = Schrift $schriftDick 16 $fReg; $t1.ForeColor = $cText; $t1.BackColor = $cHinter
        $t1.AutoSize = $true; $t1.Location = New-Object System.Drawing.Point(0, 0)
        $t2 = New-Object System.Windows.Forms.Label
        $t2.Text = "Haken setzen, wo ein Wert erscheinen soll: als Kachel und/oder im Graph."
        $t2.Font = Schrift $schrift 9.5 $fReg; $t2.ForeColor = $cText2; $t2.BackColor = $cHinter
        $t2.AutoSize = $true; $t2.Location = New-Object System.Drawing.Point((S 2), (S 32))
        $xK = (S 580) - (S 48) - (S 20) - (S 24) - (S 190)
        $xG = $xK + (S 90)
        $h1 = New-Object System.Windows.Forms.Label
        $h1.Text = "Kachel"; $h1.ForeColor = $cText2; $h1.BackColor = $cHinter; $h1.AutoSize = $true
        $h1.Location = New-Object System.Drawing.Point(($xK + (S 10) - (S 6)), (S 56))
        $h2 = New-Object System.Windows.Forms.Label
        $h2.Text = "Graph"; $h2.ForeColor = $cText2; $h2.BackColor = $cHinter; $h2.AutoSize = $true
        $h2.Location = New-Object System.Drawing.Point(($xG + (S 10) - (S 4)), (S 56))
        $script:dlgSperre = $false
        $script:dlgZaehler = New-Object System.Windows.Forms.Label
        $script:dlgZaehler.Text = KachelZaehlerText
        $script:dlgZaehler.ForeColor = $cText2; $script:dlgZaehler.BackColor = $cHinter
        $script:dlgZaehler.TextAlign = "MiddleRight"
        $script:dlgZaehler.Font = Schrift $schrift 9 $fReg
        $script:dlgZaehler.AutoSize = $false
        $script:dlgZaehler.Size = New-Object System.Drawing.Size((S 340), (S 24))
        $script:dlgZaehler.Location = New-Object System.Drawing.Point(((S 580) - (S 48) - (S 340)), (S 6))
        $kopfD.Controls.Add($script:dlgZaehler)
        $kopfD.Controls.Add($t1); $kopfD.Controls.Add($t2); $kopfD.Controls.Add($h1); $kopfD.Controls.Add($h2)
        $dlg.Controls.Add($kopfD)

        $y = (S 6)
        $letzteGruppe = ""
        foreach ($it in $katalog) {
            if ($it.Typ -ne $letzteGruppe) {
                $letzteGruppe = $it.Typ
                $gl = New-Object System.Windows.Forms.Label
                $gl.Text = (GruppeName $it.Typ).ToUpper()
                $gl.Font = Schrift $schrift 8.5 $fBold; $gl.ForeColor = $cText2; $gl.BackColor = $cKarte
                $gl.AutoSize = $true; $gl.Location = New-Object System.Drawing.Point((S 8), ($y + (S 10)))
                $scroll.Controls.Add($gl)
                # Schalter: Skala dieses Graphen fest oder dynamisch
                $sk = New-Object KartePanel
                $sk.Fuell = $cSegment; $sk.Rand = $cSegment; $sk.Hintergrund = $cKarte; $sk.Radius = (S 8)
                $sk.Size = New-Object System.Drawing.Size((S 236), (S 26)); $sk.Location = New-Object System.Drawing.Point(($xG + (S 36) - (S 236)), ($y + (S 5)))
                $cur = $script:skala[$it.Typ]; if ($cur -ne "dynamisch" -and $cur -ne "robust") { $cur = "fest" }
                $qi = 0
                $modi = @(@("fest", "fest", 56), @("dynamisch", "dynamisch", 84), @("robust", "ohne Spitzen", 92))
                $qx = 4
                foreach ($mdDef in $modi) {
                    $md = $mdDef[0]
                    $pq = New-Object PillButton
                    $pq.Text = $mdDef[1]
                    $pq.Tag = $it.Typ + "|" + $md
                    $pq.Size = New-Object System.Drawing.Size((S $mdDef[2]), (S 20))
                    $pq.Location = New-Object System.Drawing.Point((S $qx), (S 3))
                    $qx += $mdDef[2]
                    $pq.Font = Schrift $schrift 8.5 $fReg
                    $pq.Hintergrund = $cSegment; $pq.FarbeAktiv = $cSegAktiv; $pq.FarbeHover = $cSegment
                    $pq.FarbeText = $cText2; $pq.FarbeTextAktiv = $cText; $pq.Radius = (S 6)
                    $pq.Aktiv = ($md -eq $cur)
                    $pq.Add_Click({
                        param($s, $e)
                        $teile = ([string]$s.Tag).Split('|')
                        $script:skala[$teile[0]] = $teile[1]
                        foreach ($q in $s.Parent.Controls) { $q.Aktiv = ((([string]$q.Tag).Split('|'))[1] -eq $teile[1]); $q.Invalidate() }
                        EinstellungenSpeichern
                        $script:achsenCache = @{}; $script:achsenErzwingen = $true
                        if ($form.Visible) { Aktualisieren }
                    })
                    $sk.Controls.Add($pq)
                    $qi++
                }
                $skl = New-Object System.Windows.Forms.Label
                $skl.Text = "Skala"; $skl.Font = Schrift $schrift 8.5 $fReg; $skl.ForeColor = $cText2; $skl.BackColor = $cKarte
                $skl.AutoSize = $true; $skl.Location = New-Object System.Drawing.Point(($xG + (S 36) - (S 236) - (S 38)), ($y + (S 10)))
                $scroll.Controls.Add($skl)
                $scroll.Controls.Add($sk)
                $y += (S 34)
            }
            $nl = New-Object System.Windows.Forms.Label
            $nl.Text = $it.Anzeigename; $nl.ForeColor = $cText; $nl.BackColor = $cKarte
            $nl.Location = New-Object System.Drawing.Point((S 8), ($y + (S 3))); $nl.Size = New-Object System.Drawing.Size(($xK - (S 20)), (S 24))
            $scroll.Controls.Add($nl)
            foreach ($art in @("K", "G")) {
                $cb = New-Object System.Windows.Forms.CheckBox
                $cb.Size = New-Object System.Drawing.Size((S 22), (S 22))
                $cb.Location = New-Object System.Drawing.Point($(if ($art -eq "K") { $xK + (S 10) } else { $xG + (S 10) }), ($y + (S 3)))
                $cb.BackColor = $cKarte
                $cb.Checked = if ($art -eq "K") { $kachelSet.ContainsKey($it.Key) } else { $graphSet.ContainsKey($it.Key) }
                $cb.Tag = "$art|" + $it.Key
                $cb.Add_CheckedChanged({
                    param($s, $e)
                    if ($script:dlgSperre) { return }
                    $t = [string]$s.Tag
                    $kk = $t.Substring(2)
                    if ($t.Substring(0, 1) -eq "K") {
                        if (-not (KachelSetzen $kk $s.Checked)) {
                            # Obergrenze erreicht: Haken wieder entfernen und Hinweis zeigen
                            $script:dlgSperre = $true; $s.Checked = $false; $script:dlgSperre = $false
                            $script:dlgZaehler.ForeColor = $cOrange
                            $script:dlgZaehler.Text = "Ansicht B: max. $(KachelGrenze) Kacheln, erst eine abwählen"
                            return
                        }
                        $script:dlgZaehler.ForeColor = $cText2
                        $script:dlgZaehler.Text = KachelZaehlerText
                    } else { GraphSetzen $kk $s.Checked }
                })
                $scroll.Controls.Add($cb)
            }
            $y += (S 30)
        }
        [void]$dlg.ShowDialog($form)
        $dlg.Dispose()
    } while ($script:dlgNeu)
}

# ---------- Bedienung ----------
# Mausrad / Doppelklick im Einzel-Diagramm (Ansicht A); die gestapelten Diagramme (B) bekommen das in ChartFuer
$chart.Add_MouseEnter({ param($s, $e) $s.Focus() })
$chart.Add_MouseWheel({ param($s, $e) RadZoom $s $e })
$chart.Add_DoubleClick({ ZoomZuruecksetzen })
$chart.Add_Resize({ param($s, $e) try { InnerPlotSetzen $s } catch {} })
HoverInstallieren $chart
$knopf.Add_Click({ ZoomZuruecksetzen })
$knopfAuswahl.Add_Click({ AuswahlOeffnen })
foreach ($pb in $pillen) {
    $pb.Add_Click({
        param($sender, $e)
        $script:bereichIdx = [int]$sender.Tag
        foreach ($p in $pillen) { $p.Aktiv = ([int]$p.Tag -eq $script:bereichIdx); $p.Invalidate() }
        ZoomZuruecksetzen
        if ($form.Visible) { Aktualisieren }
    })
}

$timer = New-Object System.Windows.Forms.Timer
$timer.Interval = 1000
$timer.Add_Tick({ Aktualisieren })
$form.Add_HandleCreated({ [Sys]::Dunkel($form.Handle, $dunkel) })
$form.Add_Shown({
    $form.Cursor = [System.Windows.Forms.Cursors]::WaitCursor
    try { VerlaufLaden $graphSet } catch {}
    try { AnsichtSetzen $script:ansicht } catch {}
    $form.Cursor = [System.Windows.Forms.Cursors]::Default
    KopfPositionieren
    Aktualisieren
    $timer.Start()
})
$form.Add_FormClosed({ $timer.Stop(); $pc.Close() })

# Start maximiert (ganzer Bildschirm); F11 schaltet echtes Vollbild ohne Fensterrahmen um, Esc beendet es
$script:vollbild = $false
function VollbildUmschalten {
    if (-not $script:vollbild) {
        $form.WindowState = [System.Windows.Forms.FormWindowState]::Normal
        $form.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::None
        $form.WindowState = [System.Windows.Forms.FormWindowState]::Maximized
        $script:vollbild = $true
    } else {
        $form.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::Sizable
        $form.WindowState = [System.Windows.Forms.FormWindowState]::Maximized
        $script:vollbild = $false
    }
}
$form.KeyPreview = $true
$form.Add_KeyDown({
    param($s, $e)
    if ($e.KeyCode -eq [System.Windows.Forms.Keys]::F11) { VollbildUmschalten; $e.Handled = $true }
    elseif ($e.KeyCode -eq [System.Windows.Forms.Keys]::Escape -and $script:vollbild) { VollbildUmschalten; $e.Handled = $true }
})
$form.WindowState = [System.Windows.Forms.FormWindowState]::Maximized
$form.Add_Resize({ $script:achsenErzwingen = $true; if ($script:ansicht -eq "B") { KachelnAbgleichen }; KachelnLayout })
[void]$form.ShowDialog()

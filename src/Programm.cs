using System;
using System.IO;
using System.Reflection;
using System.Text;
using System.Threading;
using System.Windows.Forms;
using System.Management.Automation;
using System.Management.Automation.Runspaces;

// Startprogramm: fuehrt das eingebettete PowerShell-Skript (die eigentliche Anzeige) in einer eigenen
// PowerShell-Umgebung aus. Die Klassen fuer das Aussehen (KartePanel, PillButton, ...) stecken in dieser Exe.
public static class Programm
{
    [STAThread]
    public static int Main(string[] args)
    {
        Sys.Scharf();
        Assembly ich = Assembly.GetExecutingAssembly();
        string exe = ich.Location;
        string skript;
        using (Stream s = ich.GetManifestResourceStream("CpuAnzeige.ps1"))
        using (StreamReader r = new StreamReader(s, Encoding.UTF8))
        {
            skript = r.ReadToEnd();
        }
        try
        {
            Runspace rs = RunspaceFactory.CreateRunspace();
            rs.ApartmentState = ApartmentState.STA;
            rs.ThreadOptions = PSThreadOptions.UseCurrentThread;
            rs.Open();
            rs.SessionStateProxy.SetVariable("ExePfad", exe);
            using (PowerShell ps = PowerShell.Create())
            {
                ps.Runspace = rs;
                ps.AddScript(skript);
                ps.Invoke();
            }
            rs.Close();
            return 0;
        }
        catch (Exception ex)
        {
            MessageBox.Show("Die CPU-Anzeige konnte nicht gestartet werden:\n\n" + ex.Message, "CPU-Anzeige", MessageBoxButtons.OK, MessageBoxIcon.Error);
            return 1;
        }
    }
}

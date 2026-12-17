// Lair Watch - Play: a tiny launcher that carries the game's icon and runs the
// embedded LairWatch-Update.ps1 (the readable source sits next to this exe).
using System;
using System.Diagnostics;
using System.IO;
using System.Reflection;

static class LairWatchPlay {
    // Bootstrapper version. Bump ONLY when this launcher itself changes (rare);
    // the signed updater-manifest.json's exeVersion must match the shipped exe.
    const int ExeVersion = 1;

    static int Main() {
        var asm = Assembly.GetExecutingAssembly();
        string ps;
        using (var s = asm.GetManifestResourceStream("update.ps1"))
        using (var r = new StreamReader(s)) ps = r.ReadToEnd();
        string tmp = Path.Combine(Path.GetTempPath(), "LairWatch-Update-" + Guid.NewGuid().ToString("N") + ".ps1");
        File.WriteAllText(tmp, ps);
        try {
            var psi = new ProcessStartInfo("powershell.exe",
                "-NoProfile -ExecutionPolicy Bypass -File \"" + tmp + "\"") { UseShellExecute = false };
            psi.EnvironmentVariables["LW_SELF"] = asm.Location;
            psi.EnvironmentVariables["LW_EXEVER"] = ExeVersion.ToString();
            var p = Process.Start(psi);
            p.WaitForExit();
            return p.ExitCode;
        } catch (Exception e) {
            Console.Error.WriteLine(e.Message);
            return 1;
        } finally {
            try { File.Delete(tmp); } catch {}
        }
    }
}

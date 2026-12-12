using System.Diagnostics;

namespace PhoneBox.Agent;

/// <summary>
/// Starts something as the signed-in user with normal rights, for an agent that runs as administrator: whatever the
/// Windows shell (explorer.exe, which is not elevated) is asked to open is not elevated either. Arguments and the working
/// folder travel in a temporary .lnk, an address in a temporary .url.
/// </summary>
internal static class AsUser
{
    /// <summary>False when it cannot be started this way (a program name that is nowhere on PATH); the caller decides what then.</summary>
    public static bool Start(ProcessStartInfo psi)
    {
        var target = psi.FileName.Trim().Trim('"');
        if (target.StartsWith("shell:", StringComparison.OrdinalIgnoreCase)) return Open(target);

        var dir = Path.Combine(Path.GetTempPath(), "PhoneBox-side");
        Directory.CreateDirectory(dir);
        var name = Math.Abs(HashCode.Combine(target, psi.Arguments, psi.WorkingDirectory)).ToString("x");

        // "https://...", "spotify:..." (a drive letter is one character before the colon)
        if (target.IndexOf(':') > 1)
        {
            var url = Path.Combine(dir, name + ".url");
            File.WriteAllText(url, "[InternetShortcut]\r\nURL=" + target.Replace("\r", "").Replace("\n", "") + "\r\n");
            return Open(url);
        }

        if (Resolve(target, psi.WorkingDirectory) is not { } path) return false;
        var lnk = Path.Combine(dir, name + ".lnk");
        var shell = Type.GetTypeFromProgID("WScript.Shell") ?? throw new InvalidOperationException("WScript.Shell is missing");
        dynamic wsh = Activator.CreateInstance(shell)!;
        dynamic link = wsh.CreateShortcut(lnk);
        link.TargetPath = path;
        link.Arguments = psi.Arguments ?? "";
        link.WorkingDirectory = !string.IsNullOrEmpty(psi.WorkingDirectory) ? psi.WorkingDirectory : Path.GetDirectoryName(path) ?? "";
        link.Save();
        return Open(lnk);
    }

    public static bool Open(string what)
    {
        var explorer = new ProcessStartInfo(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Windows), "explorer.exe")) { UseShellExecute = false };
        explorer.ArgumentList.Add(what);
        Process.Start(explorer)?.Dispose();
        return true;
    }

    private static string? Resolve(string target, string? cwd)
    {
        if (Path.IsPathRooted(target)) return File.Exists(target) || Directory.Exists(target) ? Path.GetFullPath(target) : null;
        var folders = new[] { cwd, Environment.SystemDirectory }.Concat((Environment.GetEnvironmentVariable("PATH") ?? "").Split(';'));
        foreach (var folder in folders.Where(f => !string.IsNullOrWhiteSpace(f)))
            foreach (var ext in new[] { "", ".exe", ".cmd", ".bat" })
            {
                var candidate = Path.Combine(folder!.Trim('"'), target + ext);
                if (File.Exists(candidate)) return candidate;
            }
        return null;
    }
}

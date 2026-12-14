#if WINDOWS
using System.Diagnostics;

namespace PhoneBox.Agent;

/// <summary>Brings to the front the window a banner on the panel came from.</summary>
internal static class SessionWindow
{
    /// <summary>
    /// The first window up the session's process tree (its terminal, editor or desktop app), else the window of
    /// <paramref name="app"/> (a process name) or of the tool's usual programs. False when there is none.
    /// </summary>
    public static bool Focus(int? pid, string? tool, string? app)
    {
        for (var (depth, at) = (0, pid); depth < 12 && at is > 0; depth++, at = ProcessMonitor.ParentPid(at.Value))
        {
            string name;
            nint window;
            try
            {
                using var process = Process.GetProcessById(at.Value);
                (name, window) = (process.ProcessName, process.MainWindowHandle);
            }
            catch (Exception e) when (e is ArgumentException or InvalidOperationException) { break; }
            if (name.Equals("explorer", StringComparison.OrdinalIgnoreCase)) break; // the desktop, not the session's window
            if (window != 0) return WindowsDeckNative.FocusWindow(window);
        }
        foreach (var name in app is { Length: > 0 and <= 64 } ? [app] : Apps(tool))
            if (WindowsDeckNative.Focus(name)) return true;
        return false;
    }

    private static string[] Apps(string? tool) => tool switch
    {
        "claude" => ["claude", "WindowsTerminal"],
        "codex" => ["ChatGPT", "Codex", "WindowsTerminal"],
        "cursor" => ["Cursor"],
        "antigravity" => ["Antigravity", "WindowsTerminal"],
        "grok" => ["Grok", "WindowsTerminal"],
        "opencode" => ["OpenCode", "WindowsTerminal"],
        _ => [],
    };
}
#endif

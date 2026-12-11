#nullable enable
using System.Drawing;
using System.Runtime.InteropServices;
using System.Text;

namespace PhoneBox.Agent.Panel;

/// <summary>
/// Picture-in-picture video windows (Opera, Chrome, Edge, Firefox) shown on the touch monitor. The panel puts itself on top
/// of everything every tick, which would cover them, so right after that this lifts them above it. A window is moved to the
/// touch monitor once, when it is first seen; if it is dragged away afterwards, it stays where it was put.
/// </summary>
internal sealed class PipWindows
{
    [StructLayout(LayoutKind.Sequential)] private struct Rc { public int L, T, R, B; }
    private delegate bool EnumProc(IntPtr h, IntPtr l);
    [DllImport("user32.dll")] private static extern bool EnumWindows(EnumProc cb, IntPtr l);
    [DllImport("user32.dll")] private static extern bool IsWindowVisible(IntPtr h);
    [DllImport("user32.dll")] private static extern bool IsWindow(IntPtr h);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] private static extern int GetWindowText(IntPtr h, StringBuilder s, int n);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] private static extern int GetClassName(IntPtr h, StringBuilder s, int n);
    [DllImport("user32.dll")] private static extern int GetWindowLong(IntPtr h, int i);
    [DllImport("user32.dll")] private static extern bool GetWindowRect(IntPtr h, out Rc r);
    [DllImport("user32.dll")] private static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int w, int hh, uint flags);

    private readonly HashSet<IntPtr> _seen = [];
    private readonly StringBuilder _text = new(256), _cls = new(128);

    /// <summary>Call after the panel has put itself on top. <paramref name="touch"/> is the touch monitor's area.</summary>
    public void Keep(Rectangle touch)
    {
        _seen.RemoveWhere(h => !IsWindow(h));
        EnumWindows((h, _) =>
        {
            if (!IsWindowVisible(h) || (GetWindowLong(h, -20) & 0x8) == 0) return true; // only visible, always-on-top windows
            _text.Clear(); _cls.Clear();
            GetClassName(h, _cls, 128);
            var cls = _cls.ToString();
            if (cls != "Chrome_WidgetWin_1" && cls != "MozillaWindowClass") return true;
            GetWindowText(h, _text, 256);
            var title = _text.ToString();
            if (!title.Contains("picture in picture", StringComparison.OrdinalIgnoreCase)
                && !title.Contains("picture-in-picture", StringComparison.OrdinalIgnoreCase)
                && !title.Contains("imagen sobre imagen", StringComparison.OrdinalIgnoreCase)
                && !title.Contains("imagen en imagen", StringComparison.OrdinalIgnoreCase)) return true;
            if (!GetWindowRect(h, out var r)) return true;
            int w = r.R - r.L, hh = r.B - r.T;
            if (_seen.Add(h) && !touch.Contains(r.L + w / 2, r.T + hh / 2))
            {
                // first time seen elsewhere: to the bottom right of the touch monitor
                var x = Math.Max(touch.Left, touch.Right - w - 10);
                var y = Math.Max(touch.Top, touch.Bottom - hh - 10);
                SetWindowPos(h, new IntPtr(-1), x, y, 0, 0, 0x1 | 0x10);
            }
            else if (touch.Contains(r.L + w / 2, r.T + hh / 2))
                SetWindowPos(h, new IntPtr(-1), 0, 0, 0, 0, 0x1 | 0x2 | 0x10); // above the panel, same spot, not activated
            return true;
        }, IntPtr.Zero);
    }
}

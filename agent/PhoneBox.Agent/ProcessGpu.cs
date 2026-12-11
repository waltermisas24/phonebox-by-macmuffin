#if WINDOWS
using System.Runtime.InteropServices;
using System.Text.RegularExpressions;

namespace PhoneBox.Agent;

/// <summary>
/// GPU use per process, from the "GPU Engine" performance counters that Task Manager reads. For each process the busiest
/// engine type (3D, Copy, Video…) counts, which is the figure Task Manager shows. Reads nothing without a GPU or when the
/// counters are missing: the result is then simply empty.
/// </summary>
internal sealed partial class ProcessGpu
{
    private const uint PdhFmtDouble = 0x200;
    private const uint PdhMoreData = 0x800007D2;

    [DllImport("pdh.dll", CharSet = CharSet.Unicode)] private static extern uint PdhOpenQuery(string? source, IntPtr user, out IntPtr query);
    [DllImport("pdh.dll", CharSet = CharSet.Unicode)] private static extern uint PdhAddEnglishCounter(IntPtr query, string path, IntPtr user, out IntPtr counter);
    [DllImport("pdh.dll")] private static extern uint PdhCollectQueryData(IntPtr query);
    [DllImport("pdh.dll", CharSet = CharSet.Unicode)] private static extern uint PdhGetFormattedCounterArray(IntPtr counter, uint format, ref uint bufferSize, out uint itemCount, IntPtr buffer);

    [StructLayout(LayoutKind.Sequential)]
    private struct Item { public IntPtr Name; public uint Status; public double Value; }

    [GeneratedRegex(@"^pid_(\d+)_.*engtype_(.+)$", RegexOptions.IgnoreCase)]
    private static partial Regex InstanceName();

    private IntPtr _query, _counter;
    private bool _failed;

    /// <summary>Percent of GPU time per PID. Empty on the first call (the counters need two readings) and without a GPU.</summary>
    public Dictionary<int, double> Sample()
    {
        var result = new Dictionary<int, double>();
        if (_failed) return result;
        try
        {
            if (_query == IntPtr.Zero)
            {
                if (PdhOpenQuery(null, IntPtr.Zero, out _query) != 0 || PdhAddEnglishCounter(_query, @"\GPU Engine(*)\Utilization Percentage", IntPtr.Zero, out _counter) != 0)
                { _failed = true; return result; }
            }
            if (PdhCollectQueryData(_query) != 0) return result;
            uint size = 0;
            if (PdhGetFormattedCounterArray(_counter, PdhFmtDouble, ref size, out var count, IntPtr.Zero) != PdhMoreData || size == 0) return result;
            var buf = Marshal.AllocHGlobal((int)size);
            try
            {
                if (PdhGetFormattedCounterArray(_counter, PdhFmtDouble, ref size, out count, buf) != 0) return result;
                var perEngine = new Dictionary<(int Pid, string Type), double>();
                var step = Marshal.SizeOf<Item>();
                for (var i = 0; i < count; i++)
                {
                    var it = Marshal.PtrToStructure<Item>(buf + i * step);
                    if (it.Status > 1 || it.Name == IntPtr.Zero) continue; // 0 = valid, 1 = new data
                    var m = InstanceName().Match(Marshal.PtrToStringUni(it.Name) ?? "");
                    if (!m.Success || !int.TryParse(m.Groups[1].Value, out var pid)) continue;
                    var key = (pid, m.Groups[2].Value);
                    perEngine[key] = perEngine.GetValueOrDefault(key) + it.Value;
                }
                foreach (var ((pid, _), v) in perEngine)
                    result[pid] = Math.Max(result.GetValueOrDefault(pid), Math.Min(100, v));
            }
            finally { Marshal.FreeHGlobal(buf); }
        }
        catch { _failed = true; }
        return result;
    }
}
#endif

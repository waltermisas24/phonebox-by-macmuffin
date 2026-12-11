#if WINDOWS
using Microsoft.Diagnostics.Tracing;
using Microsoft.Diagnostics.Tracing.Parsers;
using Microsoft.Diagnostics.Tracing.Session;

namespace PhoneBox.Agent;

/// <summary>
/// Network traffic per process (bytes sent and received over TCP and UDP), from a Windows kernel trace session, the same
/// source Task Manager uses. Windows only lets administrators open that session, so without them <see cref="Available"/>
/// stays false and the Processes page says so.
/// </summary>
internal sealed class ProcessNet : IDisposable
{
    private const string SessionName = "PhoneBoxNetwork";
    private readonly object _gate = new();
    private Dictionary<int, long> _bytes = [];
    private TraceEventSession? _session;
    private bool _tried;

    public bool Available { get; private set; }
    public string? Error { get; private set; }

    /// <summary>Opens the trace session the first time; later calls do nothing.</summary>
    public void Start()
    {
        if (_tried) return;
        _tried = true;
        try
        {
            // a session left behind by an agent that was killed would block a new one with the same name
            try { TraceEventSession.GetActiveSession(SessionName)?.Stop(); } catch { }
            _session = new TraceEventSession(SessionName) { StopOnDispose = true };
            _session.EnableKernelProvider(KernelTraceEventParser.Keywords.NetworkTCPIP);
            var k = _session.Source.Kernel;
            k.TcpIpSend += e => Add(e.ProcessID, e.size);
            k.TcpIpRecv += e => Add(e.ProcessID, e.size);
            k.UdpIpSend += e => Add(e.ProcessID, e.size);
            k.UdpIpRecv += e => Add(e.ProcessID, e.size);
            k.TcpIpSendIPV6 += e => Add(e.ProcessID, e.size);
            k.TcpIpRecvIPV6 += e => Add(e.ProcessID, e.size);
            k.UdpIpSendIPV6 += e => Add(e.ProcessID, e.size);
            k.UdpIpRecvIPV6 += e => Add(e.ProcessID, e.size);
            var source = _session.Source;
            _ = Task.Run(() => { try { source.Process(); } catch { } });
            Available = true;
        }
        catch (Exception ex)
        {
            Error = ex.Message;
            Available = false;
            try { _session?.Dispose(); } catch { }
            _session = null;
        }
    }

    private void Add(int pid, int size)
    {
        if (size <= 0) return;
        lock (_gate) _bytes[pid] = _bytes.GetValueOrDefault(pid) + size;
    }

    /// <summary>Bytes per PID since the last call.</summary>
    public Dictionary<int, long> Drain()
    {
        lock (_gate)
        {
            var d = _bytes;
            _bytes = [];
            return d;
        }
    }

    public void Dispose()
    {
        try { _session?.Dispose(); } catch { }
        _session = null;
    }
}
#endif

using Microsoft.Web.WebView2.Core;
using Microsoft.Web.WebView2.WinForms;

namespace PhoneBoxPanel;

/// <summary>
/// PhoneBoxPanel.exe --url http://127.0.0.1:8766/panel/?device=monitor --monitor 1
/// Abre la pagina a pantalla completa en ese monitor (mismo orden que Screen.AllScreens; --x --y --w --h dan un rectangulo a mano). La ventana nunca se activa: ni con el
/// raton ni con un toque, asi que lo que este en primer plano (un juego) no pierde el foco.
/// </summary>
internal static class Program
{
    [STAThread]
    private static int Main(string[] args)
    {
        string? url = null;
        int x = 0, y = 0, w = 1024, h = 640, monitor = -1;
        for (var i = 0; i + 1 < args.Length; i += 2)
        {
            switch (args[i])
            {
                case "--url": url = args[i + 1]; break;
                case "--monitor": monitor = int.Parse(args[i + 1]); break;
                case "--x": x = int.Parse(args[i + 1]); break;
                case "--y": y = int.Parse(args[i + 1]); break;
                case "--w": w = int.Parse(args[i + 1]); break;
                case "--h": h = int.Parse(args[i + 1]); break;
            }
        }
        if (url is null || !Uri.TryCreate(url, UriKind.Absolute, out var uri) || uri.Host is not ("127.0.0.1" or "localhost"))
        {
            MessageBox.Show("Uso: PhoneBoxPanel.exe --url http://127.0.0.1:PUERTO/panel/ --x X --y Y --w ANCHO --h ALTO", "PhoneBox panel");
            return 2;
        }

        ApplicationConfiguration.Initialize();
        var screens = Screen.AllScreens;
        if (monitor >= 0)
        {
            if (monitor >= screens.Length) { Console.Error.WriteLine($"El monitor {monitor} no esta conectado"); return 3; }
            var b = screens[monitor].Bounds; // pixeles reales: la app es PerMonitorV2
            (x, y, w, h) = (b.X, b.Y, b.Width, b.Height);
        }
        Application.Run(new PanelForm(uri.ToString(), new Rectangle(x, y, w, h)));
        return 0;
    }
}

internal sealed class PanelForm : Form
{
    private const int WS_EX_TOOLWINDOW = 0x00000080;
    private const int WS_EX_NOACTIVATE = 0x08000000;
    private const int WM_MOUSEACTIVATE = 0x0021;
    private const int WM_POINTERACTIVATE = 0x0247;
    private const int MA_NOACTIVATE = 3;
    private const int PA_NOACTIVATE = 3;

    private readonly string _url;
    private readonly WebView2 _web = new() { Dock = DockStyle.Fill };

    public PanelForm(string url, Rectangle bounds)
    {
        _url = url;
        Text = "PhoneBox panel";
        FormBorderStyle = FormBorderStyle.None;
        StartPosition = FormStartPosition.Manual;
        Bounds = bounds;
        ShowInTaskbar = false;
        TopMost = true;
        BackColor = Color.Black;
        Controls.Add(_web);
        Load += async (_, _) => await StartAsync();
    }

    // aparece sin tomar el foco
    protected override bool ShowWithoutActivation => true;

    protected override CreateParams CreateParams
    {
        get
        {
            var cp = base.CreateParams;
            cp.ExStyle |= WS_EX_NOACTIVATE | WS_EX_TOOLWINDOW; // fuera de Alt+Tab y de la barra de tareas
            return cp;
        }
    }

    protected override void WndProc(ref Message m)
    {
        // un clic o un toque no activan la ventana
        if (m.Msg == WM_MOUSEACTIVATE) { m.Result = MA_NOACTIVATE; return; }
        if (m.Msg == WM_POINTERACTIVATE) { m.Result = PA_NOACTIVATE; return; }
        base.WndProc(ref m);
    }

    private async Task StartAsync()
    {
        var data = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "PhoneBox", "panel-host-data");
        var env = await CoreWebView2Environment.CreateAsync(null, data, new CoreWebView2EnvironmentOptions("--disable-features=Translate --overscroll-history-navigation=0"));
        await _web.EnsureCoreWebView2Async(env);
        var s = _web.CoreWebView2.Settings;
        s.AreDefaultContextMenusEnabled = false;
        s.AreDevToolsEnabled = false;
        s.AreBrowserAcceleratorKeysEnabled = false;
        s.IsZoomControlEnabled = false;
        s.IsPinchZoomEnabled = false;
        s.IsSwipeNavigationEnabled = false;
        s.IsStatusBarEnabled = false;
        s.IsGeneralAutofillEnabled = false;
        s.IsPasswordAutosaveEnabled = false;
        // PhoneBox puede tardar en responder (arranque de Windows): se reintenta hasta que cargue
        _web.CoreWebView2.NavigationCompleted += async (_, e) =>
        {
            if (e.IsSuccess) return;
            await Task.Delay(2000);
            if (!IsDisposed) _web.CoreWebView2.Navigate(_url);
        };
        _web.CoreWebView2.ProcessFailed += (_, _) => Application.Exit();
        _web.CoreWebView2.Navigate(_url);
    }
}

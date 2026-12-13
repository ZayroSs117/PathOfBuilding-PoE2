using System.Text.Json;
using System.Text.RegularExpressions;
using Microsoft.Web.WebView2.Core;
using Microsoft.Web.WebView2.WinForms;

namespace GuideReader;

// Each PoB session owns one app window and a pair of request/result files.
// The web view has its own data directory and no access to the user's browser.
internal sealed class GuideReaderForm : Form
{
    private readonly WebView2 webView = new() { Dock = DockStyle.Fill };
    private readonly System.Windows.Forms.Timer timer = new() { Interval = 400 };
    private readonly List<JsonElement> variants = [];
    private readonly PassiveExport export = new();
    private readonly GemIcons icons = new();
    private readonly string channel;
    private readonly string script;
    private string? requestedUrl;
    private bool pageReady;
    private bool reading;
    private bool failed;
    private long lastActivity = Environment.TickCount64;
    private string? previousSample;

    [STAThread]
    private static void Main(string[] args)
    {
        if (args.Length != 1 || !Regex.IsMatch(args[0], "^[a-f0-9]{40}$")) return;
        var channel = Path.Combine(AppContext.BaseDirectory, args[0]);
        if (!File.Exists(channel + ".request")) return;
        ApplicationConfiguration.Initialize();
        Application.Run(new GuideReaderForm(channel));
    }

    private GuideReaderForm(string channel)
    {
        this.channel = channel;
        using var stream = typeof(GuideReaderForm).Assembly.GetManifestResourceStream("GuideReader.ReadGuide.js")!;
        using var reader = new StreamReader(stream);
        script = reader.ReadToEnd();
        Text = "PoB 2 · Lecture du guide Mobalytics";
        Width = 1280;
        Height = 820;
        WindowState = FormWindowState.Minimized;
        Controls.Add(webView);
        timer.Tick += CheckRequest;
    }

    protected override bool ShowWithoutActivation => true;

    protected override async void OnLoad(EventArgs e)
    {
        base.OnLoad(e);
        try
        {
            var profile = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
                "Path of Building (PoE2)", "GuideReader");
            var environment = await CoreWebView2Environment.CreateAsync(userDataFolder: profile);
            await webView.EnsureCoreWebView2Async(environment);
            var core = webView.CoreWebView2;
            core.Settings.IsWebMessageEnabled = false;
            core.Settings.AreHostObjectsAllowed = false;
            core.Settings.IsPasswordAutosaveEnabled = false;
            core.Settings.IsGeneralAutofillEnabled = false;
            core.IsMuted = true;
            core.PermissionRequested += (_, ev) => ev.State = CoreWebView2PermissionState.Deny;
            core.NewWindowRequested += (_, ev) => ev.Handled = true;
            core.DownloadStarting += export.OnDownload;
            core.WebResourceResponseReceived += icons.OnResponse;
            core.NavigationStarting += (_, ev) => ev.Cancel = !IsGuide(ev.Uri);
            core.DOMContentLoaded += (_, _) => pageReady = true;
            timer.Start();
        }
        catch (Exception)
        {
            if (!IsDisposed) Fail("webview");
        }
    }

    private static bool IsGuide(string url) =>
        Uri.TryCreate(url, UriKind.Absolute, out var uri)
        && uri.Scheme == "https" && uri.Host == "mobalytics.gg" && uri.IsDefaultPort
        && Regex.IsMatch(uri.AbsolutePath, "^/poe-2/builds/[a-zA-Z0-9_-]+/?$");

    private async void CheckRequest(object? sender, EventArgs e)
    {
        if (reading) return;
        reading = true;
        try
        {
            if (File.Exists(channel + ".stop") || Environment.TickCount64 - lastActivity > 240_000)
            {
                Close();
                return;
            }
            if (requestedUrl is null)
            {
                if (!File.Exists(channel + ".request")) return;
                var url = File.ReadAllText(channel + ".request").Trim();
                File.Delete(channel + ".request");
                if (!IsGuide(url))
                {
                    Fail("url");
                    return;
                }
                requestedUrl = url;
                variants.Clear();
                icons.Start();
                previousSample = null;
                lastActivity = Environment.TickCount64;
                pageReady = false;
                webView.CoreWebView2.Navigate(url);
                return;
            }

            var elapsed = Environment.TickCount64 - lastActivity;
            if (elapsed > 30_000)
            {
                Fail("timeout");
                return;
            }
            if (!pageReady || elapsed < 1_500 || !IsGuide(webView.Source.AbsoluteUri)) return;
            if (webView.Source.GetLeftPart(UriPartial.Path).TrimEnd('/') != requestedUrl.TrimEnd('/'))
            {
                Fail("url");
                return;
            }
            var sample = await webView.ExecuteScriptAsync($"{script}({variants.Count})");
            if (IsDisposed || sample == "null") return;
            // Wait for a second matching render to avoid picking up rows from the preceding tab.
            if (sample != previousSample)
            {
                previousSample = sample;
                return;
            }
            var result = JsonSerializer.Deserialize<JsonElement>(sample);
            var count = result.GetProperty("count").GetInt32();
            if (count < 1 || count > 32 || sample.Length > 65_536)
            {
                Fail("format");
                return;
            }
            icons.Match(result);
            variants.Add(result.GetProperty("variant"));
            previousSample = null;
            if (variants.Count < count) return;
            var trees = await export.ReadAsync(webView.CoreWebView2, script, requestedUrl, result, variants);
            if (IsDisposed) return;
            icons.Save();
            WriteResult(new {
                url = requestedUrl,
                passives = trees?.Passives,
                ascendancies = trees?.Ascendancies,
                ascendancyWeaponSets = trees?.AscendancyWeaponSets,
                title = result.TryGetProperty("title", out var title) ? title.GetString() : null,
                author = result.TryGetProperty("author", out var author) ? author.GetString() : null,
                updated = result.TryGetProperty("updated", out var updated) ? updated.GetString() : null,
                variants
            });
            requestedUrl = null;
            lastActivity = Environment.TickCount64;
        }
        catch (Exception)
        {
            if (!IsDisposed) Fail("reader");
        }
        finally
        {
            reading = false;
        }
    }

    private void Fail(string error)
    {
        failed = true;
        WriteResult(new { error });
        Close();
    }

    private void WriteResult(object result)
    {
        try
        {
            File.WriteAllText(channel + ".tmp", JsonSerializer.Serialize(result));
            File.Move(channel + ".tmp", channel + ".result", true);
        }
        catch (IOException)
        {
            // If PoB closed concurrently, there is no consumer left. Otherwise it will time out.
        }
    }

    protected override void OnFormClosed(FormClosedEventArgs e)
    {
        timer.Dispose();
        export.Cancel();
        if (File.Exists(channel + ".stop"))
        {
            File.Delete(channel + ".stop");
            File.Delete(channel + ".result");
        }
        else if (!failed)
        {
            WriteResult(new { error = "closed" });
        }
        File.Delete(channel + ".request");
        base.OnFormClosed(e);
    }
}

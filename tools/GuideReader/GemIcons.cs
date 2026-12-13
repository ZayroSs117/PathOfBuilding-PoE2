using System.Text.Json;
using System.Text.RegularExpressions;
using System.Windows.Media.Imaging;
using Microsoft.Web.WebView2.Core;

namespace GuideReader;

// Cache only public thumbnails loaded by the guide and referenced by its
// visible gem sockets. Never issue our own requests or read a browser profile.
internal sealed class GemIcons
{
    private const int MaxIcons = 256;
    private const int MaxBytes = 96 * 1024;
    private readonly Dictionary<string, string> sockets = new();
    private readonly Dictionary<string, byte[]> responses = new();
    private int generation;
    private int remaining;

    internal static bool IsSlug(string slug) =>
        Regex.IsMatch(slug, @"\A[a-z0-9][a-z0-9-]{0,95}\z") &&
        !Regex.IsMatch(slug, @"\A(?:con|prn|aux|nul|com\d|lpt\d)\z");

    internal static bool IsThumbnail(string url) =>
        url.Length < 360 && Regex.IsMatch(url,
            @"\Ahttps://cdn\.mobalytics\.gg/(?:cdn-cgi/image/format=auto,width=\d{1,3}(?:,height=\d{1,3})?/)?"+
            @"assets/poe-2/images/game/Art/(?:2DArt/SkillIcons|2DItems/Gems/New/NewSupport)/[a-zA-Z0-9_-]+\.webp\z");

    // Mobalytics renders the same artwork at several sizes in its panels.
    // Normalize only the rendition prefix, keeping the complete game asset path.
    private static string AssetKey(string url) => url[url.IndexOf("/assets/", StringComparison.Ordinal)..];

    public void Start()
    {
        generation++;
        remaining = MaxIcons;
        responses.Clear();
        sockets.Clear();
    }

    public async void OnResponse(object? sender, CoreWebView2WebResourceResponseReceivedEventArgs ev)
    {
        try
        {
            if (remaining <= 0) return;
            var url = ev.Request.Uri;
            if (!IsThumbnail(url) || ev.Response.StatusCode != 200) return;
            var key = AssetKey(url);
            if (responses.ContainsKey(key)) return;
            var headers = ev.Response.Headers;
            if (headers.Contains("Content-Type") && headers.GetHeader("Content-Type") is not ("image/webp" or "image/avif" or "image/png")) return;
            if (headers.Contains("Content-Length") && long.TryParse(headers.GetHeader("Content-Length"), out var size)
                && size is <= 0 or > MaxBytes) return;

            var current = generation;
            remaining--;
            using var stream = await ev.Response.GetContentAsync();
            if (stream is null || current != generation) return;
            // The WebView2 COM stream only supports a zero buffer offset.
            using var buffer = new MemoryStream();
            var chunk = new byte[8192];
            while (true)
            {
                var read = stream.Read(chunk, 0, chunk.Length);
                if (read <= 0) break;
                if (buffer.Length + read > MaxBytes) return;
                buffer.Write(chunk, 0, read);
            }
            var bytes = buffer.ToArray();
            // Cached responses may lack Content-Type. Always check the file signature.
            if (bytes.Length < 16 ||
                !(bytes.AsSpan(4, 8).SequenceEqual("ftypavif"u8) ||
                  bytes.AsSpan(0, 4).SequenceEqual("RIFF"u8) && bytes.AsSpan(8, 4).SequenceEqual("WEBP"u8) ||
                  bytes.AsSpan(0, 8).SequenceEqual((ReadOnlySpan<byte>)[137, 80, 78, 71, 13, 10, 26, 10]))) return;
            responses[key] = bytes;
        }
        catch (Exception)
        {
            // Missing or unavailable response bodies are normal for a browser cache hit.
        }
    }

    public void Match(JsonElement sample)
    {
        if (!sample.TryGetProperty("icons", out var icons) || icons.ValueKind != JsonValueKind.Array) return;
        foreach (var item in icons.EnumerateArray())
        {
            if (sockets.Count >= MaxIcons) break;
            if (item.ValueKind == JsonValueKind.Object &&
                item.TryGetProperty("slug", out var s) && s.ValueKind == JsonValueKind.String &&
                item.TryGetProperty("url", out var u) && u.ValueKind == JsonValueKind.String &&
                IsSlug(s.GetString()!) && IsThumbnail(u.GetString()!))
                sockets[s.GetString()!] = AssetKey(u.GetString()!);
        }
    }

    public void Save()
    {
        generation++;
        remaining = 0;
        var folder = Path.Combine(AppContext.BaseDirectory, "GemIcons");
        foreach (var (slug, url) in sockets)
        {
            if (!responses.TryGetValue(url, out var bytes)) continue;
            var target = Path.Combine(folder, slug + ".png");
            var staging = Path.Combine(folder, $"{Guid.NewGuid():N}.tmp");
            try
            {
                if (Directory.CreateDirectory(folder).Attributes.HasFlag(FileAttributes.ReparsePoint)) return;
                if (File.Exists(target) && File.GetLastWriteTimeUtc(target) > DateTime.UtcNow.AddDays(-1)) continue;
                using var encoded = new MemoryStream(bytes, writable: false);
                var decoder = BitmapDecoder.Create(encoded, BitmapCreateOptions.PreservePixelFormat, BitmapCacheOption.OnDemand);
                if (decoder.Frames.Count != 1) continue;
                var frame = decoder.Frames[0];
                if (frame.PixelWidth is < 16 or > 192 || frame.PixelWidth != frame.PixelHeight) continue;
                var encoder = new PngBitmapEncoder();
                encoder.Frames.Add(BitmapFrame.Create(frame));
                using (var file = File.Open(staging, FileMode.CreateNew, FileAccess.Write)) encoder.Save(file);
                File.Move(staging, target, true);
            }
            catch (Exception)
            {
                // A codec may be missing, or the directory read-only. Keep PoB's fallback.
                try { File.Delete(staging); }
                catch (Exception ex) when (ex is IOException or UnauthorizedAccessException) { }
            }
        }
        responses.Clear();
    }
}

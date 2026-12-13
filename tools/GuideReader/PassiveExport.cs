using System.IO.Compression;
using System.Text.Json;
using Microsoft.Web.WebView2.Core;

namespace GuideReader;

// The public planner groups one .build per variant into a locally generated ZIP.
// Keep the two trees separate. PoB resolves string IDs against its own tree version.
internal sealed class PassiveExport
{
    internal sealed class Trees
    {
        public Dictionary<string, string[]> Passives { get; } = new();
        public Dictionary<string, string[]> Ascendancies { get; } = new();
        public Dictionary<string, Dictionary<string, int>> AscendancyWeaponSets { get; } = new();
    }

    private string? target;
    private CoreWebView2DownloadOperation? download;
    private string? cachedKey;
    private Trees? cached;
    private long checkedAt;

    public void OnDownload(object? sender, CoreWebView2DownloadStartingEventArgs ev)
    {
        var op = ev.DownloadOperation;
        if (target is null || download is not null ||
            !op.Uri.StartsWith("blob:https://mobalytics.gg/", StringComparison.Ordinal) ||
            Path.GetExtension(ev.ResultFilePath) != ".zip" || op.MimeType != "application/zip" ||
            op.TotalBytesToReceive is <= 0 or > 1_048_576)
        {
            ev.Cancel = true;
            return;
        }
        download = op;
        ev.Handled = true;
        ev.ResultFilePath = target;
    }

    public async Task<Trees?> ReadAsync(CoreWebView2 browser, string script,
        string url, JsonElement last, List<JsonElement> variants)
    {
        if (!variants.Any(v => v.TryGetProperty("mainPoints", out _))) return null;

        // "Updated on" has only day precision. Include the visible variants and
        // recheck periodically even if an edit did not change their counters.
        var key = url + last.GetRawText() + JsonSerializer.Serialize(variants);
        if (key == cachedKey && Environment.TickCount64 - checkedAt < 300_000) return cached;
        try
        {
            if (await browser.ExecuteScriptAsync($"{script}(-1)") != "true") return null;
            target = Path.Combine(Path.GetTempPath(), $"PoB2-{Guid.NewGuid():N}.zip");
            for (var i = 0; i < 10; i++)
            {
                await Task.Delay(150);
                if (await browser.ExecuteScriptAsync($"{script}(-2)") == "true") break;
            }
            for (var i = 0; i < 15; i++)
            {
                await Task.Delay(150);
                if (download?.State == CoreWebView2DownloadState.Interrupted) return null;
                if (download?.State != CoreWebView2DownloadState.Completed) continue;
                using var file = new FileStream(target, FileMode.Open, FileAccess.Read, FileShare.Read,
                    4096, FileOptions.DeleteOnClose);
                var result = Extract(file, variants);
                if (result.Passives.Count == variants.Count && result.Ascendancies.Count == variants.Count)
                {
                    cached = result;
                    cachedKey = key;
                    checkedAt = Environment.TickCount64;
                }
                return result;
            }
        }
        catch (Exception)
        {
            // A missing, changed or blocked planner export must not discard gems.
        }
        finally
        {
            Cancel();
        }
        return null;
    }

    public void Cancel()
    {
        try
        {
            if (download?.State == CoreWebView2DownloadState.InProgress) download.Cancel();
            if (target is not null) File.Delete(target);
        }
        catch (Exception) { /* Browser shutdown may have disposed the operation. */ }
        target = null;
        download = null;
    }

    internal static Trees Extract(Stream file, List<JsonElement> variants)
    {
        var result = new Trees();
        using var zip = new ZipArchive(file, ZipArchiveMode.Read);
        if (zip.Entries.Count > 32) return result;
        foreach (var entry in zip.Entries)
        {
            // Never extract file paths or use a name chosen by the website on disk.
            if (!entry.Name.EndsWith(".build", StringComparison.Ordinal) ||
                entry.Length is <= 0 or > 262_144) continue;
            try
            {
                using var content = entry.Open();
                var bytes = new byte[entry.Length];
                content.ReadExactly(bytes);
                using var doc = JsonDocument.Parse(bytes);
                var title = doc.RootElement.GetProperty("name").GetString();
                if (title is null) continue;
                var matching = variants.Where(v =>
                    title.StartsWith(v.GetProperty("name").GetString() + " - ", StringComparison.Ordinal)).ToList();
                if (matching.Count != 1) continue;
                var variant = matching[0];
                if (!variant.TryGetProperty("mainPoints", out var points) || !points.TryGetInt32(out var count)
                    || count is <= 0 or > 256) continue;

                // .build contains main nodes, ascendancy and finally attribute
                // choices (even obsolete ones). Verify the boundary using the
                // independently rendered Main and weapon-set point counters.
                var passives = doc.RootElement.GetProperty("passives");
                if (passives.GetArrayLength() < count) continue;
                var ids = new List<string>();
                foreach (var row in passives.EnumerateArray())
                {
                    var id = row.GetProperty("id").GetString();
                    if (string.IsNullOrEmpty(id) || id.Length > 150 ||
                        id.StartsWith("Ascendancy", StringComparison.Ordinal) ||
                        row.TryGetProperty("weapon_set", out var set) && set.GetInt32() != 0) break;
                    ids.Add(id);
                    if (ids.Count == count) break;
                }
                if (ids.Count != count || ids.Distinct().Count() != count) continue;
                var name = variant.GetProperty("name").GetString()!;
                result.Passives[name] = ids.ToArray();
                ReadAscendancy(result, name, passives, count);
            }
            catch (Exception ex) when (ex is IOException or InvalidDataException or JsonException
                or InvalidOperationException or KeyNotFoundException or FormatException)
            {
                // Ignore just this malformed entry.
            }
        }
        return result;
    }

    private static void ReadAscendancy(Trees result, string name, JsonElement passives, int mainCount)
    {
        // Attribute choices and weapon-specific main nodes may also follow
        // the main allocation. Only keep ascendancy IDs, including free
        // masteries that the planner associates with a particular weapon set.
        var nodes = new List<string>();
        var sets = new Dictionary<string, int>();
        foreach (var row in passives.EnumerateArray().Skip(mainCount))
        {
            if (!row.TryGetProperty("id", out var value) || value.ValueKind != JsonValueKind.String) return;
            var id = value.GetString();
            if (string.IsNullOrEmpty(id) || id.Length > 150) return;
            if (!id.StartsWith("Ascendancy", StringComparison.Ordinal)) continue;
            if (nodes.Count >= 64 || nodes.Contains(id)) return;
            nodes.Add(id);
            if (!row.TryGetProperty("weapon_set", out var set)) continue;
            if (!set.TryGetInt32(out var number) || number is < 0 or > 3) return;
            if (number > 0) sets.Add(id, number);
        }
        // A verified, empty allocation is distinct from a missing export.
        result.Ascendancies[name] = nodes.ToArray();
        if (sets.Count > 0) result.AscendancyWeaponSets[name] = sets;
    }
}

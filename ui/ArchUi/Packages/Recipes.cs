namespace ArchUi.Packages;

/// The AUR recipes: downloaded once, shown to the user, and built from exactly those files.
public static class Recipes
{
    public static string Folder(string packageBase) => Path.Combine(Repo.Cache, "aur", packageBase);

    public static async Task<List<RecipeFile>> FetchAsync(string packageBase)
    {
        var folder = Folder(packageBase);
        await CloneAsync(packageBase, folder);
        return await FilesAsync(folder);
    }

    public static List<string> WantedKeys(string packageBase)
    {
        var info = Path.Combine(Folder(packageBase), ".SRCINFO");
        return File.Exists(info) ? Keys.Wanted(Text(info)) : [];
    }

    /// The recipe and its .SRCINFO, to be looked at only. A throwaway copy, so that looking never
    /// changes the files of a plan that is waiting to be applied.
    public static async Task<(List<RecipeFile> Files, string SrcInfo)> LookAsync(string packageBase)
    {
        var folder = Path.Combine(Repo.Cache, "look", Path.GetRandomFileName());
        try
        {
            await CloneAsync(packageBase, folder);
            var info = Path.Combine(folder, ".SRCINFO");
            return (await FilesAsync(folder), File.Exists(info) ? Text(info) : "");
        }
        finally
        {
            if (Directory.Exists(folder)) Delete(folder);
        }
    }

    private static async Task CloneAsync(string packageBase, string folder)
    {
        // The name becomes a folder and an address.
        if (!PacmanText.IsName(packageBase)) throw new InvalidOperationException($"Not a package name: {packageBase}");
        // A fresh copy every time: nothing left over from an earlier build is built unseen.
        if (Directory.Exists(folder)) Delete(folder);
        Directory.CreateDirectory(Path.GetDirectoryName(folder)!);
        var (code, _, errors) = await Command.RunAsync("git", "clone", "--depth", "1", "--quiet",
            $"https://aur.archlinux.org/{packageBase}.git", folder);
        if (code != 0 || !File.Exists(Path.Combine(folder, "PKGBUILD")))
            throw new InvalidOperationException($"Could not download the recipe of {packageBase}. {errors.Trim()}");
    }

    private static async Task<List<RecipeFile>> FilesAsync(string folder)
    {
        var (_, listed, _) = await Command.RunAsync("git", "-C", folder, "ls-files");
        return [.. Command.Lines(listed).Where(n => n != ".SRCINFO").OrderByDescending(n => n == "PKGBUILD")
            .Select(n => new RecipeFile(n, Text(Path.Combine(folder, n))))];
    }

    private static string Text(string path)
    {
        var info = new FileInfo(path);
        if (info.LinkTarget is not null) return $"(a link to {info.LinkTarget})";
        if (info.Length > 200_000) return $"(not shown: {info.Length} bytes)";
        var text = File.ReadAllText(path);
        return text.Contains('\0') ? $"(not shown: binary, {info.Length} bytes)" : text;
    }

    // git marks its objects read-only.
    private static void Delete(string folder)
    {
        foreach (var file in new DirectoryInfo(folder).EnumerateFiles("*", SearchOption.AllDirectories))
        {
            if (file.LinkTarget is null) file.Attributes = FileAttributes.Normal;
        }
        Directory.Delete(folder, recursive: true);
    }
}

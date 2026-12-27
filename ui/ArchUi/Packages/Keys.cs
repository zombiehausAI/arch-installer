using System.Text.RegularExpressions;

namespace ArchUi.Packages;

/// The signing keys a recipe asks for. makepkg refuses signed sources until they are in the
/// user's keyring.
public static partial class Keys
{
    [GeneratedRegex("^[0-9A-Fa-f]{16,40}$")]
    private static partial Regex Fingerprint();

    public static List<string> Wanted(string srcInfo) =>
        [.. AurDetails.SrcInfo(srcInfo)["validpgpkeys"].Where(k => Fingerprint().IsMatch(k)).Distinct()];

    /// From the file the recipe brings along, else from the user's configured key server.
    public static string[] Command(string folder, string key)
    {
        var shipped = Path.Combine(folder, "keys", "pgp", $"{key}.asc");
        return File.Exists(shipped) && new FileInfo(shipped).LinkTarget is null
            ? ["--batch", "--import", shipped]
            : ["--batch", "--recv-keys", key];
    }
}

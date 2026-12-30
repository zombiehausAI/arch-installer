using System.Diagnostics;

namespace ArchUi.Packages;

/// Carries out a plan. Root steps go through pkexec and the arch-pkg helper; AUR packages are
/// built as the user.
public static class Applier
{
    private const string Helper = "/usr/local/sbin/arch-pkg";

    public static async Task<string?> ApplyAsync(Plan plan, Action<string> log)
    {
        if (!File.Exists(Helper)) return $"{Helper} is not installed.";
        if (plan.Remove.Count > 0 && !await RootAsync(log, ["remove", .. plan.Remove]))
            return "Removing failed.";
        if (plan.Added.Count > 0 || plan.Install.Count > 0 || plan.Recipes.Count > 0)
        {
            if (!await RootAsync(log, ["upgrade", .. plan.Install])) return "The update or install failed.";
        }
        if (plan.Dependencies.Count > 0 && !await RootAsync(log, ["deps", .. plan.Dependencies]))
            return "Installing what the AUR packages need failed.";
        foreach (var recipe in plan.Recipes)
        {
            var folder = Recipes.Folder(recipe.Base);
            log($"== Building {recipe.Base}");
            foreach (var key in recipe.Keys)
            {
                log($"== Adding signing key {key}");
                if (!await StreamAsync(log, folder, "gpg", Keys.Command(folder, key)))
                    return $"The signing key of {recipe.Base} could not be added. The log says why.";
            }
            // Dependencies were installed above, so makepkg needs no root at all.
            if (!await StreamAsync(log, folder, "makepkg", ["--force", "--clean", "--noconfirm", "--nodeps"]))
                return $"Building {recipe.Base} failed. The log says why.";
            var (_, list, _) = await RunInAsync(folder, "makepkg", "--packagelist");
            var files = Command.Lines(list)
                .Where(f => recipe.Wanted.Contains(PacmanText.FromFile(f)) && File.Exists(f)).ToList();
            if (files.Count < recipe.Wanted.Count) return $"{recipe.Base} did not build the expected packages.";
            if (!await RootAsync(log, ["files", .. files])) return $"Installing {recipe.Base} failed.";
            if (recipe.AsDependency && !await RootAsync(log, ["asdeps", .. recipe.Wanted]))
                log($"Could not mark {recipe.Base} as a dependency.");
        }
        // What was installed only to build is needed by nothing now, so it goes again.
        var orphans = await Repo.NamesAsync("-Qdtq");
        var tools = plan.Dependencies.Where(orphans.Contains).ToList();
        if (tools.Count > 0 && !await RootAsync(log, ["remove", .. tools]))
            log($"The build tools were left installed: {string.Join(' ', tools)}");
        if (plan.Setup.Count > 0 && !await RootAsync(log, ["apps-setup", string.Join(',', plan.Setup)]))
            return "The packages are installed, but setting up the apps failed.";
        return null;
    }

    /// Runs one request of the root helper.
    public static Task<bool> RootAsync(Action<string> log, string[] arguments) =>
        StreamAsync(log, null, "pkexec", [Helper, .. arguments]);

    private static async Task<(int Code, string Output, string Errors)> RunInAsync(string folder, string file, params string[] arguments)
    {
        var lines = new List<string>();
        var ok = await StreamAsync(lines.Add, folder, file, arguments);
        return (ok ? 0 : 1, string.Join('\n', lines), "");
    }

    /// Runs a command that reads its answers from standard input, showing what it prints.
    public static Task<bool> PipeAsync(Action<string> log, string input, string file, params string[] arguments) =>
        StreamAsync(log, null, file, arguments, input);

    private static async Task<bool> StreamAsync(Action<string> log, string? folder, string file, string[] arguments, string? input = null)
    {
        var start = new ProcessStartInfo(file, arguments)
        {
            RedirectStandardOutput = true,
            RedirectStandardError = true,
            // Nothing can be asked: a prompt reads the end of input and takes it as no.
            RedirectStandardInput = true,
            WorkingDirectory = folder ?? "",
        };
        using var process = new Process { StartInfo = start };
        process.OutputDataReceived += (_, e) => { if (e.Data is not null) log(e.Data); };
        process.ErrorDataReceived += (_, e) => { if (e.Data is not null) log(e.Data); };
        process.Start();
        process.BeginOutputReadLine();
        process.BeginErrorReadLine();
        if (input is not null) await process.StandardInput.WriteAsync(input);
        process.StandardInput.Close();
        await process.WaitForExitAsync();
        if (process.ExitCode is 126 or 127 && file == "pkexec") log("The password was not given.");
        return process.ExitCode == 0;
    }
}

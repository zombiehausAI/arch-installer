namespace ArchUi;

public sealed record Result(List<Section> Sections, string? Error);

/// Runs arch-doctor. It needs root, so polkit asks for the password; the app itself never
/// runs as root. ARCH_UI_DOCTOR names a stand-in for development, run without polkit.
public static class Doctor
{
    private const string Tool = "/usr/local/sbin/arch-doctor";

    public static async Task<Result> RunAsync()
    {
        var standIn = Environment.GetEnvironmentVariable("ARCH_UI_DOCTOR");
        if (standIn is null && !File.Exists(Tool)) return Fail($"{Tool} is not installed.");
        var (code, output, errors) = standIn is null
            // Through arch-pkg where it can, so that one password covers the whole app.
            ? await Command.RunAsync("pkexec", Helpers.Has("arch-pkg", "doctor)", "/usr/local/sbin")
                ? ["/usr/local/sbin/arch-pkg", "doctor"] : [Tool])
            : await Command.RunAsync(standIn);
        if (code is null) return Fail($"Could not start the check: {errors}");
        var sections = DoctorReport.Parse(output);
        // Exit 1 with a report only means that a check failed.
        if (sections.Count > 0) return new Result(sections, null);
        // pkexec: 126 is a dismissed password box, 127 is not authorized.
        return Fail(code is 126 or 127
            ? "The check needs your password, and it was not given."
            : $"arch-doctor gave no report. {errors.Trim()}");
    }

    private static Result Fail(string message) => new([], message);
}

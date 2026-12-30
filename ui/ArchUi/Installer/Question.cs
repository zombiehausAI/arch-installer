using System.Text.RegularExpressions;

namespace ArchUi.Installer;

public sealed record Choice(string Value, string Group);

/// One question of the installer, as "arch-install.sh --ask-window" sends it: tab separated,
/// "@@ask", the type, the key, the prompt, then a default or the choices.
/// "approve" is the last one before anything changes; its choices are the lines of the plan.
public sealed partial record Question(string Type, string Key, string Prompt, string Default, List<Choice> Choices)
{
    private const string Mark = "@@ask\t";

    [GeneratedRegex("\u001b\\[[0-9;?]*[ -/]*[@-~]")]
    private static partial Regex Colors();

    /// What a line of the installer's output says to a person: no colors, no carriage returns.
    public static string Plain(string line) => Colors().Replace(line, "").TrimEnd('\r');

    /// Null for every line that is not a question.
    public static Question? Read(string line)
    {
        if (!line.StartsWith(Mark, StringComparison.Ordinal)) return null;
        var field = line.TrimEnd('\r')[Mark.Length..].Split('\t');
        if (field.Length < 3) return null;
        var (type, key, prompt, rest) = (field[0], field[1], field[2], field[3..]);
        return type switch
        {
            "choose" when rest.Length > 0 => new(type, key, prompt, "", [.. rest.Select(r => new Choice(r, ""))]),
            "yesno" or "text" => new(type, key, prompt, rest is [var given, ..] ? given : "", []),
            "password" => new(type, key, prompt, "", []),
            "approve" when rest.Length > 0 => new(type, key, prompt, "", [.. rest.Select(r => new Choice(r, ""))]),
            "multi" when rest.Length > 1 => new(type, key, prompt, rest[0],
                [.. rest[1..].Select(r => r.Split('|') is [var name, var group] ? new Choice(name, group) : new Choice(r, ""))]),
            _ => null,
        };
    }

    /// The line to send back, or null when the answer does not fit the question. A choice is
    /// sent by its number, so only what was offered can be picked.
    public string? Answer(string? value)
    {
        if (value is null || value.Any(char.IsControl) || value.Length > 2000) return null;
        return Type switch
        {
            "choose" => int.TryParse(value, out var number) && number >= 1 && number <= Choices.Count ? $"{number}" : null,
            "yesno" or "approve" => value is "y" or "n" ? value : null,
            "password" => value.Length > 0 ? value : null,
            "multi" => value == "none" || value.Split(',').All(name => Choices.Any(c => c.Value == name)) ? value : null,
            _ => value,
        };
    }
}

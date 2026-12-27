namespace ArchUi;

public sealed record Check(string Status, string Text);

public sealed record Section(string Name, List<Check> Checks);

/// Reads the output of arch-doctor: a title per section, then "  [ ok ] text",
/// "  [FAIL] text" or "  [ -- ] text". Deeper indented lines belong to the check above.
public static class DoctorReport
{
    private static readonly (string Mark, string Status)[] Marks =
        [("  [ ok ] ", "ok"), ("  [FAIL] ", "fail"), ("  [ -- ] ", "note")];

    public static List<Section> Parse(string output)
    {
        var sections = new List<Section>();
        string? title = null;
        Section? current = null;
        foreach (var line in output.Split('\n').Select(l => l.TrimEnd()))
        {
            if (line.Length == 0) continue;
            if (!char.IsWhiteSpace(line[0]))
            {
                // A title only counts once a check follows it, so the closing summary is dropped.
                title = line;
                current = null;
                continue;
            }
            var mark = Marks.FirstOrDefault(m => line.StartsWith(m.Mark, StringComparison.Ordinal));
            if (mark.Mark is not null)
            {
                if (current is null)
                {
                    current = new Section(title ?? "Checks", []);
                    sections.Add(current);
                }
                current.Checks.Add(new Check(mark.Status, line[mark.Mark.Length..]));
            }
            else if (current is { Checks.Count: > 0 })
            {
                var last = current.Checks[^1];
                current.Checks[^1] = last with { Text = $"{last.Text}\n{line.Trim()}" };
            }
        }
        return sections;
    }
}

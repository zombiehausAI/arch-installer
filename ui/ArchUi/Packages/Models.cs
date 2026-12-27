namespace ArchUi.Packages;

public sealed record Field(string Name, string Value);

public sealed record Details(string Name, string Source, bool Installed, List<Field> Fields, List<string> Optional, List<string> Files)
{
    // For AUR packages only: what speaks against it, its build recipe, and pages to read on.
    public List<string> Warnings { get; init; } = [];
    public List<RecipeFile> Recipe { get; init; } = [];
    public List<string> Links { get; init; } = [];
}

/// A package of a preview. Size is the download in bytes (0 when unknown).
public sealed record Change(string Name, string Version, long Size);

/// A file of an AUR build recipe, to be read before building.
public sealed record RecipeFile(string Name, string Text);

/// One AUR recipe: Base is its repository, Wanted the packages taken from it.
public sealed record Recipe(string Base, List<string> Wanted, bool AsDependency, List<RecipeFile> Files)
{
    // Signing keys to be added to the user's keyring before building.
    public List<string> Keys { get; init; } = [];
}

/// Everything "Apply" will do, and nothing else.
public sealed record Plan(
    List<string> Install,
    List<string> Dependencies,
    List<string> Remove,
    List<Change> Added,
    List<Change> Removed,
    List<Recipe> Recipes,
    List<News> News,
    string? Error)
{
    // Offered in the review; only what the user ticks is marked and planned.
    public List<Extra> Extras { get; init; } = [];

    // Applications to set up once their packages are in (arch-apps --setup).
    public List<string> Setup { get; init; } = [];
}

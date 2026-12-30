# ArtifactPane

`ArtifactPane`: a versioned viewer for code or text artifacts produced by
an agent, with syntax highlighting, `v1`/`v2` switching and Copy/Apply
actions.

![ArtifactPane](../screenshots/artifact_pane.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawArtifactPane(s: *Stage) !void {
    try s.widget(zui.ai.ArtifactPane{
        .focused = true,
        .title = "grace_period.zig",
        .language = "zig",
        .version = 1,
        .versions = &.{
            .{
                .label = "v1",
                .summary = "hardcoded timeout",
                .content = "pub fn isLate(ms: u64) bool {\n    return ms > 30_000;\n}",
            },
            .{
                .label = "v2",
                .summary = "configurable grace",
                .content = "pub fn isLate(ms: u64, grace: u64) bool {\n    return ms > 30_000 +| grace;\n}",
            },
        },
    });
}
```

## Reference

From [`src/widget/artifact_pane.zig`](../../src/widget/artifact_pane.zig).

```zig
pub const ArtifactPane = struct {
    pub const Action = enum { copy, apply };
    title: []const u8 = "Artifact",
    /// Language name for `syntax.Language.named` (`"zig"`, `"json"`, `"sh"`).
    language: []const u8 = "",
    versions: []const ArtifactVersion = &.{},
    version: usize = 0,
    scroll: usize = 0,
    triggered: ?Action = null,
    show_line_numbers: bool = true,
    focused: bool = false,
    borders: BorderSet = .rounded,
    colors: syntax.Colors = .{},
    style: Style = .{},
    title_style: Style = Style.default.withBold(),
    meta_style: Style = Style.default.withDim(),
    gutter_style: Style = Style.default.withDim(),
    action_style: Style = Style.default.withFg(.cyan),
    border_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Returns the `copy` or `apply` action requested by the user, once.
    pub fn takeAction(self: *ArtifactPane) ?Action;

    /// Left/Right (or `[`/`]`) switch versions, Up/Down/Page scroll, `c`
    /// copies, and `a` or Enter applies.
    pub fn handleKey(self: *ArtifactPane, key: Key, area: Rect) bool;

    /// Clicking a version pill switches to it, clicking `[c Copy]` or
    /// `[a Apply]` triggers that action, and the wheel scrolls.
    pub fn handleMouse(self: *ArtifactPane, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ArtifactPane, area: Rect, buf: *Buffer) void;
};

pub const ArtifactVersion = struct {
    label: []const u8,
    summary: []const u8 = "",
    content: []const u8,
};
```

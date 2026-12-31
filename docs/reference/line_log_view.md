# LineLogView

`LineLogView`: `git log -L` evolution viewer tracing how a selected
function or line range changed commit by commit.

![LineLogView](../screenshots/line_log_view.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawLineLogView(s: *Stage) !void {
    try s.widget(zui.git.LineLogView{
        .symbol_name = "whiskEmulsion",
        .file_path = "sauce.zig",
        .commits = &.{
            .{ .sha = "c401a8e", .summary = "Clamp water-bath temp", .range_label = "L42-56", .old_snippet = "max_c = 72.0", .new_snippet = "max_c = 65.5" },
            .{ .sha = "91f20b3", .summary = "Double butter ratio", .range_label = "L39-51", .old_snippet = "yolk * 2.0", .new_snippet = "yolk * 3.5" },
            .{ .sha = "58a0d1c", .summary = "Add lemon reduction", .range_label = "L38-49", .new_snippet = "acid_ml = 15.0" },
            .{ .sha = "20e74f9", .summary = "Initial hollandaise", .range_label = "L35-44", .new_snippet = "fn whiskEmulsion()" },
        },
    });
}
```

## Reference

From [`src/widget/line_log_view.zig`](../../src/widget/line_log_view.zig).

```zig
pub const LineLogView = struct {
    symbol_name: []const u8 = "fn()",
    file_path: []const u8 = "",
    commits: []const LineEvolutionCommit = &.{},
    selected: usize = 0,
    open_requested: ?usize = null,
    show_snippets: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No line range evolution",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    sha_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    range_info_style: Style = Style.default.withFg(.cyan),
    old_danger_style: Style = Style.default.withFg(.red),
    new_success_style: Style = Style.default.withFg(.green).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn takeOpen(self: *LineLogView) ?usize;

    pub fn handleKey(self: *LineLogView, key: Key) bool;

    pub fn handleMouse(self: *LineLogView, event: MouseEvent, area: Rect) bool;

    pub fn render(self: LineLogView, area: Rect, buf: *Buffer) void;
};

pub const LineEvolutionCommit = struct {
    sha: []const u8,
    summary: []const u8,
    range_label: []const u8 = "L1-10",
    old_snippet: []const u8 = "",
    new_snippet: []const u8 = "",
};
```

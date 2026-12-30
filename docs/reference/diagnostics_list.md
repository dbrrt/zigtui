# DiagnosticsList

`DiagnosticsList`: errors and warnings by file, as a compiler or a
language server reports them.

![DiagnosticsList](../screenshots/diagnostics_list.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawDiagnosticsList(s: *Stage) !void {
    const folded = try s.once([_]bool{ false, false, true });
    try s.widget(zui.code.DiagnosticsList{
        .selected = 1,
        .folded = folded,
        .files = &.{
            .{ .path = "src/kitchen.zig", .items = &.{
                .{ .message = "expected 'u8', found 'u32'", .line = 42, .column = 17 },
                .{ .severity = .warning, .message = "result of call is not used", .line = 58, .column = 5 },
            } },
            .{ .path = "src/orders.zig", .items = &.{
                .{ .severity = .hint, .message = "never changed, use const", .line = 9, .column = 9 },
            } },
            .{ .path = "src/tables.zig", .items = &.{
                .{ .severity = .warning, .message = "unreachable code", .line = 120, .column = 9 },
                .{ .severity = .info, .message = "TODO: ask for the terrace", .line = 131, .column = 5 },
            } },
        },
    });
}
```

## Reference

From [`src/widget/diagnostics_list.zig`](../../src/widget/diagnostics_list.zig).

```zig
pub const DiagnosticsList = struct {
    files: []const DiagnosticFile = &.{},
    /// Which files are folded, one for each. The caller's memory. Files
    /// without one do not fold.
    folded: []bool = &.{},
    /// Counts the visible rows, with those of the files.
    selected: usize = 0,
    offset: usize = 0,
    opened: ?rows.Place = null,
    focused: bool = true,
    empty_text: []const u8 = "No problems",
    style: Style = .{},
    path_style: Style = Style.default.withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// The file and the diagnostic to go to, once.
    pub fn takeOpened(self: *DiagnosticsList) ?rows.Place;

    /// How many there are of a severity in all files.
    pub fn count(self: DiagnosticsList, severity: Severity) usize;

    /// Moves to the next diagnostic, or the one before, over the files in
    /// between. Goes round at the end. Returns whether there is one.
    pub fn step(self: *DiagnosticsList, forward: bool, height: u16) bool;

    /// The arrow and paging keys move, Left and Right fold a file, and Enter
    /// opens a diagnostic or folds a file.
    pub fn handleKey(self: *DiagnosticsList, key: Key, area: Rect) bool;

    /// A click opens a diagnostic or folds a file, and the wheel scrolls.
    pub fn handleMouse(self: *DiagnosticsList, event: MouseEvent, area: Rect) bool;

    pub fn render(self: DiagnosticsList, area: Rect, buf: *Buffer) void;
};

pub const Severity = enum {
    @"error",
    warning,
    info,
    hint,

    /// Different signs, so that the color is not needed.
    pub fn symbol(self: Severity) []const u8;

    pub fn style(self: Severity) Style;
};

pub const Diagnostic = struct {
    severity: Severity = .@"error",
    message: []const u8,
    /// As the editor counts them, so usually from 1.
    line: usize = 1,
    column: usize = 1,
    /// Such as `unused_variable` or `E0308`.
    code: []const u8 = "",
};

pub const DiagnosticFile = struct {
    path: []const u8,
    items: []const Diagnostic,
};
```

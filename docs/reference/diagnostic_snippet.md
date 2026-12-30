# DiagnosticSnippet

`DiagnosticSnippet`: one error with the code it is about, and a note
under the exact place, as modern compilers print it.

![DiagnosticSnippet](../screenshots/diagnostic_snippet.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawDiagnosticSnippet(s: *Stage) !void {
    try s.widget(zui.code.DiagnosticSnippet{
        .message = "expected 'u8', found 'u32'",
        .location = "src/kitchen.zig:42:12",
        .language = zui.syntax.Language.named("zig"),
        .lines = &.{
            .{ .number = 40, .text = "const table: u32 = 7;", .labels = &.{.{ .start = 13, .end = 16, .text = "declared here", .primary = false }} },
            .{ .number = 42, .text = "try carry(table);", .labels = &.{.{ .start = 10, .end = 15, .text = "does not fit" }} },
        },
        .help = "declare it as u8, or use @intCast",
    });
}
```

## Reference

From [`src/widget/diagnostic_snippet.zig`](../../src/widget/diagnostic_snippet.zig).

```zig
pub const DiagnosticSnippet = struct {
    severity: Severity = .@"error",
    code: []const u8 = "",
    message: []const u8,
    /// Such as `src/main.zig:4:12`.
    location: []const u8 = "",
    lines: []const Line = &.{},
    /// What to do about it, under the code.
    help: []const u8 = "",
    language: ?*const syntax.Language = null,
    colors: syntax.Colors = .{},
    tab_width: u16 = 4,
    style: Style = .{},
    message_style: Style = Style.default.withBold(),
    gutter_style: Style = Style.default.withDim(),
    note_style: Style = Style.default.withFg(.cyan),

    pub const Line = struct {
        number: usize,
        text: []const u8,
        labels: []const Label = &.{},
    };

    pub const Label = struct {
        /// Bytes of the line, from and up to.
        start: usize,
        end: usize,
        text: []const u8 = "",
        /// The place itself, and not one that explains it.
        primary: bool = true,
    };

    /// Rows it needs to show everything.
    pub fn height(self: DiagnosticSnippet) usize;

    pub fn render(self: DiagnosticSnippet, area: Rect, buf: *Buffer) void;
};
```

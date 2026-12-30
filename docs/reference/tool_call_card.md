# ToolCallCard

`ToolCallCard`: one call of a tool by an agent, with what it was given,
how it went and what came back.

Closed it is one row. `height` says how many it takes when open.

![ToolCallCard](../screenshots/tool_call_card.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawToolCallCard(s: *Stage) !void {
    const calls = [_]zui.ai.ToolCallCard{
        .{ .name = "Read", .summary = "src/orders.zig", .status = .success, .elapsed_ms = 40, .output = "const std = @import(\"std\");" },
        .{ .name = "Shell", .summary = "zig build test", .elapsed_ms = 12_000, .input = "zig build test --summary all", .output = "compile orders\ncompile menu\nrun 128 tests\n128 passed", .max_output_rows = 2, .expanded = true, .focused = true },
        .{ .name = "Edit", .summary = "src/menu.zig", .status = .pending },
    };
    // The one that gets the keys is shown first.
    const shell = try s.keep(calls[1]);
    try s.show(shell, s.at(0, 1, s.area.width, shell.height()));
    _ = try s.on(s.at(0, 0, s.area.width, 1), calls[0]);
    _ = try s.on(s.at(0, 1 +| shell.height(), s.area.width, 1), calls[2]);
}
```

## Reference

From [`src/widget/tool_call_card.zig`](../../src/widget/tool_call_card.zig).

```zig
pub const ToolCallCard = struct {
    name: []const u8,
    /// The call in a few words, such as a path or a command.
    summary: []const u8 = "",
    status: Status = .running,
    elapsed_ms: ?u64 = null,
    /// What the tool was given, in full.
    input: []const u8 = "",
    /// The language of `input`, for its colors.
    language: ?*const syntax.Language = null,
    /// What came back. While the tool runs, make it longer.
    output: []const u8 = "",
    expanded: bool = false,
    focused: bool = false,
    /// Rows of the input, from its start, and of the output, up to its end.
    max_input_rows: u16 = 8,
    max_output_rows: u16 = 10,
    /// Advanced by `tick`.
    counter: usize = 0,
    colors: syntax.Colors = .{},
    style: Style = .{},
    name_style: Style = Style.default.withBold(),
    summary_style: Style = Style.default.withDim(),
    output_style: Style = .{},
    border_style: Style = Style.default.withDim(),
    focused_style: Style = Style.default.withReverse(),
    success_style: Style = Style.default.withFg(.green),
    error_style: Style = Style.default.withFg(.red),
    warning_style: Style = Style.default.withFg(.yellow),
    expanded_symbol: []const u8 = "▾",
    collapsed_symbol: []const u8 = "▸",

    pub const Status = enum {
        /// Waiting for its turn, or for permission.
        pending,
        running,
        success,
        failure,
        /// The user did not allow it.
        denied,
    };

    /// Advances the animation. Call this from your `.tick` handler.
    pub fn tick(self: *ToolCallCard) void;

    /// Rows it takes now.
    pub fn height(self: ToolCallCard) u16;

    /// Enter and Space toggle, Right opens and Left closes. Returns whether
    /// the key was consumed.
    pub fn handleKey(self: *ToolCallCard, key: Key) bool;

    /// A left press on the first row toggles. Returns whether the event was
    /// consumed. `area` is the one passed to `render`.
    pub fn handleMouse(self: *ToolCallCard, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ToolCallCard, area: Rect, buf: *Buffer) void;
};
```

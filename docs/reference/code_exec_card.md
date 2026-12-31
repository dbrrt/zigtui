# CodeExecCard

`CodeExecCard`: sandboxed code-interpreter cell displaying language tag,
optional stdin line, stdout/stderr stream lines, exit code, and runtime.

![CodeExecCard](../screenshots/code_exec_card.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawCodeExecCard(s: *Stage) !void {
    try s.widget(zui.ai.CodeExecCard{
        .title = "Dough Solver",
        .language = "python3",
        .stdin_preview = "hydration(flour_g=1000, water_g=720)",
        .exit_code = 0,
        .runtime_ms = 64,
        .memory_mb = 38,
        .selected = 0,
        .output = &.{
            .{ .text = "dough_mass = 1742g (2.2% sea salt)" },
            .{ .is_stderr = true, .text = "warn: levain activity assumed 100%" },
            .{ .text = "bulk_ferment = 4.5h @ 24C" },
        },
    });
}
```

## Reference

From [`src/widget/code_exec_card.zig`](../../src/widget/code_exec_card.zig).

```zig
pub const CodeExecCard = struct {
    title: []const u8 = "Sandbox Exec",
    language: []const u8 = "python",
    stdin_preview: []const u8 = "",
    output: []const ExecStreamLine = &.{},
    exit_code: i32 = 0,
    runtime_ms: u32 = 0,
    memory_mb: u32 = 0,
    selected: usize = 0,
    show_stderr_only: bool = false,
    show_header: bool = true,
    empty_text: []const u8 = "No execution output",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    lang_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    ok_success_style: Style = Style.default.withFg(.green).withBold(),
    err_danger_style: Style = Style.default.withFg(.red).withBold(),
    stdin_info_style: Style = Style.default.withFg(.magenta),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn stderrCount(self: CodeExecCard) usize;

    pub fn handleKey(self: *CodeExecCard, key: Key) bool;

    pub fn handleMouse(self: *CodeExecCard, event: MouseEvent, area: Rect) bool;

    pub fn render(self: CodeExecCard, area: Rect, buf: *Buffer) void;
};

pub const ExecStreamLine = struct {
    is_stderr: bool = false,
    text: []const u8,
};
```

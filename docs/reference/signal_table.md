# SignalTable

`SignalTable`: POSIX signals configuration table (`SIGINT`, `SIGSEGV`,
`SIGPIPE`) with `stop`, `print`, and `pass` toggles.

![SignalTable](../screenshots/signal_table.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawSignalTable(s: *Stage) !void {
    try s.widget(zui.dev.SignalTable{
        .title = "POSIX Signals",
        .signals = &.{
            .{ .signum = 2, .name = "SIGINT", .stop = true, .print = true, .pass = false, .description = "Terminal interrupt" },
            .{ .signum = 11, .name = "SIGSEGV", .stop = true, .print = true, .pass = false, .description = "Invalid memory ref" },
            .{ .signum = 13, .name = "SIGPIPE", .stop = false, .print = true, .pass = true, .description = "Broken socket pipe" },
            .{ .signum = 14, .name = "SIGALRM", .stop = false, .print = false, .pass = true, .description = "Oven timer alarm" },
        },
    });
}
```

## Reference

From [`src/widget/signal_table.zig`](../../src/widget/signal_table.zig).

```zig
pub const SignalTable = struct {
    title: []const u8 = "POSIX Signals",
    signals: []const SignalConfigRow = &.{},
    selected_row: usize = 0,
    selected_col: usize = 0,
    toggle_requested: ?SignalToggleRequest = null,
    show_descriptions: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No signals configured",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    on_success_style: Style = Style.default.withFg(.green).withBold(),
    off_muted_style: Style = Style.default.withDim(),
    sig_danger_style: Style = Style.default.withFg(.red).withBold(),
    num_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn flagCell(on: bool, active: bool) []const u8;

    pub fn takeToggle(self: *SignalTable) ?SignalToggleRequest;

    pub fn handleKey(self: *SignalTable, key: Key) bool;

    pub fn handleMouse(self: *SignalTable, event: MouseEvent, area: Rect) bool;

    pub fn render(self: SignalTable, area: Rect, buf: *Buffer) void;
};

pub const SignalToggleField = enum(u8) {
    stop = 0,
    print = 1,
    pass = 2,
};

pub const SignalToggleRequest = struct {
    row: usize,
    field: SignalToggleField,
};

pub const SignalConfigRow = struct {
    signum: u8,
    name: []const u8,
    stop: bool = true,
    print: bool = true,
    pass: bool = false,
    description: []const u8 = "",
};
```

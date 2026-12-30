# ProcessList

`ProcessList`: running programs as a tree, with what each one takes.

![ProcessList](../screenshots/process_list.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawProcessList(s: *Stage) !void {
    try s.widget(zui.sys.ProcessList{
        .selected = 3,
        .processes = &.{
            .{ .pid = 1, .name = "init", .bytes = 9_400_000, .user = "root" },
            .{ .pid = 412, .name = "kitchen serve", .depth = 1, .cpu = 14, .bytes = 182_000_000, .user = "chef", .state = .running },
            .{ .pid = 431, .name = "orders worker", .depth = 2, .cpu = 3, .bytes = 64_000_000, .user = "chef" },
            .{ .pid = 432, .name = "menu photos", .depth = 2, .cpu = 187, .bytes = 910_000_000, .user = "chef", .state = .running },
            .{ .pid = 518, .name = "printer queue", .depth = 1, .bytes = 4_100_000, .user = "print", .state = .stopped },
            .{ .pid = 977, .name = "receipt", .depth = 2, .user = "print", .state = .zombie },
        },
    });
}
```

## Reference

From [`src/widget/process_list.zig`](../../src/widget/process_list.zig).

```zig
pub const ProcessList = struct {
    processes: []const Process = &.{},
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    /// From these percent on, a program is marked.
    busy_from: f64 = 80,
    focused: bool = true,
    style: Style = .{},
    running_style: Style = Style.default.withFg(.green),
    busy_style: Style = Style.default.withFg(.red),
    warning_style: Style = Style.default.withFg(.yellow),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// The index in `processes`.
    pub const Request = union(enum) { end: usize, kill: usize, open: usize };

    pub fn takeRequest(self: *ProcessList) ?Request;

    /// `x` asks to end a program, `X` to kill it, and Enter opens it.
    pub fn handleKey(self: *ProcessList, key: Key, area: Rect) bool;

    /// A click selects, a double click opens, and the wheel scrolls.
    pub fn handleMouse(self: *ProcessList, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ProcessList, area: Rect, buf: *Buffer) void;
};

pub const Process = struct {
    pid: u32,
    name: []const u8,
    /// Steps below the first ancestor. Children follow their parent.
    depth: u16 = 0,
    /// 100 is one core.
    cpu: f64 = 0,
    bytes: u64 = 0,
    user: []const u8 = "",
    state: enum { running, sleeping, stopped, zombie } = .sleeping,
};
```

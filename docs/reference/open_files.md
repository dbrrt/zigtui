# OpenFiles

`OpenFiles`: open file descriptors of a process with descriptor number,
access mode, type (`reg`, `sock`, `pipe`, `dir`, `dev`), target, and offset.

![OpenFiles](../screenshots/open_files.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawOpenFiles(s: *Stage) !void {
    try s.widget(zui.sys.OpenFiles{
        .selected = 0,
        .files = &.{
            .{ .fd = 3, .kind = .sock, .mode = .rw, .target = "127.0.0.1:5432 → postgres" },
            .{ .fd = 7, .kind = .reg, .mode = .w, .target = "/var/log/kitchen/orders.log", .offset_bytes = 6_291_456 },
            .{ .fd = 9, .kind = .pipe, .mode = .r, .target = "pipe:[49102] ← printer" },
            .{ .fd = 14, .kind = .reg, .mode = .r, .target = "/etc/kitchen/menu.json", .offset_bytes = 32_768 },
        },
    });
}
```

## Reference

From [`src/widget/open_files.zig`](../../src/widget/open_files.zig).

```zig
pub const OpenFiles = struct {
    files: []const OpenFile = &.{},
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    empty_text: []const u8 = "No open descriptors",
    focused: bool = true,
    style: Style = .{},
    fd_style: Style = Style.default.withFg(.yellow),
    sock_style: Style = Style.default.withFg(.cyan),
    write_style: Style = Style.default.withFg(.green),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = union(enum) { inspect: usize, close: usize };

    /// What the user asked to do, once.
    pub fn takeRequest(self: *OpenFiles) ?Request;

    /// Enter inspects a descriptor, and `x` asks to close it.
    pub fn handleKey(self: *OpenFiles, key: Key, area: Rect) bool;

    /// A click selects, a double click inspects, and the wheel scrolls.
    pub fn handleMouse(self: *OpenFiles, event: MouseEvent, area: Rect) bool;

    pub fn render(self: OpenFiles, area: Rect, buf: *Buffer) void;
};

pub const OpenFile = struct {
    fd: u32,
    kind: enum { reg, sock, pipe, dir, dev } = .reg,
    mode: enum { r, w, rw } = .r,
    target: []const u8,
    offset_bytes: u64 = 0,
};
```

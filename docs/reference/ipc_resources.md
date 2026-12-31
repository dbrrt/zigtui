# IpcResources

`IpcResources`: SysV / POSIX shared memory, message queues, semaphores, and
Unix domain sockets table (`ipcs` / `ss -x`) with owner PID, perms, and bytes.

![IpcResources](../screenshots/ipc_resources.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawIpcResources(s: *Stage) !void {
    try s.widget(zui.sys.IpcResources{
        .title = "IPC & Unix Sockets (ipcs)",
        .items = &.{
            .{ .kind = .shm_segment, .key_or_path = "pg_shared_buf", .owner_pid = 1842, .perms_octal = "0600", .size_kib = 262144 },
            .{ .kind = .unix_socket, .key_or_path = "/run/kds.sock", .owner_pid = 2410, .perms_octal = "0660", .size_kib = 64 },
            .{ .kind = .msg_queue, .key_or_path = "0x4200beef", .owner_pid = 0, .perms_octal = "0640", .size_kib = 16, .orphaned = true },
        },
    });
}
```

## Reference

From [`src/widget/ipc_resources.zig`](../../src/widget/ipc_resources.zig).

```zig
pub const IpcResources = struct {
    title: []const u8 = "IPC & Unix Sockets (ipcs + ss -x)",
    items: []const IpcResourceRow = &.{},
    selected: usize = 0,
    remove_requested: ?usize = null,
    show_perms: bool = true,
    show_pids: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No active IPC resources",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    live_success_style: Style = Style.default.withFg(.green),
    orphan_danger_style: Style = Style.default.withFg(.red).withBold(),
    kind_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    size_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn kindBadge(k: IpcKind) []const u8;

    pub fn orphanCount(self: IpcResources) usize;

    pub fn takeRemove(self: *IpcResources) ?usize;

    pub fn handleKey(self: *IpcResources, key: Key) bool;

    pub fn handleMouse(self: *IpcResources, event: MouseEvent, area: Rect) bool;

    pub fn render(self: IpcResources, area: Rect, buf: *Buffer) void;
};

pub const IpcKind = enum {
    shm_segment,
    msg_queue,
    sem_array,
    unix_socket,
};

pub const IpcResourceRow = struct {
    kind: IpcKind = .shm_segment,
    key_or_path: []const u8,
    owner_pid: u32 = 1,
    perms_octal: []const u8 = "0600",
    size_kib: u32 = 0,
    orphaned: bool = false,
};
```

# LoginSessions

`LoginSessions`: active `TTY`, `SSH`, and graphical user sessions
(`loginctl`/`who`) displaying seat/remote host, idle duration, and lock state.

![LoginSessions](../screenshots/login_sessions.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawLoginSessions(s: *Stage) !void {
    try s.widget(zui.sys.LoginSessions{
        .title = "Active Sessions (loginctl)",
        .sessions = &.{
            .{ .session_id = "c1", .user_name = "expo", .kind = .wayland_x11, .seat_or_host = "seat0", .idle_note = "0m" },
            .{ .session_id = "c7", .user_name = "chef", .kind = .ssh, .seat_or_host = "10.0.4.18", .idle_note = "6m" },
            .{ .session_id = "c9", .user_name = "maint", .kind = .tty, .seat_or_host = "tty2", .idle_note = "42m", .locked = true },
        },
    });
}
```

## Reference

From [`src/widget/login_sessions.zig`](../../src/widget/login_sessions.zig).

```zig
pub const LoginSessions = struct {
    title: []const u8 = "Active Login Sessions (loginctl)",
    sessions: []const LoginSessionRow = &.{},
    selected: usize = 0,
    lock_or_kill_requested: ?usize = null,
    show_remote: bool = true,
    show_idle: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No active user sessions logged",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    active_success_style: Style = Style.default.withFg(.green).withBold(),
    locked_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    ssh_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn kindTag(k: LoginSessionKind) []const u8;

    pub fn sshCount(self: LoginSessions) usize;

    pub fn takeSessionAction(self: *LoginSessions) ?usize;

    pub fn handleKey(self: *LoginSessions, key: Key) bool;

    pub fn handleMouse(self: *LoginSessions, event: MouseEvent, area: Rect) bool;

    pub fn render(self: LoginSessions, area: Rect, buf: *Buffer) void;
};

pub const LoginSessionKind = enum {
    tty,
    ssh,
    wayland_x11,
};

pub const LoginSessionRow = struct {
    session_id: []const u8,
    user_name: []const u8,
    kind: LoginSessionKind = .ssh,
    seat_or_host: []const u8 = "",
    idle_note: []const u8 = "0m",
    locked: bool = false,
};
```

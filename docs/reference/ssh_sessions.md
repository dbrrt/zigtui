# SshSessions

`SshSessions`: active SSH connections and port-forward tunnels showing
cipher, bytes transferred, RTT latency, and disconnect action.

![SshSessions](../screenshots/ssh_sessions.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawSshSessions(s: *Stage) !void {
    try s.widget(zui.net.SshSessions{
        .selected = 0,
        .sessions = &.{
            .{ .target = "ken@pos-tokyo-1", .forward = "L5432->db:5432", .cipher = "chacha20", .bytes_tx = 48 * 1024 * 1024, .rtt_ms = 14 },
            .{ .target = "mio@kds-osaka-2", .cipher = "aes256-gcm", .bytes_tx = 6 * 1024 * 1024, .rtt_ms = 28 },
            .{ .target = "ren@bastion-eu", .forward = "D1080", .cipher = "chacha20", .bytes_tx = 192 * 1024 * 1024, .rtt_ms = 165 },
        },
    });
}
```

## Reference

From [`src/widget/ssh_sessions.zig`](../../src/widget/ssh_sessions.zig).

```zig
pub const SshSessions = struct {
    sessions: []const SshSession = &.{},
    show_cipher: bool = true,
    show_bytes: bool = true,
    selected: usize = 0,
    offset: usize = 0,
    close_requested: ?usize = null,
    empty_text: []const u8 = "No SSH sessions",
    focused: bool = true,
    style: Style = .{},
    tunnel_accent_style: Style = Style.default.withFg(.cyan),
    fast_success_style: Style = Style.default.withFg(.green),
    slow_warning_style: Style = Style.default.withFg(.yellow),
    lag_danger_style: Style = Style.default.withFg(.red).withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Session index requested to close with `x`/Delete, once.
    pub fn takeCloseRequest(self: *SshSessions) ?usize;

    /// `x`/Delete requests closing the selected SSH session or tunnel.
    pub fn handleKey(self: *SshSessions, key: Key, area: Rect) bool;

    pub fn handleMouse(self: *SshSessions, event: MouseEvent, area: Rect) bool;

    pub fn render(self: SshSessions, area: Rect, buf: *Buffer) void;
};

pub const SshSession = struct {
    target: []const u8,
    forward: []const u8 = "",
    cipher: []const u8 = "",
    bytes_tx: u64 = 0,
    rtt_ms: u32 = 0,
};
```

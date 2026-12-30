//! `SshSessions`: active SSH connections and port-forward tunnels showing
//! cipher, bytes transferred, RTT latency, and disconnect action.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const format = @import("../format.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const SshSession = struct {
    target: []const u8,
    forward: []const u8 = "",
    cipher: []const u8 = "",
    bytes_tx: u64 = 0,
    rtt_ms: u32 = 0,
};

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
    pub fn takeCloseRequest(self: *SshSessions) ?usize {
        return rows.take(&self.close_requested);
    }

    /// `x`/Delete requests closing the selected SSH session or tunnel.
    pub fn handleKey(self: *SshSessions, key: Key, area: Rect) bool {
        if (!self.focused or self.sessions.len == 0) return false;
        if (key.matches('x', .{}) or key.is(.delete)) {
            self.close_requested = @min(self.selected, self.sessions.len - 1);
            return true;
        }
        return rows.handleKey(self, key, self.sessions.len, area.height);
    }

    pub fn handleMouse(self: *SshSessions, event: MouseEvent, area: Rect) bool {
        return rows.handleMouse(self, event, area, self.sessions.len) != .none;
    }

    pub fn render(self: SshSessions, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        if (self.sessions.len == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, self.meta_style.over(self.style), buf);
            return;
        }

        const tgt_w = @max(@as(u16, 8), rows.widest(self.sessions, "target", @min(@as(u16, 18), area.width / 2)));
        var it = rows.visible(self, self.sessions.len, area);
        while (it.next()) |row| {
            const s = self.sessions[row.index];
            const current = row.index == @min(self.selected, self.sessions.len - 1);
            const base = rows.start(self, row.rect, current, buf);
            const meta = self.meta_style.over(base);

            const rtt = @min(s.rtt_ms, 99_999);
            const rtt_st = if (rtt >= 200)
                self.lag_danger_style.over(base)
            else if (rtt >= 80)
                self.slow_warning_style.over(base)
            else
                self.fast_success_style.over(base);

            const kind_glyph: []const u8 = if (s.forward.len > 0) "⇄ " else "▸ ";
            const kind_st = if (s.forward.len > 0) self.tunnel_accent_style.over(base) else self.fast_success_style.over(base);
            var rest = rows.left(row.rect, kind_glyph, kind_st, buf);
            rest = rows.column(rest, s.target, @min(tgt_w, rest.width), base, buf);

            rest = rows.rightFmt(rest, 6, "{d}ms", .{rtt}, rtt_st, buf);
            if (self.show_bytes and s.bytes_tx > 0) {
                var b_buf: [32]u8 = undefined;
                rest = rows.right(rest, format.size(@min(s.bytes_tx, 1_000_000_000_000_000), &b_buf), 8, meta, buf);
            }
            if (self.show_cipher and s.cipher.len > 0 and s.forward.len == 0) {
                rest = rows.right(rest, s.cipher, 6, meta, buf);
            }
            const detail = if (s.forward.len > 0) s.forward else s.cipher;
            const det_st = if (s.forward.len > 0) self.tunnel_accent_style.over(base) else meta;
            rows.cut(rest, detail, det_st, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "ssh sessions renders active shells, port forwards, bytes and rtt" {
    var ssh: SshSessions = .{
        .sessions = &.{
            .{ .target = "chef@oven-01", .forward = "L5432→db:5432", .cipher = "chacha20", .bytes_tx = 12 * 1024 * 1024, .rtt_ms = 14 },
            .{ .target = "ops@pos-gw", .cipher = "aes256-gcm", .bytes_tx = 512 * 1024, .rtt_ms = 95 },
        },
    };
    try expectRender(
        testing.allocator,
        44,
        2,
        ssh,
        \\⇄ chef@oven-01 L5432→db:5432     12 MiB 14ms
        \\▸ ops@pos-gw   aes256-gcm       512 KiB 95ms
        ,
    );
    const area: Rect = .init(0, 0, 44, 2);
    try testing.expect(ssh.handleKey(.{ .code = .{ .char = 'x' } }, area));
    try testing.expectEqual(@as(usize, 0), ssh.takeCloseRequest().?);
    try expectRender(testing.allocator, 0, 0, ssh, "");
    try expectRender(testing.allocator, 1, 1, SshSessions{}, "N");
}

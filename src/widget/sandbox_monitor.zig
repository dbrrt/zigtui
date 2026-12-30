//! `SandboxMonitor`: agent sandbox runtime header with network/filesystem
//! policy pills, command history, touched paths, and a stop request.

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

pub const SandboxState = enum { running, idle, stopped, blocked };

pub const SandboxCommand = struct {
    cmd: []const u8,
    touched_path: []const u8 = "",
    exit_code: i16 = 0,
    duration_ms: u32 = 0,
};

pub const SandboxMonitor = struct {
    name: []const u8 = "sandbox",
    state: SandboxState = .running,
    network_policy: []const u8 = "isolated",
    fs_policy: []const u8 = "rw:/work",
    commands: []const SandboxCommand = &.{},
    selected: usize = 0,
    offset: usize = 0,
    stop_requested: bool = false,
    empty_text: []const u8 = "No commands executed",
    focused: bool = true,
    style: Style = .{},
    title_style: Style = Style.default.withBold(),
    policy_accent_style: Style = Style.default.withFg(.cyan),
    ok_success_style: Style = Style.default.withFg(.green),
    warn_warning_style: Style = Style.default.withFg(.yellow),
    err_danger_style: Style = Style.default.withFg(.red).withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Returns whether a sandbox stop was requested (`s` or `x`), once.
    pub fn takeStopRequest(self: *SandboxMonitor) bool {
        defer self.stop_requested = false;
        return self.stop_requested;
    }

    fn bodyArea(area: Rect) Rect {
        return rows.below(area, @intFromBool(area.height > 1));
    }

    pub fn handleKey(self: *SandboxMonitor, key: Key, area: Rect) bool {
        if (!self.focused) return false;
        if (key.matches('s', .{}) or key.matches('x', .{})) {
            self.stop_requested = true;
            return true;
        }
        return rows.handleKey(self, key, self.commands.len, bodyArea(area).height);
    }

    pub fn handleMouse(self: *SandboxMonitor, event: MouseEvent, area: Rect) bool {
        if (area.isEmpty() or !area.contains(event.position())) return false;
        return rows.handleMouse(self, event, bodyArea(area), self.commands.len) != .none;
    }

    pub fn render(self: SandboxMonitor, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        if (area.height > 1 or self.commands.len == 0) {
            var hdr = rows.rowRect(area, 0);
            const state_txt: []const u8 = switch (self.state) {
                .running => "● RUN ",
                .idle => "○ IDLE ",
                .stopped => "■ STOP ",
                .blocked => "! BLOCK ",
            };
            const state_st = switch (self.state) {
                .running => self.ok_success_style.over(self.style),
                .idle => meta,
                .stopped => self.warn_warning_style.over(self.style),
                .blocked => self.err_danger_style.over(self.style),
            };
            hdr = rows.left(hdr, state_txt, state_st, buf);
            if (self.network_policy.len > 0 or self.fs_policy.len > 0) {
                hdr = rows.rightFmt(
                    hdr,
                    6,
                    "net:{s} {s}",
                    .{ self.network_policy, self.fs_policy },
                    self.policy_accent_style.over(self.style),
                    buf,
                );
            }
            rows.cut(hdr, self.name, self.title_style.over(self.style), buf);
        }

        const body = bodyArea(area);
        if (body.isEmpty()) return;
        if (self.commands.len == 0) {
            rows.cut(rows.rowRect(body, 0), self.empty_text, meta, buf);
            return;
        }

        const sel = @min(self.selected, self.commands.len - 1);
        var it = rows.visible(self, self.commands.len, body);
        while (it.next()) |row| {
            const entry = self.commands[row.index];
            const current = row.index == sel;
            const base = rows.start(self, row.rect, current, buf);
            const row_meta = self.meta_style.over(base);

            const ok = entry.exit_code == 0;
            const glyph: []const u8 = if (ok) "✓ " else "✗ ";
            const gst = if (ok) self.ok_success_style.over(base) else self.err_danger_style.over(base);
            var rest = rows.left(row.rect, glyph, gst, buf);

            if (entry.duration_ms > 0) {
                var dbuf: [32]u8 = undefined;
                rest = rows.right(rest, format.duration(@min(entry.duration_ms, 86_400_000), &dbuf), 8, row_meta, buf);
            }
            if (!ok) {
                const clamped_exit: i32 = std.math.clamp(@as(i32, entry.exit_code), -999, 999);
                rest = rows.rightFmt(rest, 8, "rc={d}", .{clamped_exit}, self.err_danger_style.over(base), buf);
            }
            if (entry.touched_path.len > 0) {
                rest = rows.right(rest, entry.touched_path, 10, self.policy_accent_style.over(base), buf);
            }
            rows.cut(rest, entry.cmd, base, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "sandbox monitor renders policy header, commands, touched paths and stop key" {
    var sb: SandboxMonitor = .{
        .name = "bwrap-02",
        .state = .running,
        .network_policy = "deny",
        .fs_policy = "rw:/tmp",
        .commands = &.{
            .{ .cmd = "zig build test", .touched_path = "src/order.zig", .exit_code = 0, .duration_ms = 840 },
            .{ .cmd = "curl api.pos", .exit_code = 7, .duration_ms = 12 },
        },
    };
    try expectRender(
        testing.allocator,
        48,
        3,
        sb,
        \\● RUN bwrap-02                  net:deny rw:/tmp
        \\✓ zig build test             src/order.zig 840ms
        \\✗ curl api.pos                         rc=7 12ms
        ,
    );
    const area: Rect = .init(0, 0, 48, 3);
    try testing.expect(sb.handleKey(.{ .code = .{ .char = 's' } }, area));
    try testing.expect(sb.takeStopRequest());
    try testing.expect(!sb.takeStopRequest());
    try expectRender(testing.allocator, 0, 0, sb, "");
    try expectRender(testing.allocator, 1, 1, SandboxMonitor{}, "N");
}

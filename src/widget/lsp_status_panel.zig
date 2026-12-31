//! `LspStatusPanel`: language-server dashboard tracking workspace indexing
//! progress, negotiated capabilities, request latency, and server restart.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const LspHealthState = enum {
    ready,
    indexing,
    degraded,
    stopped,
};

pub const LspServerInfo = struct {
    name: []const u8,
    state: LspHealthState = .ready,
    index_pct: u8 = 100,
    latency_ms: u32 = 0,
    capabilities: []const u8 = "",
};

pub const LspStatusPanel = struct {
    title: []const u8 = "Language Servers",
    servers: []const LspServerInfo = &.{},
    selected: usize = 0,
    restart_requested: ?usize = null,
    show_capabilities: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No language servers attached",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    ready_success_style: Style = Style.default.withFg(.green).withBold(),
    index_info_style: Style = Style.default.withFg(.cyan).withBold(),
    deg_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    stop_danger_style: Style = Style.default.withFg(.red).withBold(),
    cap_accent_style: Style = Style.default.withFg(.magenta),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn readyCount(self: LspStatusPanel) usize {
        var count: usize = 0;
        for (self.servers) |sv| {
            if (sv.state == .ready) count += 1;
        }
        return count;
    }

    pub fn takeRestart(self: *LspStatusPanel) ?usize {
        const r = self.restart_requested;
        self.restart_requested = null;
        return r;
    }

    pub fn stateBadge(st: LspHealthState) []const u8 {
        return switch (st) {
            .ready => "● READY",
            .indexing => "~ INDEX",
            .degraded => "! SLOW ",
            .stopped => "✕ STOP ",
        };
    }

    pub fn handleKey(self: *LspStatusPanel, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('c', .{})) {
            self.show_capabilities = !self.show_capabilities;
            return true;
        }
        const n = self.servers.len;
        if (n == 0) return false;
        const cur: usize = @min(self.selected, n - 1);
        if (key.is(.up) or key.matches('k', .{})) {
            self.selected = cur -| 1;
            return true;
        }
        if (key.is(.down) or key.matches('j', .{})) {
            self.selected = @min(cur + 1, n - 1);
            return true;
        }
        if (key.is(.enter) or key.matches('r', .{}) or key.matches('R', .{})) {
            self.restart_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *LspStatusPanel, event: MouseEvent, area: Rect) bool {
        const n = self.servers.len;
        if (n == 0 or area.isEmpty() or !area.contains(event.position())) return false;
        const cur: usize = @min(self.selected, n - 1);
        if (event.action == .scroll_up) {
            self.selected = cur -| 1;
            return true;
        }
        if (event.action == .scroll_down) {
            self.selected = @min(cur + 1, n - 1);
            return true;
        }
        if (event.isLeft(.press)) {
            const has_hdr = self.show_header and area.height > 1;
            const body = rows.below(area, @intFromBool(has_hdr));
            if (body.isEmpty() or !body.contains(event.position())) return false;
            const vis: usize = body.height;
            const top: usize = if (cur >= vis) cur - vis + 1 else 0;
            const next = @min(top + (event.row - body.y), n - 1);
            if (next == cur) self.restart_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: LspStatusPanel, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.servers.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const rdy_st = self.ready_success_style.over(self.style);
        const idx_st = self.index_info_style.over(self.style);
        const deg_st = self.deg_warning_style.over(self.style);
        const stp_st = self.stop_danger_style.over(self.style);
        const cap_st = self.cap_accent_style.over(self.style);
        const trk_st = self.track_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d}/{d} ready [r Restart]",
                .{ self.readyCount(), n },
                rdy_st,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const sv = self.servers[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const s_st = switch (sv.state) {
                .ready => rdy_st,
                .indexing => idx_st,
                .degraded => deg_st,
                .stopped => stp_st,
            };

            const pct: u32 = @min(@as(u32, sv.index_pct), 100);
            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            rem = rows.rightFmt(rem, 6, " {d:>3}% {d:>3}ms", .{ pct, sv.latency_ms }, meta, buf);

            var bbuf: [16]u8 = undefined;
            const btxt = std.fmt.bufPrint(&bbuf, "[{s}] ", .{stateBadge(sv.state)}) catch "";
            rem = rows.left(rem, btxt, s_st, buf);

            var nbuf: [20]u8 = undefined;
            const ntxt = std.fmt.bufPrint(&nbuf, "{s:<9} ", .{sv.name}) catch sv.name;
            rem = rows.left(
                rem,
                ntxt,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );

            if (rem.width >= 6) {
                const bar_w: u16 = @min(rem.width, 6);
                const filled: u16 = @intCast((pct * bar_w) / 100);
                var bx: u16 = 0;
                while (bx < bar_w) : (bx += 1) {
                    _ = buf.setCell(
                        rem.x + bx,
                        y,
                        if (bx < filled) "█" else "░",
                        if (bx < filled) s_st else trk_st,
                    );
                }
                rem = .init(rem.x + bar_w, y, rem.width - bar_w, 1);
            }

            if (self.show_capabilities and sv.capabilities.len > 0 and rem.width > 2) {
                rem = rows.left(rem, " ", meta, buf);
                rows.cut(rem, sv.capabilities, cap_st, buf);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "lsp status panel tracks ready servers and requests server restart" {
    var lp: LspStatusPanel = .{
        .servers = &.{
            .{ .name = "zls", .state = .ready, .index_pct = 100, .latency_ms = 8, .capabilities = "def|hover|fmt" },
            .{ .name = "pyright", .state = .indexing, .index_pct = 64, .latency_ms = 42, .capabilities = "def|diag" },
            .{ .name = "sqls", .state = .stopped, .index_pct = 0, .latency_ms = 0, .capabilities = "comp" },
        },
    };
    try testing.expectEqual(@as(usize, 1), lp.readyCount());
    try testing.expect(lp.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), lp.selected);
    try testing.expect(lp.handleKey(.{ .code = .{ .char = 'r' } }));
    try testing.expectEqual(@as(?usize, 1), lp.takeRestart());
    try testing.expect(lp.handleKey(.{ .code = .{ .char = 'c' } }));
    try testing.expect(!lp.show_capabilities);
    try testing.expect(lp.handleMouse(.{ .col = 6, .row = 3, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 2), lp.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    lp.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, lp, "");
    try expectRender(testing.allocator, 1, 1, LspStatusPanel{}, "N");
}

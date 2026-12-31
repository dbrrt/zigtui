//! `CanBusMonitor`: live CAN 2.0 / CAN-FD frame table grouped by arbitration ID
//! displaying cycle period `ms`, byte-change highlights, and decoded DBC signals.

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

pub const CanBusProto = enum {
    can_2a,
    can_2b_ext,
    can_fd,
};

pub const CanArbFrameRow = struct {
    arb_id_hex: []const u8,
    proto: CanBusProto = .can_2a,
    dlc: u8 = 8,
    payload_hex: []const u8,
    dbc_signal: []const u8 = "",
    period_ms: u16 = 10,
    changed: bool = false,
};

pub const CanBusMonitor = struct {
    iface_title: []const u8 = "CAN Bus Monitor (can0 @ 500k)",
    frames: []const CanArbFrameRow = &.{},
    selected: usize = 0,
    replay_frame_requested: ?usize = null,
    show_dbc: bool = true,
    show_period: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No CAN / CAN-FD frames received",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    changed_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    steady_success_style: Style = Style.default.withFg(.green),
    fd_info_style: Style = Style.default.withFg(.cyan).withBold(),
    dbc_accent_style: Style = Style.default.withFg(.magenta),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn protoTag(p: CanBusProto) []const u8 {
        return switch (p) {
            .can_2a => "STD",
            .can_2b_ext => "EXT",
            .can_fd => "FD ",
        };
    }

    pub fn changedCount(self: CanBusMonitor) usize {
        var count: usize = 0;
        for (self.frames) |f| {
            if (f.changed) count += 1;
        }
        return count;
    }

    pub fn takeReplayFrame(self: *CanBusMonitor) ?usize {
        const req = self.replay_frame_requested;
        self.replay_frame_requested = null;
        return req;
    }

    pub fn handleKey(self: *CanBusMonitor, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('d', .{})) {
            self.show_dbc = !self.show_dbc;
            return true;
        }
        if (key.matches('p', .{})) {
            self.show_period = !self.show_period;
            return true;
        }
        const n = self.frames.len;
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
        if (key.is(.enter) or key.matches('r', .{})) {
            self.replay_frame_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *CanBusMonitor, event: MouseEvent, area: Rect) bool {
        const n = self.frames.len;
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
            if (next == cur) self.replay_frame_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: CanBusMonitor, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.frames.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const chg_st = self.changed_warning_style.over(self.style);
        const std_st = self.steady_success_style.over(self.style);
        const fd_st = self.fd_info_style.over(self.style);
        const dbc_st = self.dbc_accent_style.over(self.style);
        const deltas = self.changedCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} IDs ({d} chg)",
                .{ n, deltas },
                if (deltas > 0) chg_st else std_st,
                buf,
            );
            rows.cut(hdr, self.iface_title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const f = self.frames[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);

            if (self.show_period) {
                rem = rows.rightFmt(
                    rem,
                    6,
                    " {d}ms{s}",
                    .{ f.period_ms, if (f.changed) "*" else "" },
                    if (f.changed) chg_st else meta,
                    buf,
                );
            }

            if (self.show_dbc and f.dbc_signal.len > 0) {
                rem = rows.rightFmt(rem, 6, " [{s}]", .{f.dbc_signal}, dbc_st, buf);
            }

            rem = rows.left(rem, protoTag(f.proto), if (f.proto == .can_fd) fd_st else meta, buf);
            rem = rows.left(rem, " ", meta, buf);
            rem = rows.left(rem, f.arb_id_hex, fd_st, buf);
            var dlc_buf: [8]u8 = undefined;
            const dlc_str = std.fmt.bufPrint(&dlc_buf, "[{d}] ", .{f.dlc}) catch " ";
            rem = rows.left(rem, dlc_str, meta, buf);

            rows.cut(
                rem,
                f.payload_hex,
                if (is_sel)
                    self.selected_style.over(self.style)
                else if (f.changed)
                    chg_st
                else
                    self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "can bus monitor tracks byte changes and toggles dbc and period" {
    var cbm: CanBusMonitor = .{
        .frames = &.{
            .{ .arb_id_hex = "0x18F", .proto = .can_fd, .dlc = 8, .payload_hex = "14 A2 00 FF", .dbc_signal = "2150rpm", .period_ms = 10, .changed = true },
            .{ .arb_id_hex = "0x240", .proto = .can_2a, .dlc = 4, .payload_hex = "03 5C 00 10", .dbc_signal = "4.2C", .period_ms = 100 },
        },
    };
    try testing.expectEqual(@as(usize, 1), cbm.changedCount());
    try testing.expect(cbm.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), cbm.selected);
    try testing.expect(cbm.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), cbm.takeReplayFrame());
    try testing.expect(cbm.handleKey(.{ .code = .{ .char = 'd' } }));
    try testing.expect(!cbm.show_dbc);
    try testing.expect(cbm.handleKey(.{ .code = .{ .char = 'p' } }));
    try testing.expect(!cbm.show_period);
    try testing.expect(cbm.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), cbm.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    cbm.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, cbm, "");
    try expectRender(testing.allocator, 1, 1, CanBusMonitor{}, "N");
}

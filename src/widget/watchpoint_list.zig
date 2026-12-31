//! `WatchpointList`: hardware data-breakpoint table (`read`, `write`, `rw`)
//! showing watched address range, byte mask, and hit count.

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

pub const WatchAccessMode = enum {
    write,
    read,
    read_write,
};

pub const WatchpointEntry = struct {
    hw_slot: u8 = 0,
    address: u64,
    byte_len: u8 = 8,
    byte_mask: u8 = 0xff,
    access: WatchAccessMode = .write,
    symbol: []const u8 = "",
    hits: u32 = 0,
    enabled: bool = true,
};

pub const WatchpointList = struct {
    title: []const u8 = "Hardware Watchpoints",
    max_hw_slots: u8 = 4,
    watchpoints: []const WatchpointEntry = &.{},
    selected: usize = 0,
    toggle_requested: ?usize = null,
    show_masks: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No hardware watchpoints set",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    active_success_style: Style = Style.default.withFg(.green).withBold(),
    write_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    rw_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    addr_info_style: Style = Style.default.withFg(.cyan),
    disabled_muted_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn accessBadge(a: WatchAccessMode) []const u8 {
        return switch (a) {
            .write => "[W]  ",
            .read => "[R]  ",
            .read_write => "[RW] ",
        };
    }

    pub fn enabledCount(self: WatchpointList) usize {
        var count: usize = 0;
        for (self.watchpoints) |wp| {
            if (wp.enabled) count += 1;
        }
        return count;
    }

    pub fn takeToggle(self: *WatchpointList) ?usize {
        const t = self.toggle_requested;
        self.toggle_requested = null;
        return t;
    }

    pub fn handleKey(self: *WatchpointList, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('m', .{})) {
            self.show_masks = !self.show_masks;
            return true;
        }
        const n = self.watchpoints.len;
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
        if (key.is(.enter) or key.matches(' ', .{})) {
            self.toggle_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *WatchpointList, event: MouseEvent, area: Rect) bool {
        const n = self.watchpoints.len;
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
            if (next == cur) self.toggle_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: WatchpointList, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.watchpoints.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const act_st = self.active_success_style.over(self.style);
        const wrt_st = self.write_warning_style.over(self.style);
        const rw_st = self.rw_accent_style.over(self.style);
        const adr_st = self.addr_info_style.over(self.style);
        const dis_st = self.disabled_muted_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d}/{d} DR slots",
                .{ self.enabledCount(), self.max_hw_slots },
                act_st,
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
            const wp = self.watchpoints[idx];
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
            rem = rows.rightFmt(rem, 4, " {d}x", .{wp.hits}, meta, buf);
            if (self.show_masks) {
                rem = rows.rightFmt(rem, 4, " m:{x:0>2}", .{wp.byte_mask}, meta, buf);
            }

            rem = rows.left(rem, if (wp.enabled) "[✓] " else "[·] ", if (wp.enabled) act_st else dis_st, buf);
            var dbuf: [12]u8 = undefined;
            const dtxt = std.fmt.bufPrint(&dbuf, "DR{d} ", .{wp.hw_slot}) catch "";
            rem = rows.left(rem, dtxt, meta, buf);

            const acc_st = switch (wp.access) {
                .write => wrt_st,
                .read => adr_st,
                .read_write => rw_st,
            };
            rem = rows.left(rem, accessBadge(wp.access), acc_st, buf);

            var abuf: [28]u8 = undefined;
            const atxt = std.fmt.bufPrint(&abuf, "0x{x}+{d} ", .{ wp.address, wp.byte_len }) catch "";
            rem = rows.left(rem, atxt, adr_st, buf);

            rows.cut(
                rem,
                wp.symbol,
                if (is_sel) self.selected_style.over(self.style) else if (wp.enabled) self.label_style.over(self.style) else dis_st,
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "watchpoint list counts active DR slots and toggles watchpoint enablement" {
    var wl: WatchpointList = .{
        .watchpoints = &.{
            .{ .hw_slot = 0, .address = 0x1004a20, .byte_len = 8, .byte_mask = 0xff, .access = .write, .symbol = "sauce.temp_c", .hits = 14 },
            .{ .hw_slot = 1, .address = 0x1004a28, .byte_len = 4, .byte_mask = 0x0f, .access = .read_write, .symbol = "sauce.ph", .hits = 3, .enabled = false },
        },
    };
    try testing.expectEqual(@as(usize, 1), wl.enabledCount());
    try testing.expect(wl.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), wl.selected);
    try testing.expect(wl.handleKey(.{ .code = .{ .char = ' ' } }));
    try testing.expectEqual(@as(?usize, 1), wl.takeToggle());
    try testing.expect(wl.handleKey(.{ .code = .{ .char = 'm' } }));
    try testing.expect(!wl.show_masks);
    try testing.expect(wl.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), wl.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    wl.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, wl, "");
    try expectRender(testing.allocator, 1, 1, WatchpointList{}, "N");
}

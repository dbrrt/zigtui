//! `HotKeyTracker`: top-K accessed KV keys and prefixes ranked by ops/s,
//! bandwidth share `%`, hash slot ID, and single-slot concentration warning.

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

pub const HotKeyRow = struct {
    key_pattern: []const u8,
    hash_slot: u16 = 4096,
    ops_per_sec: u32 = 8_500,
    traffic_share_pct: u8 = 18,
    pinned_hot: bool = false,
};

pub const HotKeyTracker = struct {
    title: []const u8 = "Hot-Key Tracker",
    warn_share_pct: u8 = 25,
    keys: []const HotKeyRow = &.{},
    selected: usize = 0,
    inspect_requested: ?usize = null,
    show_slots: bool = true,
    show_bandwidth_share: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No hot keys detected above threshold",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    normal_success_style: Style = Style.default.withFg(.green),
    warm_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    hot_danger_style: Style = Style.default.withFg(.red).withBold(),
    slot_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn hotConcentrationCount(self: HotKeyTracker) usize {
        var count: usize = 0;
        for (self.keys) |hk| {
            if (hk.pinned_hot or hk.traffic_share_pct >= self.warn_share_pct) count += 1;
        }
        return count;
    }

    pub fn takeInspect(self: *HotKeyTracker) ?usize {
        const i = self.inspect_requested;
        self.inspect_requested = null;
        return i;
    }

    pub fn handleKey(self: *HotKeyTracker, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('s', .{})) {
            self.show_slots = !self.show_slots;
            return true;
        }
        if (key.matches('w', .{})) {
            self.show_bandwidth_share = !self.show_bandwidth_share;
            return true;
        }
        const n = self.keys.len;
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
        if (key.is(.enter)) {
            self.inspect_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *HotKeyTracker, event: MouseEvent, area: Rect) bool {
        const n = self.keys.len;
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
            if (next == cur) self.inspect_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: HotKeyTracker, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.keys.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const ok_st = self.normal_success_style.over(self.style);
        const wrm_st = self.warm_warning_style.over(self.style);
        const hot_st = self.hot_danger_style.over(self.style);
        const slt_st = self.slot_info_style.over(self.style);
        const hots = self.hotConcentrationCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "top {d} · {d} skew",
                .{ n, hots },
                if (hots > 0) hot_st else ok_st,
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
            const hk = self.keys[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const share = std.math.clamp(hk.traffic_share_pct, 0, 100);
            const is_hot = hk.pinned_hot or share >= self.warn_share_pct;
            const row_st = if (is_hot)
                hot_st
            else if (share >= 15)
                wrm_st
            else
                ok_st;

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            rem = rows.rightFmt(rem, 6, " {d}/s", .{hk.ops_per_sec}, row_st, buf);
            if (self.show_bandwidth_share) {
                rem = rows.rightFmt(rem, 6, " ({d}%)", .{share}, row_st, buf);
            }
            if (self.show_slots) {
                rem = rows.rightFmt(rem, 6, " #{d}", .{hk.hash_slot}, slt_st, buf);
            }

            rem = rows.left(
                rem,
                if (is_hot) "[!HOT] " else "[●TOP] ",
                row_st,
                buf,
            );
            rows.cut(
                rem,
                hk.key_pattern,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "hot key tracker flags slot concentration and toggles slots and share" {
    var hk: HotKeyTracker = .{
        .keys = &.{
            .{ .key_pattern = "menu:daily_special:paris", .hash_slot = 9412, .ops_per_sec = 48_200, .traffic_share_pct = 41, .pinned_hot = true },
            .{ .key_pattern = "cart:table:104", .hash_slot = 1820, .ops_per_sec = 3_100, .traffic_share_pct = 6 },
        },
    };
    try testing.expectEqual(@as(usize, 1), hk.hotConcentrationCount());
    try testing.expect(hk.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), hk.selected);
    try testing.expect(hk.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), hk.takeInspect());
    try testing.expect(hk.handleKey(.{ .code = .{ .char = 's' } }));
    try testing.expect(!hk.show_slots);
    try testing.expect(hk.handleKey(.{ .code = .{ .char = 'w' } }));
    try testing.expect(!hk.show_bandwidth_share);
    try testing.expect(hk.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), hk.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    hk.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, hk, "");
    try expectRender(testing.allocator, 1, 1, HotKeyTracker{}, "N");
}

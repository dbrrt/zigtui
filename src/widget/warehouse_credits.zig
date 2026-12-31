//! `WarehouseCredits`: compute-warehouse credit burn by workload tag, showing
//! auto-suspend idle ratio `%` and spill-to-remote-storage warning flags.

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

pub const WarehouseBurnRow = struct {
    warehouse_name: []const u8,
    size_tier: []const u8 = "M",
    credits_today_x10: u32 = 184,
    idle_pct: u8 = 14,
    spilling_remote: bool = false,
};

pub const WarehouseCredits = struct {
    title: []const u8 = "Warehouse Credits (Today)",
    warn_idle_pct: u8 = 35,
    warehouses: []const WarehouseBurnRow = &.{},
    selected: usize = 0,
    resize_requested: ?usize = null,
    show_idle_ratio: bool = true,
    show_size_tiers: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No compute warehouses metered",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    efficient_success_style: Style = Style.default.withFg(.green),
    idle_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    spill_danger_style: Style = Style.default.withFg(.red).withBold(),
    tier_info_style: Style = Style.default.withFg(.cyan).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn totalCreditsX10(self: WarehouseCredits) u64 {
        var sum: u64 = 0;
        for (self.warehouses) |wh| sum +|= wh.credits_today_x10;
        return sum;
    }

    pub fn spillingCount(self: WarehouseCredits) usize {
        var count: usize = 0;
        for (self.warehouses) |wh| {
            if (wh.spilling_remote) count += 1;
        }
        return count;
    }

    pub fn takeResize(self: *WarehouseCredits) ?usize {
        const r = self.resize_requested;
        self.resize_requested = null;
        return r;
    }

    pub fn handleKey(self: *WarehouseCredits, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('i', .{})) {
            self.show_idle_ratio = !self.show_idle_ratio;
            return true;
        }
        if (key.matches('t', .{})) {
            self.show_size_tiers = !self.show_size_tiers;
            return true;
        }
        const n = self.warehouses.len;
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
            self.resize_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *WarehouseCredits, event: MouseEvent, area: Rect) bool {
        const n = self.warehouses.len;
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
            if (next == cur) self.resize_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: WarehouseCredits, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.warehouses.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const ok_st = self.efficient_success_style.over(self.style);
        const idl_st = self.idle_warning_style.over(self.style);
        const spl_st = self.spill_danger_style.over(self.style);
        const tir_st = self.tier_info_style.over(self.style);
        const tot = self.totalCreditsX10();
        const spills = self.spillingCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d}.{d} cr · {d} spill",
                .{ tot / 10, tot % 10, spills },
                if (spills > 0) spl_st else ok_st,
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
            const wh = self.warehouses[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const idle = std.math.clamp(wh.idle_pct, 0, 100);
            const row_st = if (wh.spilling_remote)
                spl_st
            else if (idle >= self.warn_idle_pct)
                idl_st
            else
                ok_st;

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            rem = rows.rightFmt(
                rem,
                6,
                " {d}.{d}cr",
                .{ wh.credits_today_x10 / 10, wh.credits_today_x10 % 10 },
                row_st,
                buf,
            );
            if (self.show_idle_ratio) {
                rem = rows.rightFmt(
                    rem,
                    6,
                    " idl:{d}%",
                    .{idle},
                    if (idle >= self.warn_idle_pct) idl_st else meta,
                    buf,
                );
            }

            rem = rows.left(
                rem,
                if (wh.spilling_remote) "[!SPILL] " else if (idle >= self.warn_idle_pct) "[▲IDLE]  " else "[✓FIT]   ",
                row_st,
                buf,
            );
            if (self.show_size_tiers) {
                var tbuf: [16]u8 = undefined;
                const ttxt = std.fmt.bufPrint(&tbuf, "[{s}] ", .{wh.size_tier}) catch "";
                rem = rows.left(rem, ttxt, tir_st, buf);
            }
            rows.cut(
                rem,
                wh.warehouse_name,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "warehouse credits sums daily burn and flags remote storage spill" {
    var wc: WarehouseCredits = .{
        .warehouses = &.{
            .{ .warehouse_name = "WH_DBT_HOURLY", .size_tier = "L", .credits_today_x10 = 412, .idle_pct = 9, .spilling_remote = true },
            .{ .warehouse_name = "WH_BI_ADHOC", .size_tier = "S", .credits_today_x10 = 88, .idle_pct = 54 },
        },
    };
    try testing.expectEqual(@as(u64, 500), wc.totalCreditsX10());
    try testing.expectEqual(@as(usize, 1), wc.spillingCount());
    try testing.expect(wc.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), wc.selected);
    try testing.expect(wc.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), wc.takeResize());
    try testing.expect(wc.handleKey(.{ .code = .{ .char = 'i' } }));
    try testing.expect(!wc.show_idle_ratio);
    try testing.expect(wc.handleKey(.{ .code = .{ .char = 't' } }));
    try testing.expect(!wc.show_size_tiers);
    try testing.expect(wc.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), wc.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    wc.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, wc, "");
    try expectRender(testing.allocator, 1, 1, WarehouseCredits{}, "N");
}

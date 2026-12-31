//! `IrqMatrix`: hardware interrupts-by-CPU-core rate grid (`/proc/interrupts`)
//! highlighting skewed SMP affinity masks, total IRQ/s, and controller chip.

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

pub const IrqLineRow = struct {
    irq_id: []const u8,
    device_name: []const u8,
    chip_type: []const u8 = "PCI-MSI",
    core_rates: [4]u32 = .{ 0, 0, 0, 0 },
    skewed_affinity: bool = false,
};

pub const IrqMatrix = struct {
    title: []const u8 = "IRQ Affinity Matrix (CPU0..3)",
    lines: []const IrqLineRow = &.{},
    selected: usize = 0,
    rebalance_requested: ?usize = null,
    show_chip: bool = true,
    show_core_grid: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No hardware IRQ lines sampled",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    balanced_success_style: Style = Style.default.withFg(.green),
    skewed_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    hot_danger_style: Style = Style.default.withFg(.red).withBold(),
    irq_info_style: Style = Style.default.withFg(.cyan).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn skewedCount(self: IrqMatrix) usize {
        var count: usize = 0;
        for (self.lines) |ln| {
            if (ln.skewed_affinity) count += 1;
        }
        return count;
    }

    pub fn rowTotalRate(ln: IrqLineRow) u64 {
        var sum: u64 = 0;
        for (ln.core_rates) |cr| {
            sum +|= cr;
        }
        return sum;
    }

    pub fn takeRebalance(self: *IrqMatrix) ?usize {
        const req = self.rebalance_requested;
        self.rebalance_requested = null;
        return req;
    }

    pub fn handleKey(self: *IrqMatrix, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('c', .{})) {
            self.show_chip = !self.show_chip;
            return true;
        }
        if (key.matches('g', .{})) {
            self.show_core_grid = !self.show_core_grid;
            return true;
        }
        const n = self.lines.len;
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
            self.rebalance_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *IrqMatrix, event: MouseEvent, area: Rect) bool {
        const n = self.lines.len;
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
            if (next == cur) self.rebalance_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: IrqMatrix, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.lines.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const ok_st = self.balanced_success_style.over(self.style);
        const skw_st = self.skewed_warning_style.over(self.style);
        const hot_st = self.hot_danger_style.over(self.style);
        const irq_st = self.irq_info_style.over(self.style);
        const skews = self.skewedCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} IRQs | {d} skew",
                .{ n, skews },
                if (skews > 0) skw_st else ok_st,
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
            const ln = self.lines[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const tot = rowTotalRate(ln);
            const row_st = if (tot >= 20000 and ln.skewed_affinity)
                hot_st
            else if (ln.skewed_affinity)
                skw_st
            else
                ok_st;

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            rem = rows.rightFmt(rem, 6, " {d}/s", .{tot}, row_st, buf);

            if (self.show_core_grid) {
                var gbuf: [28]u8 = undefined;
                const gtxt = std.fmt.bufPrint(
                    &gbuf,
                    " [{d}:{d}:{d}:{d}]",
                    .{
                        @min(ln.core_rates[0], 9999),
                        @min(ln.core_rates[1], 9999),
                        @min(ln.core_rates[2], 9999),
                        @min(ln.core_rates[3], 9999),
                    },
                ) catch "";
                rem = rows.right(rem, gtxt, 6, row_st, buf);
            }

            if (self.show_chip and ln.chip_type.len > 0) {
                rem = rows.rightFmt(rem, 6, " {s}", .{ln.chip_type}, meta, buf);
            }

            var ibuf: [16]u8 = undefined;
            const itxt = std.fmt.bufPrint(&ibuf, "#{s} ", .{ln.irq_id}) catch "";
            rem = rows.left(rem, itxt, irq_st, buf);

            rows.cut(
                rem,
                ln.device_name,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "irq matrix counts skewed affinity lines and toggles chip and core grid" {
    var im: IrqMatrix = .{
        .lines = &.{
            .{ .irq_id = "129", .device_name = "nvme0q1", .chip_type = "MSI-X", .core_rates = .{ 820, 810, 790, 805 }, .skewed_affinity = false },
            .{ .irq_id = "144", .device_name = "eth0-rx0", .chip_type = "MSI-X", .core_rates = .{ 9800, 0, 0, 0 }, .skewed_affinity = true },
        },
    };
    try testing.expectEqual(@as(usize, 1), im.skewedCount());
    try testing.expect(im.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), im.selected);
    try testing.expect(im.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), im.takeRebalance());
    try testing.expect(im.handleKey(.{ .code = .{ .char = 'c' } }));
    try testing.expect(!im.show_chip);
    try testing.expect(im.handleKey(.{ .code = .{ .char = 'g' } }));
    try testing.expect(!im.show_core_grid);
    try testing.expect(im.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), im.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    im.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, im, "");
    try expectRender(testing.allocator, 1, 1, IrqMatrix{}, "N");
}

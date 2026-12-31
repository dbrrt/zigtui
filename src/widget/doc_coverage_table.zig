//! `DocCoverageTable`: module-by-module public doc-comment coverage bars
//! tallying documented items, missing docstrings, and broken doc examples.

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

pub const ModuleDocCoverage = struct {
    module: []const u8,
    documented: u16 = 0,
    missing: u16 = 0,
    broken_examples: u16 = 0,
};

pub const DocCoverageTable = struct {
    title: []const u8 = "Doc Coverage",
    modules: []const ModuleDocCoverage = &.{},
    selected: usize = 0,
    inspect_requested: ?usize = null,
    show_bars: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No public modules scanned",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    full_success_style: Style = Style.default.withFg(.green).withBold(),
    partial_warning_style: Style = Style.default.withFg(.yellow),
    broken_danger_style: Style = Style.default.withFg(.red).withBold(),
    mod_info_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn totalBroken(self: DocCoverageTable) u32 {
        var sum: u32 = 0;
        for (self.modules) |m| sum += m.broken_examples;
        return sum;
    }

    pub fn overallPercent(self: DocCoverageTable) u32 {
        var doc_sum: u64 = 0;
        var all_sum: u64 = 0;
        for (self.modules) |m| {
            doc_sum += m.documented;
            all_sum += @as(u64, m.documented) + @as(u64, m.missing);
        }
        if (all_sum == 0) return 100;
        return @intCast((doc_sum * 100) / all_sum);
    }

    pub fn takeInspect(self: *DocCoverageTable) ?usize {
        const i = self.inspect_requested;
        self.inspect_requested = null;
        return i;
    }

    pub fn handleKey(self: *DocCoverageTable, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('b', .{})) {
            self.show_bars = !self.show_bars;
            return true;
        }
        const n = self.modules.len;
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

    pub fn handleMouse(self: *DocCoverageTable, event: MouseEvent, area: Rect) bool {
        const n = self.modules.len;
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

    pub fn render(self: DocCoverageTable, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.modules.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const ful_st = self.full_success_style.over(self.style);
        const prt_st = self.partial_warning_style.over(self.style);
        const brk_st = self.broken_danger_style.over(self.style);
        const mod_st = self.mod_info_style.over(self.style);
        const trk_st = self.track_style.over(self.style);

        const brk_total = self.totalBroken();
        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            if (brk_total > 0) {
                hdr = rows.rightFmt(hdr, 6, "{d}% · {d} broken", .{ self.overallPercent(), brk_total }, brk_st, buf);
            } else {
                hdr = rows.rightFmt(hdr, 6, "{d}% documented", .{self.overallPercent()}, ful_st, buf);
            }
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const m = self.modules[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const total: u32 = @as(u32, m.documented) + @as(u32, m.missing);
            const pct: u32 = if (total == 0) 100 else (@as(u32, m.documented) * 100) / total;
            const p_st = if (m.broken_examples > 0) brk_st else if (pct >= 90) ful_st else prt_st;

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (m.broken_examples > 0) {
                rem = rows.rightFmt(rem, 6, " [!{d}ex]", .{m.broken_examples}, brk_st, buf);
            } else {
                rem = rows.rightFmt(rem, 6, "   [OK]", .{}, ful_st, buf);
            }
            rem = rows.rightFmt(rem, 6, " {d:>3}% ({d}/{d})", .{ pct, m.documented, total }, p_st, buf);

            var mbuf: [24]u8 = undefined;
            const mtxt = std.fmt.bufPrint(&mbuf, "{s:<12} ", .{m.module}) catch m.module;
            rem = rows.left(
                rem,
                mtxt,
                if (is_sel) self.selected_style.over(self.style) else mod_st,
                buf,
            );

            if (self.show_bars and rem.width >= 4) {
                const bar_w: u16 = @min(rem.width, 12);
                const filled: u16 = if (total == 0) bar_w else @intCast(@min((@as(u32, m.documented) * bar_w) / total, bar_w));
                var bx: u16 = 0;
                while (bx < bar_w) : (bx += 1) {
                    _ = buf.setCell(
                        rem.x + bx,
                        y,
                        if (bx < filled) "█" else "░",
                        if (bx < filled) p_st else trk_st,
                    );
                }
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "doc coverage table computes overall percentage and broken example totals" {
    var dc: DocCoverageTable = .{
        .modules = &.{
            .{ .module = "sauce", .documented = 18, .missing = 2, .broken_examples = 0 },
            .{ .module = "stock", .documented = 12, .missing = 8, .broken_examples = 2 },
            .{ .module = "pastry", .documented = 15, .missing = 0, .broken_examples = 0 },
        },
    };
    try testing.expectEqual(@as(u32, 2), dc.totalBroken());
    try testing.expectEqual(@as(u32, 81), dc.overallPercent());
    try testing.expect(dc.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), dc.selected);
    try testing.expect(dc.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), dc.takeInspect());
    try testing.expect(dc.handleKey(.{ .code = .{ .char = 'b' } }));
    try testing.expect(!dc.show_bars);
    try testing.expect(dc.handleMouse(.{ .col = 6, .row = 3, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 2), dc.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    dc.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, dc, "");
    try expectRender(testing.allocator, 1, 1, DocCoverageTable{}, "N");
}

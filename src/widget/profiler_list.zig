//! `ProfilerList`: hot functions from a CPU profile with self and inclusive
//! sample percentages, an inline share bar, and `s` or Tab to switch metrics.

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

pub const ProfileSymbol = struct {
    name: []const u8,
    module: []const u8 = "",
    self_samples: u64 = 0,
    total_samples: u64 = 0,
};

pub const ProfilerList = struct {
    symbols: []const ProfileSymbol = &.{},
    /// Total profile samples; when zero, derived from the symbols.
    total_samples: u64 = 0,
    metric: enum { self, total } = .self,
    selected: usize = 0,
    offset: usize = 0,
    picked: ?usize = null,
    focused: bool = true,
    style: Style = .{},
    hot_style: Style = Style.default.withFg(.red).withBold(),
    bar_style: Style = Style.default.withFg(.yellow),
    track_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Function the user asked to jump to, once.
    pub fn takePicked(self: *ProfilerList) ?usize {
        return rows.take(&self.picked);
    }

    fn hasHeader(area: Rect) bool {
        return area.height > 1;
    }

    fn listRect(area: Rect) Rect {
        return if (hasHeader(area)) rows.below(area, 1) else area;
    }

    fn sampleBase(self: ProfilerList) u64 {
        if (self.total_samples > 0) return self.total_samples;
        var sum_self: u64 = 0;
        var max_tot: u64 = 0;
        for (self.symbols) |sym| {
            sum_self +|= sym.self_samples;
            max_tot = @max(max_tot, sym.total_samples);
        }
        return @max(sum_self, max_tot);
    }

    fn ratio(count: u64, denom: u64) f64 {
        if (denom == 0) return 0;
        return std.math.clamp(@as(f64, @floatFromInt(count)) / @as(f64, @floatFromInt(denom)), 0, 1);
    }

    fn fmtPct(part: f64, out: *[16]u8) []const u8 {
        const pct = part * 100;
        if (pct >= 99.95) return std.fmt.bufPrint(out, "{d:>3.0}%", .{pct}) catch "100%";
        return std.fmt.bufPrint(out, "{d:>4.1}%", .{pct}) catch "0.0%";
    }

    /// Tab or `s` switches the bar metric between self and total samples, and
    /// Enter picks the selected function.
    pub fn handleKey(self: *ProfilerList, key: Key, area: Rect) bool {
        if (!self.focused) return false;
        if (key.is(.tab) or key.matches('s', .{})) {
            self.metric = if (self.metric == .self) .total else .self;
            return true;
        }
        return rows.pickKey(self, key, "picked", self.symbols.len, listRect(area).height);
    }

    /// Clicking the header switches metric, a double click picks a function,
    /// and the wheel scrolls.
    pub fn handleMouse(self: *ProfilerList, event: MouseEvent, area: Rect) bool {
        if (!area.contains(event.position())) return false;
        if (hasHeader(area) and event.row == area.y and event.isLeft(.press)) {
            self.metric = if (self.metric == .self) .total else .self;
            return true;
        }
        return rows.pickMouse(self, event, "picked", listRect(area), self.symbols.len);
    }

    pub fn render(self: ProfilerList, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const denom = self.sampleBase();
        const meta = self.meta_style.over(self.style);

        if (hasHeader(area)) {
            var head = rows.rowRect(area, 0);
            head = rows.column(head, if (self.metric == .self) "▼self" else " self", 5, if (self.metric == .self) self.style else meta, buf);
            head = rows.column(head, if (self.metric == .total) "▼tot" else "total", 5, if (self.metric == .total) self.style else meta, buf);
            if (head.width >= 16) head = rows.column(head, "share", 6, meta, buf);
            if (denom > 0) {
                var num_buf: [32]u8 = undefined;
                head = rows.rightFmt(head, 6, "{s} samples", .{format.compact(@floatFromInt(denom), &num_buf)}, meta, buf);
            }
            rows.cut(head, "symbol", meta, buf);
        }
        if (self.symbols.len == 0) return;

        var it = rows.visible(self, self.symbols.len, listRect(area));
        while (it.next()) |row| {
            const sym = self.symbols[row.index];
            const base = rows.start(self, row.rect, row.index == @min(self.selected, self.symbols.len - 1), buf);
            const row_meta = self.meta_style.over(base);
            const self_p = ratio(sym.self_samples, denom);
            const tot_p = ratio(sym.total_samples, denom);
            const active_p = if (self.metric == .self) self_p else tot_p;
            const bar_st = (if (active_p >= 0.4) self.hot_style else self.bar_style).over(base);

            var s_buf: [16]u8 = undefined;
            var t_buf: [16]u8 = undefined;
            var rest = rows.number(row.rect, fmtPct(self_p, &s_buf), 5, if (self.metric == .self) bar_st else row_meta, buf);
            rest = rows.number(rest, fmtPct(tot_p, &t_buf), 5, if (self.metric == .total) bar_st else row_meta, buf);
            if (rest.width >= 16) {
                rows.bar(rows.first(rest, 6), active_p, bar_st, self.track_style.over(base), buf);
                rest = rows.skip(rest, 7);
            }
            if (sym.module.len > 0) rest = rows.right(rest, sym.module, 8, row_meta, buf);
            rows.cut(rest, sym.name, base, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "profiler percentages, inline bars and metric switch" {
    var prof: ProfilerList = .{
        .total_samples = 1_000,
        .symbols = &.{
            .{ .name = "simmerBroth", .module = "kitchen", .self_samples = 500, .total_samples = 800 },
            .{ .name = "sliceScallion", .module = "prep", .self_samples = 200, .total_samples = 300 },
        },
    };
    try expectRender(testing.allocator, 46, 3, prof,
        \\▼self total share  symbol           1k samples
        \\50.0% 80.0% ━━━─── simmerBroth         kitchen
        \\20.0% 30.0% ━───── sliceScallion          prep
    );
    const area: Rect = .init(0, 0, 46, 3);
    try testing.expect(prof.handleKey(.{ .code = .{ .char = 's' } }, area));
    try testing.expectEqual(.total, prof.metric);
    try expectRender(testing.allocator, 0, 0, prof, "");
    try expectRender(testing.allocator, 1, 1, prof, "5");
}

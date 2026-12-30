//! `CostTicker`: live session spend against a budget, with token throughput
//! and prompt-cache hit rate.

const Block = @import("block.zig").Block;
const BorderSet = @import("block.zig").BorderSet;
const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const format = @import("../format.zig");
const geometry = @import("../geometry.zig");
const rich = @import("../rich.zig");
const style_mod = @import("../style.zig");
const text = @import("../text.zig");

const Buffer = buffer_mod.Buffer;
const Content = rich.Content;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const CostTicker = struct {
    title: []const u8 = "Spend",
    currency: []const u8 = "$",
    spent: f64 = 0,
    /// Optional spending cap; `0` disables budget percentage and gauge.
    budget: f64 = 0,
    tokens_per_sec: f64 = 0,
    cache_hit_pct: u8 = 0,
    /// Budget percentage at which `!` warning appears.
    warning_pct: u8 = 80,
    show_bar: bool = true,
    show_cache: bool = true,
    borders: BorderSet = .rounded,
    style: Style = .{},
    title_style: Style = Style.default.withBold(),
    value_style: Style = Style.default.withBold(),
    meta_style: Style = Style.default.withDim(),
    bar_style: Style = Style.default.withFg(.green),
    warning_style: Style = Style.default.withFg(.yellow).withBold(),
    danger_style: Style = Style.default.withFg(.red).withBold(),
    border_style: Style = Style.default.withDim(),

    fn clean(v: f64) f64 {
        if (!std.math.isFinite(v) or v <= 0) return 0;
        return @min(v, 999_999.99);
    }

    /// Percentage of `budget` spent, capped at 999.
    pub fn percent(self: CostTicker) u16 {
        const b = clean(self.budget);
        if (b <= 0) return 0;
        const pct = clean(self.spent) / b * 100.0;
        if (!std.math.isFinite(pct) or pct <= 0) return 0;
        return @intFromFloat(@min(@round(pct), 999.0));
    }

    fn statusStyle(self: *const CostTicker, pct: u16) Style {
        if (clean(self.budget) > 0) {
            if (pct >= 100) return self.danger_style.over(self.style);
            if (pct >= self.warning_pct) return self.warning_style.over(self.style);
        }
        return self.value_style.over(self.style);
    }

    fn barColorStyle(self: *const CostTicker, pct: u16) Style {
        if (pct >= 100) return self.danger_style.over(self.style);
        if (pct >= self.warning_pct) return self.warning_style.over(self.style);
        return self.bar_style.over(self.style);
    }

    pub fn render(self: CostTicker, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        const spent = clean(self.spent);
        const budget = clean(self.budget);
        const tps = clean(self.tokens_per_sec);
        const pct = self.percent();
        const mark: []const u8 = if (budget > 0 and pct >= 100) "✗ " else if (budget > 0 and pct >= self.warning_pct) "! " else "";

        if (area.height <= 2) {
            buf.fill(area, " ", self.style);
            self.renderSingleRow(.init(area.x, area.y, area.width, 1), spent, budget, tps, pct, mark, true, buf);
            if (self.show_bar and budget > 0 and area.height == 2) {
                self.renderGauge(.init(area.x, area.y + 1, area.width, 1), pct, buf);
            }
            return;
        }

        const frame: Block = .{
            .title = self.title,
            .borders = self.borders,
            .style = self.border_style.over(self.style),
            .title_style = self.title_style.over(self.style),
        };
        frame.render(area, buf);
        const inner = frame.innerArea(area);
        if (inner.isEmpty()) return;
        buf.fill(inner, " ", self.style);

        const bar_rows: u16 = @intFromBool(self.show_bar and budget > 0 and inner.height >= 2);
        const has_meta_row = inner.height > 1 + bar_rows;
        self.renderSingleRow(.init(inner.x, inner.y, inner.width, 1), spent, budget, tps, pct, mark, !has_meta_row, buf);
        var y = inner.y + 1;
        if (bar_rows > 0) {
            self.renderGauge(.init(inner.x, y, inner.width, 1), pct, buf);
            y += 1;
        }
        if (y < inner.bottom()) {
            self.renderMetaRow(.init(inner.x, y, inner.width, 1), tps, buf);
        }
    }

    fn renderSingleRow(self: *const CostTicker, row: Rect, spent: f64, budget: f64, tps: f64, pct: u16, mark: []const u8, inline_meta: bool, buf: *Buffer) void {
        var cost_buf: [96]u8 = undefined;
        const cost = if (budget > 0)
            std.fmt.bufPrint(&cost_buf, "{s}{s}{d:.2} / {s}{d:.2}", .{ mark, self.currency, spent, self.currency, budget }) catch ""
        else
            std.fmt.bufPrint(&cost_buf, "{s}{d:.2}", .{ self.currency, spent }) catch "";
        const x = buf.setString(row.x, row.y, cost, row.width, self.statusStyle(pct));

        var right_buf: [96]u8 = undefined;
        var tps_buf: [32]u8 = undefined;
        const compact_tps = format.compact(tps, &tps_buf);
        const tail = if (inline_meta) blk: {
            if (self.show_cache and tps > 0)
                break :blk std.fmt.bufPrint(&right_buf, "{s} tok/s · {d}% cache", .{ compact_tps, @min(self.cache_hit_pct, 100) }) catch ""
            else if (tps > 0)
                break :blk std.fmt.bufPrint(&right_buf, "{s} tok/s", .{compact_tps}) catch ""
            else if (self.show_cache)
                break :blk std.fmt.bufPrint(&right_buf, "{d}% cache", .{@min(self.cache_hit_pct, 100)}) catch ""
            else
                break :blk "";
        } else if (budget > 0)
            std.fmt.bufPrint(&right_buf, "{d}%", .{pct}) catch ""
        else
            "";

        const tw = text.width(tail);
        if (tw > 0 and x +| 1 +| tw <= row.right()) {
            _ = buf.setString(row.right() - tw, row.y, tail, tw, self.meta_style.over(self.style));
        }
    }

    fn renderGauge(self: *const CostTicker, row: Rect, pct: u16, buf: *Buffer) void {
        if (row.isEmpty()) return;
        const clamped = @min(pct, 100);
        const filled: u16 = @intCast((@as(u32, row.width) * clamped + 50) / 100);
        const fill_st = self.barColorStyle(pct);
        const empty_st = self.meta_style.over(self.style);
        var x: u16 = 0;
        while (x < row.width) : (x += 1) {
            const glyph = if (x < filled) "━" else "─";
            const st = if (x < filled) fill_st else empty_st;
            _ = buf.setString(row.x + x, row.y, glyph, 1, st);
        }
    }

    fn renderMetaRow(self: *const CostTicker, row: Rect, tps: f64, buf: *Buffer) void {
        var tps_buf: [32]u8 = undefined;
        var line_buf: [96]u8 = undefined;
        const compact_tps = format.compact(tps, &tps_buf);
        const line = if (self.show_cache)
            std.fmt.bufPrint(&line_buf, "{s} tok/s · {d}% cache", .{ compact_tps, @min(self.cache_hit_pct, 100) }) catch ""
        else
            std.fmt.bufPrint(&line_buf, "{s} tok/s", .{compact_tps}) catch "";
        (Content{ .text = line }).draw(row, buf, self.meta_style.over(self.style), .left, "…");
    }
};

const testing = std.testing;

test "cost ticker computes budget percentage and handles non-finite numbers" {
    const ticker: CostTicker = .{ .spent = 1.25, .budget = 5.0, .tokens_per_sec = 84.2, .cache_hit_pct = 72 };
    try testing.expectEqual(25, ticker.percent());

    const nan_ticker: CostTicker = .{ .spent = std.math.nan(f64), .budget = std.math.inf(f64), .tokens_per_sec = -10 };
    try testing.expectEqual(0, nan_ticker.percent());

    for ([_]u16{ 0, 1, 5, 18, 40 }) |w| {
        for ([_]u16{ 0, 1, 2, 4, 5 }) |h| {
            var buf = try Buffer.init(testing.allocator, .init(0, 0, w, h));
            defer buf.deinit();
            ticker.render(buf.area, &buf);
            nan_ticker.render(buf.area, &buf);
        }
    }
}

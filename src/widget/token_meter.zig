//! `TokenMeter`: how much of a model's context window is used, broken down by
//! part.
//!
//! Each part gets its own shade character (`█`, `▓`, `▒`, `░`) so the split
//! stays clear without colors.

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

pub const TokenPart = struct {
    label: []const u8,
    tokens: u64,
    /// Single-cell fill glyph; empty picks from `█`, `▓`, `▒`, `░`.
    symbol: []const u8 = "",
    style: ?Style = null,
};

const default_shades = [_][]const u8{ "█", "▓", "▒", "░" };

pub const TokenMeter = struct {
    title: []const u8 = "Context",
    parts: []const TokenPart = &.{},
    limit: u64 = 128_000,
    /// Percentage at which the warning mark `!` appears.
    warning_pct: u8 = 80,
    show_legend: bool = true,
    style: Style = .{},
    title_style: Style = Style.default.withBold(),
    meta_style: Style = Style.default.withDim(),
    bar_style: Style = Style.default.withFg(.cyan),
    unfilled_style: Style = Style.default.withDim(),
    warning_style: Style = Style.default.withFg(.yellow).withBold(),
    danger_style: Style = Style.default.withFg(.red).withBold(),
    unfilled_symbol: []const u8 = "·",

    /// Total tokens across all parts, saturating on overflow.
    pub fn used(self: TokenMeter) u64 {
        var sum: u64 = 0;
        for (self.parts) |p| sum +|= p.tokens;
        return sum;
    }

    /// Percentage of `limit` used, capped at 999.
    pub fn percent(self: TokenMeter) u16 {
        if (self.limit == 0) return 0;
        const pct = @as(u128, self.used()) * 100 / self.limit;
        return @intCast(@min(pct, 999));
    }

    fn shadeOf(part: TokenPart, index: usize) []const u8 {
        if (part.symbol.len > 0 and text.width(part.symbol) == 1) return part.symbol;
        return default_shades[index % default_shades.len];
    }

    fn statusStyle(self: *const TokenMeter, pct: u16) Style {
        if (self.limit > 0 and self.used() > self.limit or pct >= 100) return self.danger_style.over(self.style);
        if (pct >= self.warning_pct) return self.warning_style.over(self.style);
        return self.meta_style.over(self.style);
    }

    pub fn render(self: TokenMeter, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);

        const total = self.used();
        const pct = self.percent();
        const over = self.limit > 0 and total > self.limit or pct >= 100;
        const warn = !over and pct >= self.warning_pct;
        const mark: []const u8 = if (over) "✗ " else if (warn) "! " else "";

        if (area.height == 1) {
            self.renderCompact(area, total, pct, mark, buf);
            return;
        }

        // Row 0: Title on the left, `48k / 128k (38%)` on the right.
        const head: Rect = .init(area.x, area.y, area.width, 1);
        var used_buf: [32]u8 = undefined;
        var lim_buf: [32]u8 = undefined;
        var summary_buf: [96]u8 = undefined;
        const summary = std.fmt.bufPrint(
            &summary_buf,
            "{s}{s} / {s} ({d}%)",
            .{ mark, format.compact(@floatFromInt(total), &used_buf), format.compact(@floatFromInt(self.limit), &lim_buf), pct },
        ) catch "";
        const sw = @min(text.width(summary), head.width);
        const right = head.right() - sw;
        if (sw > 0) _ = buf.setString(right, head.y, summary, sw, self.statusStyle(pct));
        if (right > head.x) {
            (Content{ .text = self.title }).draw(.init(head.x, head.y, right -| head.x -| 1, 1), buf, self.title_style.over(self.style), .left, "…");
        }

        // Row 1: Segmented bar.
        self.renderBar(.init(area.x, area.y + 1, area.width, 1), buf);

        // Row 2: Legend when requested and there is room.
        if (self.show_legend and area.height >= 3 and self.parts.len > 0) {
            self.renderLegend(.init(area.x, area.y + 2, area.width, 1), buf);
        }
    }

    fn renderCompact(self: *const TokenMeter, row: Rect, total: u64, pct: u16, mark: []const u8, buf: *Buffer) void {
        var used_buf: [32]u8 = undefined;
        var summary_buf: [64]u8 = undefined;
        const summary = std.fmt.bufPrint(&summary_buf, " {s}{s} {d}%", .{ mark, format.compact(@floatFromInt(total), &used_buf), pct }) catch "";
        const sw = @min(text.width(summary), row.width);
        if (sw > 0) _ = buf.setString(row.right() - sw, row.y, summary, sw, self.statusStyle(pct));
        if (row.width > sw) self.renderBar(.init(row.x, row.y, row.width - sw, 1), buf);
    }

    fn renderBar(self: *const TokenMeter, row: Rect, buf: *Buffer) void {
        if (row.isEmpty()) return;
        const denom = @max(self.limit, self.used());
        var x = row.x;
        var cumulative: u128 = 0;
        var drawn: u16 = 0;
        if (denom > 0) {
            for (self.parts, 0..) |part, i| {
                if (part.tokens == 0) continue;
                cumulative += part.tokens;
                const target: u16 = @intCast(@min(@as(u128, row.width), (cumulative * row.width + denom / 2) / denom));
                const cells = target -| drawn;
                const st = (part.style orelse self.bar_style).over(self.style);
                const glyph = shadeOf(part, i);
                var c: u16 = 0;
                while (c < cells and x < row.right()) : (c += 1) {
                    _ = buf.setString(x, row.y, glyph, 1, st);
                    x += 1;
                }
                drawn = target;
            }
        }
        while (x < row.right()) : (x += 1) {
            _ = buf.setString(x, row.y, self.unfilled_symbol, 1, self.unfilled_style.over(self.style));
        }
    }

    fn renderLegend(self: *const TokenMeter, row: Rect, buf: *Buffer) void {
        var x = row.x;
        for (self.parts, 0..) |part, i| {
            var tok_buf: [32]u8 = undefined;
            var entry_buf: [64]u8 = undefined;
            const label = std.fmt.bufPrint(&entry_buf, "{s} {s}", .{ part.label, format.compact(@floatFromInt(part.tokens), &tok_buf) }) catch part.label;
            // One that does not fit would show a wrong number. The first is cut
            // rather than left out.
            const gap: u16 = if (i > 0) 2 else 0;
            if (i > 0 and x +| gap +| 2 +| text.width(label) > row.right()) break;
            x += gap;
            const st = (part.style orelse self.bar_style).over(self.style);
            x = buf.setString(x, row.y, shadeOf(part, i), row.right() - x, st);
            if (x >= row.right()) break;
            x += 1;
            if (x >= row.right()) break;
            x = buf.setString(x, row.y, label, row.right() - x, self.meta_style.over(self.style));
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "token meter shows segmented bar and legend" {
    const meter: TokenMeter = .{
        .limit = 100_000,
        .parts = &.{
            .{ .label = "sys", .tokens = 20_000 },
            .{ .label = "chat", .tokens = 30_000 },
        },
    };
    try testing.expectEqual(50_000, meter.used());
    try testing.expectEqual(50, meter.percent());
    try expectRender(testing.allocator, 30, 3, meter,
        \\Context       50k / 100k (50%)
        \\██████▓▓▓▓▓▓▓▓▓···············
        \\█ sys 20k  ▓ chat 30k
    );
}

test "warning and overflow marks" {
    var meter: TokenMeter = .{
        .limit = 1000,
        .parts = &.{.{ .label = "in", .tokens = 850 }},
        .show_legend = false,
    };
    try expectRender(testing.allocator, 28, 2, meter,
        \\Context     ! 850 / 1k (85%)
        \\████████████████████████····
    );
    meter.parts = &.{.{ .label = "in", .tokens = 1200 }};
    try expectRender(testing.allocator, 28, 2, meter,
        \\Context   ✗ 1.2k / 1k (120%)
        \\████████████████████████████
    );
}

test "a part that does not fit is left out of the legend" {
    const meter: TokenMeter = .{ .limit = 100, .parts = &.{ .{ .label = "sys", .tokens = 50 }, .{ .label = "chat", .tokens = 25 } } };
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 16, 3));
    defer buf.deinit();
    meter.render(buf.area, &buf);
    const last = try @import("../testing.zig").rowText(testing.allocator, &buf, 2);
    defer testing.allocator.free(last);
    try testing.expectEqualStrings("█ sys 50", std.mem.trimEnd(u8, last, " "));
}

test "every size" {
    const meter: TokenMeter = .{
        .limit = 128_000,
        .parts = &.{ .{ .label = "system", .tokens = 12_000 }, .{ .label = "tools", .tokens = 34_000 } },
    };
    for (0..20) |w| for (0..5) |h| {
        var buf = try Buffer.init(testing.allocator, .init(0, 0, @intCast(w), @intCast(h)));
        defer buf.deinit();
        meter.render(buf.area, &buf);
    };
}

//! `ErrorBudget`: how much of the errors a goal allows are used up, next to
//! how much of the time is over.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const format = @import("../format.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const ErrorBudget = struct {
    name: []const u8 = "",
    /// The share that has to succeed, such as 0.999.
    goal: f64 = 0.999,
    good: u64 = 0,
    total: u64 = 0,
    /// How much of the period is over, 0 to 1.
    elapsed: f64 = 0,
    /// Such as `30 days`.
    period: []const u8 = "",
    style: Style = .{},
    name_style: Style = Style.default.withBold(),
    good_style: Style = Style.default.withFg(.green),
    warning_style: Style = Style.default.withFg(.yellow),
    danger_style: Style = Style.default.withFg(.red),
    meta_style: Style = Style.default.withDim(),

    /// The part that is used, more than 1 when the goal is missed.
    pub fn spent(self: ErrorBudget) f64 {
        if (self.total == 0) return 0;
        const total: f64 = @floatFromInt(self.total);
        const bad: f64 = @floatFromInt(self.total -| self.good);
        const allowed = total * (1 - std.math.clamp(self.goal, 0, 1));
        if (allowed <= 0) return if (bad > 0) std.math.inf(f64) else 0;
        return bad / allowed;
    }

    /// How fast it is used. Above 1 it does not last for the period.
    pub fn burnRate(self: ErrorBudget) f64 {
        return if (self.elapsed > 0) self.spent() / @min(self.elapsed, 1) else 0;
    }

    pub fn render(self: ErrorBudget, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const used = self.spent();
        const rate = self.burnRate();
        const verdict: []const u8, const color = if (used >= 1)
            .{ "✗ missed", self.danger_style }
        else if (rate > 1)
            .{ "! too fast", self.warning_style }
        else
            .{ "✓ on track", self.good_style };
        const st = color.over(self.style);
        const meta = self.meta_style.over(self.style);
        var rest = rows.right(rows.rowRect(area, 0), verdict, 6, st, buf);
        rest = rows.left(rest, self.name, self.name_style.over(self.style), buf);
        _ = rows.leftFmt(rest, "  {d}%", .{@round(self.goal * 1e6) / 1e4}, meta, buf);
        if (area.height < 2) return;

        const labels = 7;
        rest = rows.column(rows.rowRect(area, 1), "budget", labels, meta, buf);
        rest = rows.rightFmt(rest, 4, "{s}{d:.0}%", .{ if (used > 9.99) ">" else "", @floor(@min(used, 9.99) * 100 + 1e-6) }, st, buf);
        const width = rest.width;
        rows.bar(rest, used, st, meta, buf);
        if (area.height > 2) {
            rest = rows.column(rows.rowRect(area, 2), "time", labels, meta, buf);
            const over = std.math.clamp(self.elapsed, 0, 1);
            rows.bar(rows.first(rest, width), if (over >= 0) over else 0, self.style, meta, buf);
            _ = rows.leftFmt(rows.skip(rest, width + 1), "{d:.0}%", .{@floor(if (over >= 0) over * 100 + 1e-6 else 0)}, self.style, buf);
        }
        if (area.height < 4) return;
        const row = rows.rowRect(area, area.height - 1);
        var scratch: [32]u8 = undefined;
        const bad: f64 = @floatFromInt(self.total -| self.good);
        rest = rows.leftFmt(row, "{s} errors, {d:.1}× the pace", .{ format.compact(bad, &scratch), @min(rate, 999) }, meta, buf);
        if (self.period.len > 0) _ = rows.right(rest, self.period, 0, meta, buf);
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "a pace that does not last" {
    const budget: ErrorBudget = .{ .name = "orders", .goal = 0.99, .good = 9950, .total = 10_000, .elapsed = 0.25, .period = "30 days" };
    try testing.expectApproxEqAbs(0.5, budget.spent(), 0.001);
    try testing.expectApproxEqAbs(2.0, budget.burnRate(), 0.001);
    try expectRender(testing.allocator, 36, 4, budget,
        \\orders  99%               ! too fast
        \\budget  ━━━━━━━━━━━━──────────── 50%
        \\time    ━━━━━━────────────────── 25%
        \\50 errors, 2.0× the pace     30 days
    );
}

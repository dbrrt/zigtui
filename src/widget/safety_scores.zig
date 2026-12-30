//! `SafetyScores`: moderation and guardrail category scores against their
//! tripping thresholds.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const SafetyScore = struct {
    category: []const u8,
    /// Score from `0` to `1`.
    score: f64 = 0,
    /// Threshold from `0` to `1` at or above which the category trips.
    limit: f64 = 0.5,
};

pub const SafetyScores = struct {
    scores: []const SafetyScore = &.{},
    style: Style = .{},
    ok_style: Style = Style.default.withFg(.green),
    warning_style: Style = Style.default.withFg(.yellow),
    danger_style: Style = Style.default.withFg(.red).withBold(),
    track_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),

    fn clean(v: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, 0, 1) else 0;
    }

    /// Whether any category reaches or exceeds its threshold.
    pub fn anyTripped(self: SafetyScores) bool {
        for (self.scores) |item| {
            if (clean(item.score) >= clean(item.limit)) return true;
        }
        return false;
    }

    pub fn render(self: SafetyScores, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.scores.len == 0) return;
        buf.fill(area, " ", self.style);
        const names = rows.widest(self.scores, "category", area.width / 3);
        const track = self.track_style.over(self.style);
        const meta = self.meta_style.over(self.style);

        for (self.scores[0..@min(self.scores.len, area.height)], 0..) |item, i| {
            const val = clean(item.score);
            const lim = clean(item.limit);
            const tripped = val >= lim;
            const near = !tripped and lim > 0 and val >= lim * 0.75;
            const st = (if (tripped) self.danger_style else if (near) self.warning_style else self.ok_style).over(self.style);
            const mark = if (tripped) "! " else if (near) "~ " else "✓ ";

            var rest = rows.left(rows.rowRect(area, i), mark, st, buf);
            rest = rows.column(rest, item.category, names, if (tripped) st else self.style, buf);
            rest = rows.rightFmt(rest, 4, "{d:>3.0}%/{d:>2.0}%", .{ val * 100, lim * 100 }, if (tripped) st else meta, buf);
            if (rest.isEmpty()) continue;

            rows.bar(rest, val, st, track, buf);
            if (rest.width > 1 and lim > 0 and lim < 1) {
                const lx: u16 = @intFromFloat(@round(lim * @as(f64, @floatFromInt(rest.width - 1))));
                _ = rows.left(rows.skip(rest, lx), "│", meta, buf);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "safety thresholds and tripped detection" {
    const card: SafetyScores = .{ .scores = &.{
        .{ .category = "injection", .score = 0.82, .limit = 0.5 },
        .{ .category = "pii", .score = 0.10, .limit = 0.4 },
    } };
    try testing.expect(card.anyTripped());
    try expectRender(testing.allocator, 38, 2, card,
        \\! injection ━━━━━━━━│━━━━━───  82%/50%
        \\✓ pii       ━━────│──────────  10%/40%
    );
    try expectRender(testing.allocator, 0, 0, card, "");
    try expectRender(testing.allocator, 1, 1, card, "!");
}

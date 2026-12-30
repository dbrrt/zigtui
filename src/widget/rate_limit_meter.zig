//! `RateLimitMeter`: API token-bucket and sliding-window quota bars with
//! remaining capacity, reset timer, and throttled rejection counts.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const format = @import("../format.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const RateBucket = struct {
    name: []const u8,
    remaining: u64 = 0,
    limit: u64 = 100,
    reset_ms: u64 = 0,
    throttled: u32 = 0,
};

pub const RateLimitMeter = struct {
    buckets: []const RateBucket = &.{},
    show_throttled: bool = true,
    style: Style = .{},
    success_style: Style = Style.default.withFg(.green),
    warning_style: Style = Style.default.withFg(.yellow),
    danger_style: Style = Style.default.withFg(.red).withBold(),
    unfilled_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),

    pub fn render(self: RateLimitMeter, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.buckets.len == 0) return;
        buf.fill(area, " ", self.style);

        const names = rows.widest(self.buckets, "name", area.width / 3);
        const track = self.unfilled_style.over(self.style);
        const meta = self.meta_style.over(self.style);

        for (self.buckets[0..@min(self.buckets.len, area.height)], 0..) |b, i| {
            const rem = @min(b.remaining, b.limit);
            const share = if (b.limit > 0)
                std.math.clamp(@as(f64, @floatFromInt(rem)) / @as(f64, @floatFromInt(b.limit)), 0, 1)
            else
                0;

            const bar_st = if (rem == 0 or share <= 0.1 or b.throttled > 0)
                self.danger_style.over(self.style)
            else if (share <= 0.25)
                self.warning_style.over(self.style)
            else
                self.success_style.over(self.style);

            var rest = rows.column(rows.rowRect(area, i), b.name, names, self.style, buf);

            if (self.show_throttled and b.throttled > 0) {
                var thr_buf: [32]u8 = undefined;
                rest = rows.rightFmt(
                    rest,
                    6,
                    "!{s} 429",
                    .{format.compact(@floatFromInt(b.throttled), &thr_buf)},
                    self.danger_style.over(self.style),
                    buf,
                );
            }
            if (b.reset_ms > 0) {
                var d_buf: [32]u8 = undefined;
                rest = rows.right(rest, format.duration(b.reset_ms, &d_buf), 6, meta, buf);
            }

            var r_buf: [32]u8 = undefined;
            var l_buf: [32]u8 = undefined;
            rest = rows.rightFmt(
                rest,
                6,
                "{s}/{s}",
                .{
                    format.compact(@floatFromInt(rem), &r_buf),
                    format.compact(@floatFromInt(b.limit), &l_buf),
                },
                bar_st,
                buf,
            );
            if (!rest.isEmpty()) rows.bar(rest, share, bar_st, track, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "rate limit meter draws remaining share, reset countdown and 429s" {
    const meter: RateLimitMeter = .{
        .buckets = &.{
            .{ .name = "orders", .remaining = 750, .limit = 1000, .reset_ms = 18_000 },
            .{ .name = "refund", .remaining = 0, .limit = 50, .reset_ms = 42_000, .throttled = 12 },
        },
    };
    try expectRender(testing.allocator, 48, 2, meter,
        \\orders ━━━━━━━━━━━━━━━━━━━━━━━─────── 750/1k 18s
        \\refund ──────────────────────── 0/50 42s !12 429
    );
    try expectRender(testing.allocator, 0, 0, meter, "");
    try expectRender(testing.allocator, 1, 1, meter, "");
}

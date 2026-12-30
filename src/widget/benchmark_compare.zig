//! `BenchmarkCompare`: two runs of the same benchmarks, with how much each
//! one gained or lost, and whether that is more than noise.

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

pub const BenchmarkResult = struct {
    name: []const u8,
    before: f64,
    after: f64,
    /// How far runs are apart by chance, as a part of the value.
    noise: f64 = 0,
};

pub const BenchmarkCompare = struct {
    results: []const BenchmarkResult = &.{},
    unit: []const u8 = "ms",
    /// For throughput and the like.
    more_is_better: bool = false,
    selected: usize = 0,
    offset: usize = 0,
    focused: bool = true,
    style: Style = .{},
    better_style: Style = Style.default.withFg(.green),
    worse_style: Style = Style.default.withFg(.red),
    same_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Verdict = enum { better, worse, same };

    /// How much `after` differs, as a part of `before`.
    pub fn change(result: BenchmarkResult) f64 {
        const part = (result.after - result.before) / @abs(result.before);
        return if (std.math.isFinite(part)) part else 0;
    }

    pub fn verdict(self: BenchmarkCompare, result: BenchmarkResult) Verdict {
        const part = change(result);
        if (part == 0 or @abs(part) <= result.noise) return .same;
        return if ((part > 0) == self.more_is_better) .better else .worse;
    }

    /// The arrow and paging keys move.
    pub fn handleKey(self: *BenchmarkCompare, key: Key, area: Rect) bool {
        return self.focused and rows.handleKey(self, key, self.results.len, area.height);
    }

    /// A click selects and the wheel scrolls.
    pub fn handleMouse(self: *BenchmarkCompare, event: MouseEvent, area: Rect) bool {
        return rows.handleMouse(self, event, area, self.results.len) != .none;
    }

    /// Two numbers below 100 often differ after the point only.
    fn short(value: f64, out: []u8) []const u8 {
        if (@abs(value) >= 99.95 or value == @round(value)) return format.compact(value, out);
        return std.fmt.bufPrint(out, "{d:.1}", .{value}) catch "";
    }

    pub fn render(self: BenchmarkCompare, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.results.len == 0) return;
        buf.fill(area, " ", self.style);
        var most: f64 = 0;
        for (self.results) |result| most = @max(most, @abs(change(result)));
        const names = rows.widest(self.results, "name", area.width / 3);
        var it = rows.visible(self, self.results.len, area);
        while (it.next()) |row| {
            const result = self.results[row.index];
            const base = rows.start(self, row.rect, row.index == @min(self.selected, self.results.len - 1), buf);
            const is = self.verdict(result);
            const st = switch (is) {
                .better => self.better_style,
                .worse => self.worse_style,
                .same => self.same_style,
            }.over(base);
            var before: [32]u8 = undefined;
            var after: [32]u8 = undefined;
            var rest = rows.column(row.rect, result.name, names, base, buf);
            rest = rows.number(rest, short(result.before, &before), 6, self.same_style.over(base), buf);
            rest = rows.left(rest, "→ ", self.same_style.over(base), buf);
            rest = rows.number(rest, short(result.after, &after), 6, base, buf);
            rest = rows.column(rest, self.unit, @intCast(@min(self.unit.len, 6)), self.same_style.over(base), buf);
            const part = change(result) * 100;
            var label: [32]u8 = undefined;
            const shown = if (@abs(part) >= 9999) ">9999%" else std.fmt.bufPrint(&label, "{s}{d:.1}%", .{ if (part > 0) "+" else "", part }) catch "";
            rest = rows.number(rest, shown, 7, st, buf);
            rest = rows.left(rest, switch (is) {
                .better => "✓ ",
                .worse => "✗ ",
                .same => "~ ",
            }, st, buf);
            if (is == .same or most == 0) continue;
            const cells: u16 = @intFromFloat(@round(@min(@abs(change(result)) / most, 1) * @as(f64, @floatFromInt(rest.width))));
            buf.fill(rows.first(rest, @max(cells, 1)), "━", st);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "noise is not a change" {
    const compare: BenchmarkCompare = .{ .results = &.{
        .{ .name = "boil", .before = 100, .after = 50, .noise = 0.02 },
        .{ .name = "chop", .before = 40, .after = 41, .noise = 0.05 },
        .{ .name = "bake", .before = 8, .after = 10 },
        .{ .name = "none", .before = 0, .after = 10 },
    } };
    try expectRender(testing.allocator, 44, 4, compare,
        \\boil    100 →     50 ms  -50.0% ✓ ━━━━━━━━━━
        \\chop     40 →     41 ms   +2.5% ~
        \\bake      8 →     10 ms  +25.0% ✗ ━━━━━
        \\none      0 →     10 ms    0.0% ~
    );
    var fast = compare;
    fast.more_is_better = true;
    try testing.expectEqual(.better, fast.verdict(fast.results[2]));
}

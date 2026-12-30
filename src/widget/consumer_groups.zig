//! `ConsumerGroups`: stream or Kafka consumer groups with member and partition
//! counts, rebalance state, lag bars, and offset-reset requests.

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

pub const ConsumerGroupState = enum { stable, rebalancing, empty, dead };

pub const ConsumerGroupAction = enum { inspect, reset };

pub const ConsumerGroup = struct {
    name: []const u8,
    topic: []const u8 = "",
    state: ConsumerGroupState = .stable,
    members: u16 = 0,
    partitions: u16 = 0,
    lag: u64 = 0,
};

pub const ConsumerGroups = struct {
    groups: []const ConsumerGroup = &.{},
    lag_warn: u64 = 1_000,
    show_bars: bool = true,
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    empty_text: []const u8 = "No consumer groups",
    focused: bool = true,
    style: Style = .{},
    success_style: Style = Style.default.withFg(.green),
    warning_style: Style = Style.default.withFg(.yellow),
    danger_style: Style = Style.default.withFg(.red).withBold(),
    unfilled_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = struct { action: ConsumerGroupAction, index: usize };

    /// Pending `.inspect` or `.reset` request on a group, once.
    pub fn takeRequest(self: *ConsumerGroups) ?Request {
        return rows.take(&self.request);
    }

    /// Enter inspects the selected group; `r` requests an offset reset.
    pub fn handleKey(self: *ConsumerGroups, key: Key, area: Rect) bool {
        if (!self.focused or self.groups.len == 0) return false;
        const cur = @min(self.selected, self.groups.len - 1);
        if (key.is(.enter)) {
            self.request = .{ .action = .inspect, .index = cur };
            return true;
        }
        if (key.matches('r', .{})) {
            self.request = .{ .action = .reset, .index = cur };
            return true;
        }
        return rows.handleKey(self, key, self.groups.len, area.height);
    }

    pub fn handleMouse(self: *ConsumerGroups, event: MouseEvent, area: Rect) bool {
        const hit = rows.handleMouse(self, event, area, self.groups.len);
        if (hit == .row and event.clicks == 2) {
            self.request = .{ .action = .inspect, .index = hit.row };
        }
        return hit != .none;
    }

    pub fn render(self: ConsumerGroups, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        if (self.groups.len == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, self.meta_style.over(self.style), buf);
            return;
        }

        var max_lag: u64 = 1;
        for (self.groups) |g| max_lag = @max(max_lag, g.lag);

        var it = rows.visible(self, self.groups.len, area);
        while (it.next()) |row| {
            const grp = self.groups[row.index];
            const current = row.index == @min(self.selected, self.groups.len - 1);
            const base = rows.start(self, row.rect, current, buf);
            const meta = self.meta_style.over(base);

            const tag, const state_st = switch (grp.state) {
                .stable => .{ "● stable", self.success_style.over(base) },
                .rebalancing => .{ "~ rebal ", self.warning_style.over(base) },
                .empty => .{ "○ empty ", meta },
                .dead => .{ "✗ dead  ", self.danger_style.over(base) },
            };

            const warn_at = @max(self.lag_warn, 1);
            const lag_st = if (grp.lag >= warn_at *| 10)
                self.danger_style.over(base)
            else if (grp.lag >= warn_at)
                self.warning_style.over(base)
            else
                self.success_style.over(base);

            var rest = rows.column(row.rect, tag, 8, state_st, buf);

            if (self.show_bars and rest.width >= 26) {
                const bar_w: u16 = 6;
                const bar_rect: Rect = .init(rest.right() - bar_w, rest.y, bar_w, 1);
                const share = std.math.clamp(@as(f64, @floatFromInt(grp.lag)) / @as(f64, @floatFromInt(max_lag)), 0, 1);
                rows.bar(bar_rect, share, lag_st, self.unfilled_style.over(base), buf);
                rest = rows.first(rest, rest.width - bar_w - 1);
            }

            var lag_buf: [32]u8 = undefined;
            rest = rows.rightFmt(rest, 8, "lag {s}", .{format.compact(@floatFromInt(grp.lag), &lag_buf)}, lag_st, buf);
            rest = rows.rightFmt(rest, 8, "{d}m/{d}p", .{ grp.members, grp.partitions }, meta, buf);

            if (grp.topic.len > 0) {
                var full_buf: [128]u8 = undefined;
                const full = std.fmt.bufPrint(&full_buf, "{s} → {s}", .{ grp.name, grp.topic }) catch grp.name;
                rows.cut(rest, full, base, buf);
            } else {
                rows.cut(rest, grp.name, base, buf);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "consumer groups states, lag bars and reset requests" {
    var cg: ConsumerGroups = .{
        .lag_warn = 500,
        .groups = &.{
            .{ .name = "kitchen", .topic = "orders", .state = .stable, .members = 4, .partitions = 8, .lag = 20 },
            .{ .name = "billing", .topic = "paid", .state = .rebalancing, .members = 2, .partitions = 8, .lag = 2000 },
        },
    };
    try expectRender(testing.allocator, 52, 2, cg,
        \\● stable kitchen → orders        4m/8p lag 20 ──────
        \\~ rebal  billing → paid          2m/8p lag 2k ━━━━━━
    );
    const area: Rect = .init(0, 0, 52, 2);
    try testing.expect(cg.handleKey(.{ .code = .{ .char = 'r' } }, area));
    const req = cg.takeRequest().?;
    try testing.expectEqual(ConsumerGroupAction.reset, req.action);
    try testing.expectEqual(@as(usize, 0), req.index);
    try expectRender(testing.allocator, 0, 0, cg, "");
    try expectRender(testing.allocator, 1, 1, ConsumerGroups{}, "N");
}

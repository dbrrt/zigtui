//! `UptimeBar`: how services did over the last days, with one tick for each
//! day and the share of the time they were up.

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

pub const UptimeService = struct {
    name: []const u8,
    /// For each day how much of it was up, 0 to 1, the latest last. Below 0
    /// is a day without data.
    days: []const f32 = &.{},
};

pub const UptimeBar = struct {
    services: []const UptimeService = &.{},
    selected: usize = 0,
    offset: usize = 0,
    /// Days from this on are good, and those below `bad_below` are bad.
    good_from: f32 = 0.999,
    bad_below: f32 = 0.95,
    focused: bool = false,
    style: Style = .{},
    good_style: Style = Style.default.withFg(.green),
    poor_style: Style = Style.default.withFg(.yellow),
    bad_style: Style = Style.default.withFg(.red),
    empty_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// The share of the days with data, or null when there are none.
    pub fn uptime(service: UptimeService) ?f64 {
        var sum: f64 = 0;
        var n: usize = 0;
        for (service.days) |day| if (day >= 0) {
            sum += @min(day, 1);
            n += 1;
        };
        return if (n == 0) null else sum / @as(f64, @floatFromInt(n));
    }

    /// The arrow and paging keys move.
    pub fn handleKey(self: *UptimeBar, key: Key, area: Rect) bool {
        return self.focused and rows.handleKey(self, key, self.services.len, area.height);
    }

    /// A click selects and the wheel scrolls.
    pub fn handleMouse(self: *UptimeBar, event: MouseEvent, area: Rect) bool {
        return rows.handleMouse(self, event, area, self.services.len) != .none;
    }

    pub fn render(self: UptimeBar, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.services.len == 0) return;
        buf.fill(area, " ", self.style);
        const names = rows.widest(self.services, "name", area.width / 3);
        var it = rows.visible(self, self.services.len, area);
        while (it.next()) |row| {
            const service = self.services[row.index];
            const base = rows.start(self, row.rect, row.index == @min(self.selected, self.services.len - 1), buf);
            var rest = rows.column(row.rect, service.name, names, base, buf);
            // Cut and not rounded, since 99.996% is not all of the time.
            if (uptime(service)) |up| {
                rest = rows.rightFmt(rest, 4, "{d:.2}%", .{@floor(up * 10_000) / 100}, base, buf);
            } else rest = rows.right(rest, "no data", 4, self.empty_style.over(base), buf);
            const n = @min(service.days.len, rest.width);
            // The days end at the same place, so that they can be compared.
            var spot = rows.skip(rest, rest.width - n);
            for (service.days[service.days.len - n ..]) |day| {
                // The height tells them apart without colors.
                const symbol: []const u8, const st = if (!(day >= 0))
                    .{ "·", self.empty_style }
                else if (day >= self.good_from)
                    .{ "▇", self.good_style }
                else if (day >= self.bad_below)
                    .{ "▅", self.poor_style }
                else
                    .{ "▂", self.bad_style };
                spot = rows.left(spot, symbol, st.over(base), buf);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "days end together and the share is not rounded up" {
    const bar: UptimeBar = .{ .services = &.{
        .{ .name = "kitchen", .days = &.{ 1, 1, 0.97, 0.2, 1 } },
        .{ .name = "bar", .days = &.{ 1, -1, 0.9999 } },
        .{ .name = "new" },
    } };
    try expectRender(testing.allocator, 26, 3, bar,
        \\kitchen       ▇▇▅▂▇ 83.40%
        \\bar             ▇·▇ 99.99%
        \\new                no data
    );
}

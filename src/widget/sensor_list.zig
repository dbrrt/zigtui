//! `SensorList`: temperatures, fans and voltages, each on its own scale with
//! the limit it should not reach and how far it went.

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

pub const Sensor = struct {
    name: []const u8,
    value: f64 = 0,
    min: f64 = 0,
    max: f64 = 100,
    /// From here on it is too much.
    limit: ?f64 = null,
    /// The highest one so far.
    peak: ?f64 = null,
    unit: []const u8 = "°C",
};

pub const SensorList = struct {
    sensors: []const Sensor = &.{},
    offset: usize = 0,
    /// The part of the way to the limit from which on it is warm.
    warn_from: f64 = 0.85,
    focused: bool = false,
    style: Style = .{},
    ok_style: Style = Style.default.withFg(.green),
    warning_style: Style = Style.default.withFg(.yellow),
    danger_style: Style = Style.default.withFg(.red),
    track_style: Style = Style.default.withDim(),

    /// The arrow and paging keys scroll.
    pub fn handleKey(self: *SensorList, key: Key, area: Rect) bool {
        if (!self.focused) return false;
        const move = rows.Viewport.Move.fromKey(key) orelse return false;
        const v = rows.viewport(self, self.sensors.len, area.height);
        if (v.maxOffset() == 0) return false;
        self.offset = v.scrolled(move);
        return true;
    }

    /// The wheel scrolls.
    pub fn handleMouse(self: *SensorList, event: MouseEvent, area: Rect) bool {
        if (!area.contains(event.position())) return false;
        const v = rows.viewport(self, self.sensors.len, area.height);
        self.offset = event.scrolled(v.offset, v.maxOffset()) orelse return false;
        return true;
    }

    fn part(sensor: Sensor, value: f64) f64 {
        const p = (value - sensor.min) / (sensor.max - sensor.min);
        return if (p > 0) @min(p, 1) else 0;
    }

    fn cell(sensor: Sensor, value: f64, width: u16) u16 {
        return @intFromFloat(@round(part(sensor, value) * @as(f64, @floatFromInt(width -| 1))));
    }

    pub fn render(self: SensorList, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.sensors.len == 0) return;
        buf.fill(area, " ", self.style);
        const names = rows.widest(self.sensors, "name", area.width / 3);
        const units = rows.widest(self.sensors, "unit", 5);
        var it = rows.visible(self, self.sensors.len, area);
        while (it.next()) |row| {
            const sensor = self.sensors[row.index];
            const over = if (sensor.limit) |limit| sensor.value >= limit else false;
            const near = if (sensor.limit) |limit| part(sensor, sensor.value) >= part(sensor, limit) * self.warn_from else false;
            const st = (if (over) self.danger_style else if (near) self.warning_style else self.ok_style).over(self.style);
            var a: [32]u8 = undefined;
            var rest = rows.column(row.rect, sensor.name, names, self.style, buf);
            const step: f64 = if (@abs(sensor.value) < 10) 0.1 else 1;
            rest = rows.number(rest, format.tick(if (std.math.isFinite(sensor.value)) sensor.value else 0, step, &a), 6, st, buf);
            rest = rows.column(rest, sensor.unit, units, self.track_style.over(self.style), buf);
            rest = rows.left(rest, if (over) "! " else "  ", st, buf);
            if (rest.width < 4) continue;
            buf.fill(rest, "─", self.track_style.over(self.style));
            buf.fill(rows.first(rest, cell(sensor, sensor.value, rest.width) + 1), "━", st);
            if (sensor.peak) |peak| _ = rows.left(rows.skip(rest, cell(sensor, peak, rest.width)), "◆", self.warning_style.over(self.style), buf);
            if (sensor.limit) |limit| _ = rows.left(rows.skip(rest, cell(sensor, limit, rest.width)), "┃", self.danger_style.over(self.style), buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "the value, the peak and the limit" {
    const list: SensorList = .{ .sensors = &.{
        .{ .name = "oven", .value = 50, .limit = 80, .peak = 60 },
        .{ .name = "bar", .value = 9.5, .max = 10, .limit = 8, .unit = "°C" },
    } };
    try expectRender(testing.allocator, 28, 2, list,
        \\oven     50 °C   ━━━━━━◆─┃──
        \\bar     9.5 °C ! ━━━━━━━━┃━━
    );
}

//! `AlertList`: alerts that fire, the worst first, to acknowledge or to
//! silence.

const std = @import("std");
const Level = @import("badge.zig").Level;
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const format = @import("../format.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");
const text = @import("../text.zig");

const Buffer = buffer_mod.Buffer;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const AlertItem = struct {
    name: []const u8,
    level: Level = .warning,
    /// What is measured and what is allowed, such as `94% > 90%`.
    value: []const u8 = "",
    source: []const u8 = "",
    age_ms: u64 = 0,
    acknowledged: bool = false,
    silenced: bool = false,
};

pub const AlertList = struct {
    alerts: []const AlertItem = &.{},
    /// Counted in the order on screen, see `alertAt`.
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    focused: bool = true,
    style: Style = .{},
    name_style: Style = Style.default.withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// With indices into `alerts`.
    pub const Request = union(enum) { acknowledge: usize, silence: usize, open: usize };

    /// What was asked for, once.
    pub fn takeRequest(self: *AlertList) ?Request {
        return rows.take(&self.request);
    }

    /// Silenced ones are last, then those that someone looks at.
    fn rank(alert: AlertItem) u8 {
        if (alert.silenced) return 10;
        const level: u8 = @as(u8, 4) - @intFromEnum(alert.level);
        return if (alert.acknowledged) level + 5 else level;
    }

    /// The index in `alerts` of a row.
    pub fn alertAt(self: AlertList, row: usize) ?usize {
        var left = row;
        for (0..11) |r| for (self.alerts, 0..) |alert, i| if (rank(alert) == r) {
            if (left == 0) return i;
            left -= 1;
        };
        return null;
    }

    /// `a` acknowledges, `s` silences and Enter opens an alert.
    pub fn handleKey(self: *AlertList, key: Key, area: Rect) bool {
        const n = self.alerts.len;
        if (!self.focused or n == 0) return false;
        const i = self.alertAt(@min(self.selected, n - 1)).?;
        if (key.is(.enter)) {
            self.request = .{ .open = i };
        } else if (key.matches('a', .{})) {
            self.request = .{ .acknowledge = i };
        } else if (key.matches('s', .{})) {
            self.request = .{ .silence = i };
        } else return rows.handleKey(self, key, n, area.height);
        return true;
    }

    /// A click selects, a double click opens, and the wheel scrolls.
    pub fn handleMouse(self: *AlertList, event: MouseEvent, area: Rect) bool {
        const hit = rows.handleMouse(self, event, area, self.alerts.len);
        if (hit == .row and event.clicks == 2) self.request = .{ .open = self.alertAt(hit.row).? };
        return hit != .none;
    }

    pub fn render(self: AlertList, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.alerts.len == 0) return;
        buf.fill(area, " ", self.style);
        const names = rows.widest(self.alerts, "name", area.width / 2);
        const values = rows.widest(self.alerts, "value", 16);
        var it = rows.visible(self, self.alerts.len, area);
        while (it.next()) |row| {
            const alert = self.alerts[self.alertAt(row.index).?];
            const base = rows.start(self, row.rect, row.index == @min(self.selected, self.alerts.len - 1), buf);
            const meta = self.meta_style.over(base);
            const calm = alert.silenced or alert.acknowledged;
            var rest = rows.left(row.rect, if (alert.silenced) "⊘" else alert.level.symbol(), if (alert.silenced) meta else Style.default.withFg(alert.level.color()).over(base), buf);
            rest = rows.column(rows.skip(rest, 1), alert.name, names, if (calm) meta else self.name_style.over(base), buf);
            var scratch: [32]u8 = undefined;
            rest = rows.right(rest, format.duration(alert.age_ms, &scratch), 0, meta, buf);
            if (calm) rest = rows.right(rest, if (alert.silenced) "silenced" else "seen", @min(text.width(alert.value), 10), meta, buf);
            rest = rows.column(rest, alert.value, values, if (calm) meta else base, buf);
            rows.cut(rows.skip(rest, 1), alert.source, meta, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "the worst is first and what is silenced last" {
    var list: AlertList = .{ .alerts = &.{
        .{ .name = "cold", .level = .danger, .silenced = true },
        .{ .name = "slow", .value = "3s", .age_ms = 65_000 },
        .{ .name = "fire", .level = .danger, .age_ms = 4000 },
        .{ .name = "wet", .level = .danger, .acknowledged = true },
    } };
    try expectRender(testing.allocator, 26, 4, list,
        \\✗ fire                  4s
        \\! slow 3s           1m 05s
        \\✗ wet             seen 0ms
        \\⊘ cold        silenced 0ms
    );
    _ = list.handleKey(.{ .code = .{ .char = 'a' } }, .init(0, 0, 26, 4));
    try testing.expectEqual(AlertList.Request{ .acknowledge = 2 }, list.takeRequest().?);
}

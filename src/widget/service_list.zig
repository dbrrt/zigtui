//! `ServiceList`: programs that the system keeps running, whether they are,
//! and whether they start by themselves.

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

pub const Service = struct {
    name: []const u8,
    description: []const u8 = "",
    state: enum { active, starting, stopped, failed } = .stopped,
    /// Starts with the system.
    enabled: bool = false,
    /// How long it is in this state.
    ms: ?u64 = null,
    /// How often it was started again.
    restarts: u32 = 0,
};

pub const ServiceList = struct {
    services: []const Service = &.{},
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    focused: bool = true,
    style: Style = .{},
    active_style: Style = Style.default.withFg(.green),
    starting_style: Style = Style.default.withFg(.yellow),
    failed_style: Style = Style.default.withFg(.red),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = union(enum) { start: usize, stop: usize, restart: usize, toggle: usize, open: usize };

    pub fn takeRequest(self: *ServiceList) ?Request {
        return rows.take(&self.request);
    }

    /// `s` starts or stops a service, `r` starts it again, `e` changes
    /// whether it starts with the system, and Enter opens it.
    pub fn handleKey(self: *ServiceList, key: Key, area: Rect) bool {
        const n = self.services.len;
        if (!self.focused or n == 0) return false;
        const at = @min(self.selected, n - 1);
        if (key.is(.enter)) {
            self.request = .{ .open = at };
        } else if (key.matches('s', .{})) {
            const on = self.services[at].state == .active or self.services[at].state == .starting;
            self.request = if (on) .{ .stop = at } else .{ .start = at };
        } else if (key.matches('r', .{})) {
            self.request = .{ .restart = at };
        } else if (key.matches('e', .{})) {
            self.request = .{ .toggle = at };
        } else return rows.handleKey(self, key, n, area.height);
        return true;
    }

    /// A click selects, a double click opens, and the wheel scrolls.
    pub fn handleMouse(self: *ServiceList, event: MouseEvent, area: Rect) bool {
        const hit = rows.handleMouse(self, event, area, self.services.len);
        if (hit == .row and event.clicks == 2) self.request = .{ .open = hit.row };
        return hit != .none;
    }

    pub fn render(self: ServiceList, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.services.len == 0) return;
        buf.fill(area, " ", self.style);
        const names = rows.widest(self.services, "name", area.width / 3);
        var it = rows.visible(self, self.services.len, area);
        while (it.next()) |row| {
            const service = self.services[row.index];
            const base = rows.start(self, row.rect, row.index == @min(self.selected, self.services.len - 1), buf);
            const meta = self.meta_style.over(base);
            const symbol: []const u8, const word: []const u8, const st = switch (service.state) {
                .active => .{ "●", "active", self.active_style },
                .starting => .{ "◐", "starting", self.starting_style },
                .stopped => .{ "○", "stopped", self.meta_style },
                .failed => .{ "✗", "failed", self.failed_style },
            };
            var rest = rows.skip(rows.left(row.rect, symbol, st.over(base), buf), 1);
            rest = rows.column(rest, service.name, names, base, buf);
            if (rest.width >= 30) {
                rest = rows.column(rest, word, 8, st.over(base), buf);
                var a: [32]u8 = undefined;
                rest = rows.number(rest, if (service.ms) |ms| format.duration(ms, &a) else "", 7, meta, buf);
                rest = rows.right(rest, if (service.enabled) "auto" else "    ", 4, meta, buf);
            }
            if (service.restarts > 0) rest = rows.rightFmt(rest, 0, "↑ {d}×", .{service.restarts}, self.starting_style.over(base), buf);
            rows.cut(rest, service.description, meta, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "states, restarts and starting by itself" {
    var list: ServiceList = .{ .services = &.{
        .{ .name = "oven", .state = .active, .ms = 7_200_000, .enabled = true, .restarts = 2 },
        .{ .name = "bell", .state = .failed },
    } };
    try expectRender(testing.allocator, 42, 2, list,
        \\● oven active    2h 00m          ↑ 2× auto
        \\✗ bell failed
    );
    const area: Rect = .init(0, 0, 42, 2);
    _ = list.handleKey(.{ .code = .{ .char = 's' } }, area);
    try testing.expectEqual(ServiceList.Request{ .stop = 0 }, list.takeRequest().?);
    _ = list.handleKey(.{ .code = .down }, area);
    _ = list.handleKey(.{ .code = .{ .char = 's' } }, area);
    try testing.expectEqual(ServiceList.Request{ .start = 1 }, list.takeRequest().?);
}

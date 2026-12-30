//! `ContainerList`: containers in their projects, with their ports and what
//! they take.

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

pub const Container = struct {
    name: []const u8,
    image: []const u8 = "",
    state: enum { running, healthy, unhealthy, paused, exited } = .running,
    /// Such as `8080→80`.
    ports: []const u8 = "",
    /// From 0 to 1, of what it may use.
    cpu: f64 = 0,
    memory: f64 = 0,
};

pub const ContainerGroup = struct {
    name: []const u8,
    items: []const Container = &.{},
};

pub const ContainerList = struct {
    groups: []const ContainerGroup = &.{},
    folded: []bool = &.{},
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    focused: bool = true,
    style: Style = .{},
    group_style: Style = Style.default.withBold(),
    running_style: Style = Style.default.withFg(.green),
    paused_style: Style = Style.default.withFg(.yellow),
    failed_style: Style = Style.default.withFg(.red),
    port_style: Style = Style.default.withFg(.cyan),
    bar_style: Style = Style.default.withFg(.blue),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// `item` is null for the whole project.
    pub const Target = struct { group: usize, item: ?usize };
    pub const Request = union(enum) { toggle: Target, logs: Target, open: Target };

    pub fn takeRequest(self: *ContainerList) ?Request {
        return rows.take(&self.request);
    }

    /// Enter opens a container or folds a project, `s` starts or stops, `l`
    /// asks for the logs, and the left and right keys fold.
    pub fn handleKey(self: *ContainerList, key: Key, area: Rect) bool {
        const total = rows.groupedTotal(self.groups, self.folded);
        if (!self.focused or total == 0) return false;
        const at = @min(self.selected, total - 1);
        const place = rows.placeAt(self.groups, self.folded, at).?;
        const target: Target = .{ .group = place.group, .item = place.item };
        if (key.is(.left) or key.is(.right)) return rows.fold(self, self.groups, self.folded, at, key.is(.left), area.height);
        if (key.is(.enter)) {
            if (place.item == null) return rows.fold(self, self.groups, self.folded, at, null, area.height);
            self.request = .{ .open = target };
        } else if (key.matches('s', .{})) {
            self.request = .{ .toggle = target };
        } else if (key.matches('l', .{})) {
            self.request = .{ .logs = target };
        } else return rows.handleKey(self, key, total, area.height);
        return true;
    }

    /// A click selects or folds, a double click opens, and the wheel scrolls.
    pub fn handleMouse(self: *ContainerList, event: MouseEvent, area: Rect) bool {
        const hit = rows.handleMouse(self, event, area, rows.groupedTotal(self.groups, self.folded));
        if (hit == .row) {
            const place = rows.placeAt(self.groups, self.folded, hit.row).?;
            if (place.item == null) {
                _ = rows.fold(self, self.groups, self.folded, hit.row, null, area.height);
            } else if (event.clicks == 2) self.request = .{ .open = .{ .group = place.group, .item = place.item } };
        }
        return hit != .none;
    }

    pub fn render(self: ContainerList, area: Rect, buf: *Buffer) void {
        const total = rows.groupedTotal(self.groups, self.folded);
        if (area.isEmpty() or total == 0) return;
        buf.fill(area, " ", self.style);
        var names: u16 = 0;
        var ports: u16 = 0;
        for (self.groups) |group| {
            names = @max(names, rows.widest(group.items, "name", area.width / 4));
            ports = @max(ports, rows.widest(group.items, "ports", area.width / 5));
        }
        const wide = area.width >= 48;
        var it = rows.visible(self, total, area);
        while (it.next()) |row| {
            const place = rows.placeAt(self.groups, self.folded, row.index).?;
            const group = self.groups[place.group];
            const base = rows.start(self, row.rect, row.index == @min(self.selected, total - 1), buf);
            const meta = self.meta_style.over(base);
            const item = place.item orelse {
                var up: usize = 0;
                for (group.items) |c| up += @intFromBool(c.state != .exited and c.state != .paused);
                const rest = rows.left(row.rect, if (rows.isFolded(self.folded, place.group)) "▸ " else "▾ ", meta, buf);
                const label = rows.skip(rows.left(rest, group.name, self.group_style.over(base), buf), 1);
                _ = rows.leftFmt(label, "{d}/{d}", .{ up, group.items.len }, if (up < group.items.len) self.paused_style.over(base) else meta, buf);
                if (wide and place.group == 0) {
                    const tail = rows.skip(row.rect, row.rect.width - 17);
                    _ = rows.left(rows.column(tail, "cpu", 8, meta, buf), "memory", meta, buf);
                }
                continue;
            };
            const c = group.items[item];
            const symbol: []const u8, const st = switch (c.state) {
                .running => .{ "●", self.running_style },
                .healthy => .{ "✓", self.running_style },
                .unhealthy => .{ "!", self.failed_style },
                .paused => .{ "◐", self.paused_style },
                .exited => .{ "○", self.meta_style },
            };
            const own = if (c.state == .exited) meta else base;
            var rest = rows.skip(rows.left(rows.skip(row.rect, 2), symbol, st.over(base), buf), 1);
            rest = rows.column(rest, c.name, names, own, buf);
            if (wide) {
                const tail = rows.skip(rest, rest.width - 17);
                rest = rows.first(rest, rest.width - 18);
                if (c.state != .exited) for ([_]f64{ c.cpu, c.memory }, 0..) |part, i| {
                    rows.bar(rows.first(rows.skip(tail, i * 9), 8), part, (if (part >= 0.9) self.failed_style else self.bar_style).over(base), meta, buf);
                };
            }
            if (ports > 0) rest = rows.column(rest, c.ports, ports, self.port_style.over(base), buf);
            rows.cut(rest, c.image, meta, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "projects and their containers" {
    var folded = [_]bool{ false, false };
    var list: ContainerList = .{ .folded = &folded, .selected = 1, .groups = &.{
        .{ .name = "kitchen", .items = &.{
            .{ .name = "web", .image = "menu:2", .ports = "80", .state = .healthy },
            .{ .name = "db", .image = "sql:16", .state = .exited },
        } },
        .{ .name = "bar" },
    } };
    try expectRender(testing.allocator, 24, 4, list,
        \\▾ kitchen 1/2
        \\  ✓ web 80 menu:2
        \\  ○ db     sql:16
        \\▾ bar 0/0
    );
    const area: Rect = .init(0, 0, 24, 4);
    _ = list.handleKey(.{ .code = .{ .char = 'l' } }, area);
    try testing.expectEqual(1, @as(usize, @intFromBool(list.takeRequest().?.logs.item.? == 0)));
    try testing.expect(list.handleKey(.{ .code = .left }, area));
    try testing.expectEqual(0, list.selected);
}

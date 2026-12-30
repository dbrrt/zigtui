//! `EndpointList`: what an API offers, in groups that fold, with the method,
//! the path and its parameters.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");
const text = @import("../text.zig");

const Buffer = buffer_mod.Buffer;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

const methodColor = @import("request_list.zig").methodColor;

pub const Endpoint = struct {
    method: []const u8 = "GET",
    /// Parts in braces are parameters.
    path: []const u8,
    summary: []const u8 = "",
    /// It needs a login.
    locked: bool = false,
    deprecated: bool = false,
};

pub const EndpointGroup = struct {
    name: []const u8,
    items: []const Endpoint = &.{},
};

pub const EndpointList = struct {
    groups: []const EndpointGroup = &.{},
    folded: []bool = &.{},
    selected: usize = 0,
    offset: usize = 0,
    picked: ?Picked = null,
    focused: bool = true,
    style: Style = .{},
    group_style: Style = Style.default.withBold(),
    parameter_style: Style = Style.default.withFg(.cyan),
    warning_style: Style = Style.default.withFg(.yellow),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Picked = struct { group: usize, item: usize };

    pub fn takePicked(self: *EndpointList) ?Picked {
        return rows.take(&self.picked);
    }

    fn open(self: *EndpointList, row: usize, height: u16) bool {
        const place = rows.placeAt(self.groups, self.folded, row) orelse return false;
        const item = place.item orelse return rows.fold(self, self.groups, self.folded, row, null, height);
        self.picked = .{ .group = place.group, .item = item };
        return true;
    }

    /// Enter opens an endpoint or folds a group, as the left and right keys do.
    pub fn handleKey(self: *EndpointList, key: Key, area: Rect) bool {
        const total = rows.groupedTotal(self.groups, self.folded);
        if (!self.focused or total == 0) return false;
        const at = @min(self.selected, total - 1);
        if (key.is(.enter)) return self.open(at, area.height);
        if (key.is(.left) or key.is(.right)) return rows.fold(self, self.groups, self.folded, at, key.is(.left), area.height);
        return rows.handleKey(self, key, total, area.height);
    }

    /// A click selects or folds, a double click opens, and the wheel scrolls.
    pub fn handleMouse(self: *EndpointList, event: MouseEvent, area: Rect) bool {
        const hit = rows.handleMouse(self, event, area, rows.groupedTotal(self.groups, self.folded));
        if (hit == .row) {
            const heading = rows.placeAt(self.groups, self.folded, hit.row).?.item == null;
            if (heading or event.clicks == 2) _ = self.open(hit.row, area.height);
        }
        return hit != .none;
    }

    pub fn render(self: EndpointList, area: Rect, buf: *Buffer) void {
        const total = rows.groupedTotal(self.groups, self.folded);
        if (area.isEmpty() or total == 0) return;
        buf.fill(area, " ", self.style);
        var methods: u16 = 0;
        var paths: u16 = 0;
        for (self.groups) |group| {
            methods = @max(methods, rows.widest(group.items, "method", 7));
            paths = @max(paths, rows.widest(group.items, "path", area.width / 2));
        }
        var it = rows.visible(self, total, area);
        while (it.next()) |row| {
            const place = rows.placeAt(self.groups, self.folded, row.index).?;
            const group = self.groups[place.group];
            const base = rows.start(self, row.rect, row.index == @min(self.selected, total - 1), buf);
            const meta = self.meta_style.over(base);
            const item = place.item orelse {
                const shut = rows.isFolded(self.folded, place.group);
                const rest = rows.left(row.rect, if (shut) "▸ " else "▾ ", meta, buf);
                rows.cut(rows.rightFmt(rest, 8, "{d}", .{group.items.len}, meta, buf), group.name, self.group_style.over(base), buf);
                continue;
            };
            const endpoint = group.items[item];
            const color = Style.default.withFg(methodColor(endpoint.method));
            var rest = rows.column(rows.skip(row.rect, 2), endpoint.method, methods, (if (endpoint.deprecated) self.meta_style else color).over(base), buf);
            self.drawPath(rows.first(rest, paths), endpoint.path, if (endpoint.deprecated) meta else base, buf);
            rest = rows.skip(rest, paths + 1);
            if (endpoint.locked) rest = rows.right(rest, "login", 0, self.warning_style.over(base), buf);
            if (endpoint.deprecated) rest = rows.right(rest, "old", 0, self.warning_style.over(base), buf);
            rows.cut(rest, endpoint.summary, meta, buf);
        }
    }

    fn drawPath(self: EndpointList, row: Rect, path: []const u8, base: Style, buf: *Buffer) void {
        if (text.width(path) > row.width) return rows.cut(row, path, base, buf);
        var rest = row;
        var i: usize = 0;
        while (i < path.len) {
            const inside = path[i] == '{';
            const end = if (inside) (std.mem.indexOfScalarPos(u8, path, i, '}') orelse path.len - 1) + 1 else std.mem.indexOfScalarPos(u8, path, i, '{') orelse path.len;
            rest = rows.left(rest, path[i..end], if (inside) self.parameter_style.over(base) else base, buf);
            i = end;
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "groups fold and endpoints open" {
    var folded = [_]bool{ false, true };
    var list: EndpointList = .{ .folded = &folded, .selected = 1, .groups = &.{
        .{ .name = "menu", .items = &.{.{ .path = "/menu/{day}", .summary = "Read", .locked = true }} },
        .{ .name = "orders", .items = &.{.{ .path = "/orders" }} },
    } };
    try expectRender(testing.allocator, 32, 2, list,
        \\▾ menu                         1
        \\  GET /menu/{day} Read     login
    );
    const area: Rect = .init(0, 0, 32, 2);
    try testing.expect(list.handleKey(.{ .code = .enter }, area));
    try testing.expectEqual(EndpointList.Picked{ .group = 0, .item = 0 }, list.takePicked().?);
    try testing.expect(list.handleKey(.{ .code = .left }, area));
    try testing.expectEqual(0, list.selected);
}

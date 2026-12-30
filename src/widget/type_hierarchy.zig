//! `TypeHierarchy`: supertypes or subtypes of a symbol, indented by depth with
//! their kind and definition site.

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

pub const TypeNode = struct {
    name: []const u8,
    kind: enum { trait, @"struct", @"enum", class } = .@"struct",
    file: []const u8 = "",
    line: u32 = 0,
    depth: u8 = 0,
};

pub const TypeHierarchy = struct {
    root: []const u8 = "",
    direction: enum { supertypes, subtypes } = .subtypes,
    nodes: []const TypeNode = &.{},
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    focused: bool = true,
    style: Style = .{},
    root_style: Style = Style.default.withFg(.yellow).withBold(),
    type_style: Style = Style.default.withFg(.cyan),
    kind_style: Style = Style.default.withFg(.magenta),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = union(enum) { jump: usize, flip_direction };

    /// What the user asked for, once.
    pub fn takeRequest(self: *TypeHierarchy) ?Request {
        return rows.take(&self.request);
    }

    fn hasHeader(self: TypeHierarchy, area: Rect) bool {
        return area.height > 1 and self.root.len > 0;
    }

    fn listRect(self: TypeHierarchy, area: Rect) Rect {
        return if (self.hasHeader(area)) rows.below(area, 1) else area;
    }

    /// Tab or `m` flips between supertypes and subtypes, and Enter jumps to
    /// the selected type.
    pub fn handleKey(self: *TypeHierarchy, key: Key, area: Rect) bool {
        if (!self.focused) return false;
        if (key.is(.tab) or key.matches('m', .{})) {
            self.direction = if (self.direction == .supertypes) .subtypes else .supertypes;
            self.selected = 0;
            self.offset = 0;
            self.request = .flip_direction;
            return true;
        }
        const n = self.nodes.len;
        if (n == 0) return false;
        if (key.is(.enter)) {
            self.request = .{ .jump = @min(self.selected, n - 1) };
            return true;
        }
        return rows.handleKey(self, key, n, self.listRect(area).height);
    }

    /// Clicking the header flips direction, a double click jumps to a type,
    /// and the wheel scrolls.
    pub fn handleMouse(self: *TypeHierarchy, event: MouseEvent, area: Rect) bool {
        if (!area.contains(event.position())) return false;
        if (self.hasHeader(area) and event.row == area.y and event.isLeft(.press)) {
            self.direction = if (self.direction == .supertypes) .subtypes else .supertypes;
            self.selected = 0;
            self.offset = 0;
            self.request = .flip_direction;
            return true;
        }
        const hit = rows.handleMouse(self, event, self.listRect(area), self.nodes.len);
        if (hit == .row and event.clicks == 2) self.request = .{ .jump = hit.row };
        return hit != .none;
    }

    pub fn render(self: TypeHierarchy, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);
        const glyph = if (self.direction == .supertypes) "△ " else "▽ ";
        if (self.hasHeader(area)) {
            const head = rows.rowRect(area, 0);
            const label = if (self.direction == .supertypes) "△ supertypes of " else "▽ subtypes of ";
            var rest = rows.left(head, label, meta, buf);
            rest = rows.rightFmt(rest, 4, "{d}", .{self.nodes.len}, meta, buf);
            rows.cut(rest, self.root, self.root_style.over(self.style), buf);
        }
        if (self.nodes.len == 0) return;

        var it = rows.visible(self, self.nodes.len, self.listRect(area));
        while (it.next()) |row| {
            const node = self.nodes[row.index];
            const base = rows.start(self, row.rect, row.index == @min(self.selected, self.nodes.len - 1), buf);
            const row_meta = self.meta_style.over(base);
            const indent = @min(@as(usize, node.depth) * 2, row.rect.width / 3);
            var rest = rows.skip(row.rect, indent);
            rest = rows.left(rest, glyph, row_meta, buf);
            const kind_str = switch (node.kind) {
                .trait => "trait",
                .@"struct" => "struct",
                .@"enum" => "enum",
                .class => "class",
            };
            rest = rows.column(rest, kind_str, 6, self.kind_style.over(base), buf);
            if (node.file.len > 0) {
                var loc_buf: [128]u8 = undefined;
                const loc = if (node.line > 0)
                    std.fmt.bufPrint(&loc_buf, "{s}:{d}", .{ node.file, node.line }) catch node.file
                else
                    node.file;
                rest = rows.right(rest, loc, 8, row_meta, buf);
            }
            rows.cut(rest, node.name, self.type_style.over(base), buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "type hierarchy kinds, depth and direction flip" {
    var tree: TypeHierarchy = .{
        .root = "Course",
        .nodes = &.{
            .{ .name = "Soup", .kind = .trait, .file = "menu.zig", .line = 12 },
            .{ .name = "MisoRamen", .kind = .@"struct", .file = "ramen.zig", .line = 8, .depth = 1 },
        },
    };
    try expectRender(testing.allocator, 42, 3, tree,
        \\▽ subtypes of Course                     2
        \\▽ trait  Soup                  menu.zig:12
        \\  ▽ struct MisoRamen           ramen.zig:8
    );
    const area: Rect = .init(0, 0, 42, 3);
    try testing.expect(tree.handleKey(.{ .code = .tab }, area));
    try testing.expectEqual(.supertypes, tree.direction);
    try testing.expectEqual(TypeHierarchy.Request.flip_direction, tree.takeRequest().?);
    try expectRender(testing.allocator, 0, 0, tree, "");
    try expectRender(testing.allocator, 1, 1, tree, "△");
}

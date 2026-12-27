//! `TreeTable`: a tree with more columns next to the names.

const Table = @import("table.zig").Table;
const TableColumn = @import("table.zig").TableColumn;
const Tree = @import("tree.zig").Tree;
const TreeNode = @import("tree.zig").TreeNode;
const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const geometry = @import("../geometry.zig");
const rich = @import("../rich.zig");
const style_mod = @import("../style.zig");
const text = @import("../text.zig");

const Buffer = buffer_mod.Buffer;
const Content = rich.Content;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const TreeTable = struct {
    /// Holds the nodes, the selection and the symbols. Use its methods to
    /// open, close and find nodes.
    tree: Tree,
    /// The first one is for the tree.
    columns: []const TableColumn,
    context: *const anyopaque,
    /// The content of the columns after the first. Tell nodes apart by their
    /// `id`. Text can be formatted into `scratch`.
    cellAt: *const fn (context: *const anyopaque, node: *const TreeNode, column: usize, scratch: []u8) Content,
    focused: bool = true,
    header_style: Style = Style.default.withBold(),
    column_spacing: u16 = 1,

    fn table(self: *const TreeTable) Table {
        return .{
            .columns = self.columns,
            .source = .{ .context = self, .count = self.tree.visibleCount(), .cellAt = sourceCell },
            .selected = self.tree.selected,
            .offset = self.tree.offset,
            .style = self.tree.style,
            .selected_style = self.tree.selected_style,
            .header_style = self.header_style,
            .column_spacing = self.column_spacing,
            .ellipsis = "…",
        };
    }

    fn sourceCell(context: *const anyopaque, row: usize, column: usize, scratch: []u8) Content {
        const self: *const TreeTable = @ptrCast(@alignCast(context));
        var tree = self.tree;
        const node = tree.nodeAt(row) orelse return .{ .text = "" };
        if (column > 0) return self.cellAt(self.context, node, column, scratch);
        var w: std.Io.Writer = .fixed(scratch);
        w.splatByteAll(' ', @as(usize, tree.depthOf(node)) * tree.indent) catch {};
        w.print("{s}{s}", .{ tree.symbolOf(node), node.label }) catch {};
        return .{ .text = w.buffered() };
    }

    fn bodyArea(self: *const TreeTable, area: Rect) Rect {
        const t = self.table();
        return t.bodyArea(area);
    }

    /// As in `Tree`. Returns whether the key was consumed. `area` is the one
    /// passed to `render`.
    pub fn handleKey(self: *TreeTable, key: Key, area: Rect) bool {
        self.tree.focused = self.focused;
        if (!self.tree.handleKey(key)) return false;
        self.tree.scrollToSelected(self.bodyArea(area).height);
        return true;
    }

    /// As in `Tree`. Returns whether the event was consumed.
    pub fn handleMouse(self: *TreeTable, event: MouseEvent, area: Rect) bool {
        return self.tree.handleMouse(event, self.bodyArea(area));
    }

    pub fn render(self: TreeTable, area: Rect, buf: *Buffer) void {
        self.table().render(area, buf);
    }
};

test "a tree with columns" {
    const testing = std.testing;
    const Sizes = struct {
        fn cellAt(_: *const anyopaque, node: *const TreeNode, _: usize, scratch: []u8) Content {
            return .{ .text = std.fmt.bufPrint(scratch, "{d}", .{node.id * 10}) catch "" };
        }
    };
    var files = [_]TreeNode{ .{ .label = "main.zig", .id = 2 }, .{ .label = "a-long-name.zig", .id = 3 } };
    var roots = [_]TreeNode{ .{ .label = "src", .children = &files, .id = 5 }, .{ .label = "README", .id = 1 } };
    var view: TreeTable = .{
        .tree = .{ .roots = &roots },
        .columns = &.{ .{ .title = "Name" }, .{ .title = "Size", .width = .{ .length = 4 }, .alignment = .right } },
        .context = &roots,
        .cellAt = Sizes.cellAt,
    };
    const area: Rect = .init(0, 0, 19, 5);
    try testing.expect(view.handleKey(.{ .code = .right }, area));
    try @import("../testing.zig").expectRender(testing.allocator, 19, 5, view,
        \\Name           Size
        \\▾ src            50
        \\  • main.zig     20
        \\  • a-long-na…   30
        \\• README         10
    );
    try testing.expect(view.handleMouse(.{ .col = 8, .row = 4, .button = .left, .action = .press }, area));
    try testing.expectEqualStrings("README", view.tree.selectedNode().?.label);
    try testing.expect(view.handleMouse(.{ .col = 0, .row = 1, .button = .left, .action = .press }, area));
    try testing.expectEqual(2, view.tree.visibleCount());
}

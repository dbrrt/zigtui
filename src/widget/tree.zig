//! `Tree`: a collapsible hierarchy rendered as an indented list.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const geometry = @import("../geometry.zig");
const style_mod = @import("../style.zig");
const text = @import("../text.zig");

const Buffer = buffer_mod.Buffer;
const Rect = geometry.Rect;
const Style = style_mod.Style;

/// A node in the hierarchy. `expanded` is mutable state, so the tree
/// borrows nodes mutably; keep them in your model.
pub const TreeNode = struct {
    label: []const u8,
    children: []TreeNode = &.{},
    expanded: bool = false,
    /// Free for callers to tag nodes with their own identifier.
    id: u32 = 0,

    pub fn isLeaf(self: TreeNode) bool {
        return self.children.len == 0;
    }
};

pub const Tree = struct {
    roots: []TreeNode,
    /// Index into the currently visible (flattened) rows.
    selected: usize = 0,
    offset: usize = 0,
    style: Style = .{},
    selected_style: Style = Style.default.withReverse(),
    /// Columns added per level of depth.
    indent: u16 = 2,
    expanded_symbol: []const u8 = "▾ ",
    collapsed_symbol: []const u8 = "▸ ",
    leaf_symbol: []const u8 = "• ",

    /// Number of rows currently visible, i.e. counting the children of
    /// expanded nodes only.
    pub fn visibleCount(self: *const Tree) usize {
        return countVisible(self.roots);
    }

    fn countVisible(nodes: []const TreeNode) usize {
        var n: usize = 0;
        for (nodes) |node| {
            n += 1;
            if (node.expanded) n += countVisible(node.children);
        }
        return n;
    }

    /// The node at a visible row index, or null if out of range.
    pub fn nodeAt(self: *Tree, index: usize) ?*TreeNode {
        var counter: usize = 0;
        return findVisible(self.roots, index, &counter);
    }

    fn findVisible(nodes: []TreeNode, target: usize, counter: *usize) ?*TreeNode {
        for (nodes) |*node| {
            if (counter.* == target) return node;
            counter.* += 1;
            if (node.expanded) {
                if (findVisible(node.children, target, counter)) |found| return found;
            }
        }
        return null;
    }

    /// The currently selected node, if any.
    pub fn selectedNode(self: *Tree) ?*TreeNode {
        return self.nodeAt(self.selected);
    }

    /// Expands or collapses the selected node. Leaves are unaffected.
    pub fn toggle(self: *Tree) void {
        const node = self.selectedNode() orelse return;
        if (node.isLeaf()) return;
        node.expanded = !node.expanded;
    }

    pub fn expand(self: *Tree) void {
        const node = self.selectedNode() orelse return;
        if (!node.isLeaf()) node.expanded = true;
    }

    pub fn collapse(self: *Tree) void {
        const node = self.selectedNode() orelse return;
        if (!node.isLeaf()) node.expanded = false;
    }

    pub fn selectNext(self: *Tree) void {
        const count = self.visibleCount();
        if (count == 0) return;
        self.selected = @min(self.selected + 1, count - 1);
    }

    pub fn selectPrevious(self: *Tree) void {
        self.selected -|= 1;
    }

    pub fn scrollToSelected(self: *Tree, height: u16) void {
        if (height == 0) return;
        if (self.selected < self.offset) {
            self.offset = self.selected;
        } else if (self.selected >= self.offset + height) {
            self.offset = self.selected - height + 1;
        }
    }

    pub fn render(self: Tree, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        var ctx: RenderContext = .{ .tree = &self, .area = area, .buf = buf };
        ctx.renderNodes(self.roots, 0);
    }

    const RenderContext = struct {
        tree: *const Tree,
        area: Rect,
        buf: *Buffer,
        /// Visible row index of the node being considered.
        index: usize = 0,
        /// Next screen row to draw into.
        y: u16 = 0,

        fn renderNodes(self: *RenderContext, nodes: []const TreeNode, depth: u16) void {
            for (nodes) |node| {
                const row = self.index;
                self.index += 1;

                if (row >= self.tree.offset) {
                    const screen_y = self.area.y + self.y;
                    if (screen_y >= self.area.bottom()) return;
                    self.renderNode(node, depth, screen_y, row);
                    self.y += 1;
                }
                if (node.expanded) self.renderNodes(node.children, depth + 1);
            }
        }

        fn renderNode(self: *RenderContext, node: TreeNode, depth: u16, y: u16, row: usize) void {
            const tree = self.tree;
            const is_selected = row == tree.selected;
            const st = if (is_selected) tree.selected_style else tree.style;
            if (is_selected)
                self.buf.fill(.init(self.area.x, y, self.area.width, 1), " ", st);

            const pad = depth * tree.indent;
            if (pad >= self.area.width) return;

            const symbol = if (node.isLeaf())
                tree.leaf_symbol
            else if (node.expanded)
                tree.expanded_symbol
            else
                tree.collapsed_symbol;

            var x = self.area.x + pad;
            const remaining = self.area.width - pad;
            x = self.buf.setString(x, y, symbol, remaining, st);
            const left = self.area.right() -| x;
            _ = self.buf.setString(x, y, text.truncate(node.label, left), left, st);
        }
    };
};

const testing = std.testing;

fn sampleTree() [2]TreeNode {
    return .{
        .{
            .label = "src",
            .children = @constCast(&[_]TreeNode{
                .{ .label = "main.zig" },
                .{ .label = "root.zig" },
            }),
        },
        .{ .label = "README.md" },
    };
}

test "a collapsed tree shows only its roots" {
    var nodes = sampleTree();
    var tree = Tree{ .roots = &nodes };

    try testing.expectEqual(@as(usize, 2), tree.visibleCount());

    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 20, 4));
    defer buf.deinit();
    tree.render(buf.area, &buf);

    try testing.expectEqualStrings("▸", buf.getCell(0, 0).bytes());
    try testing.expectEqualStrings("s", buf.getCell(2, 0).bytes());
    try testing.expectEqualStrings("•", buf.getCell(0, 1).bytes());
}

test "expanding reveals indented children" {
    var nodes = sampleTree();
    var tree = Tree{ .roots = &nodes };

    tree.toggle();
    try testing.expectEqual(@as(usize, 4), tree.visibleCount());

    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 20, 4));
    defer buf.deinit();
    tree.render(buf.area, &buf);

    try testing.expectEqualStrings("▾", buf.getCell(0, 0).bytes());
    // Children are indented by one level.
    try testing.expectEqualStrings("•", buf.getCell(2, 1).bytes());
    try testing.expectEqualStrings("m", buf.getCell(4, 1).bytes());
    try testing.expectEqualStrings("R", buf.getCell(2, 3).bytes());
}

test "toggling a leaf does nothing" {
    var nodes = sampleTree();
    var tree = Tree{ .roots = &nodes, .selected = 1 };
    tree.toggle();
    try testing.expectEqual(@as(usize, 2), tree.visibleCount());
}

test "selection walks into expanded children" {
    var nodes = sampleTree();
    var tree = Tree{ .roots = &nodes };

    tree.expand();
    tree.selectNext();
    try testing.expectEqualStrings("main.zig", tree.selectedNode().?.label);
    tree.selectNext();
    try testing.expectEqualStrings("root.zig", tree.selectedNode().?.label);
    tree.selectNext();
    try testing.expectEqualStrings("README.md", tree.selectedNode().?.label);
    // Clamped at the last visible row.
    tree.selectNext();
    try testing.expectEqualStrings("README.md", tree.selectedNode().?.label);
}

test "collapsing hides children again" {
    var nodes = sampleTree();
    var tree = Tree{ .roots = &nodes };

    tree.expand();
    try testing.expectEqual(@as(usize, 4), tree.visibleCount());
    tree.collapse();
    try testing.expectEqual(@as(usize, 2), tree.visibleCount());
}

test "scrolling skips rows above the offset" {
    var nodes = sampleTree();
    var tree = Tree{ .roots = &nodes };
    tree.expand();
    tree.selected = 3;
    tree.scrollToSelected(2);
    try testing.expectEqual(@as(usize, 2), tree.offset);

    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 20, 2));
    defer buf.deinit();
    tree.render(buf.area, &buf);

    // Rows 2 and 3: "root.zig" (indented) then "README.md".
    try testing.expectEqualStrings("r", buf.getCell(4, 0).bytes());
    try testing.expectEqualStrings("R", buf.getCell(2, 1).bytes());
}

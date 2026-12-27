//! `Tree`: a collapsible hierarchy rendered as an indented list.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const geometry = @import("../geometry.zig");
const style_mod = @import("../style.zig");
const text = @import("../text.zig");

const Buffer = buffer_mod.Buffer;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;
const Viewport = @import("../viewport.zig").Viewport;

/// A node in the hierarchy. `expanded` is mutable state, so the tree
/// borrows nodes mutably; keep them in your model.
pub const TreeNode = struct {
    label: []const u8,
    children: []TreeNode = &.{},
    expanded: bool = false,
    /// Free for callers to tag nodes with their own identifier.
    id: u32 = 0,
    /// `unloaded` children are fetched when the node is first expanded, see
    /// `Tree.takeRequest`.
    state: enum { ready, unloaded, loading } = .ready,

    pub fn isLeaf(self: TreeNode) bool {
        return self.children.len == 0 and self.state == .ready;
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
    loading_symbol: []const u8 = "⋯ ",
    /// Whether `handleKey` reacts.
    focused: bool = true,
    /// Draw lines from parents to children. Needs an `indent` of 2 or more.
    guides: bool = false,
    guide_style: Style = Style.default.withDim(),
    /// Rows Page Up and Page Down move by. `scrollToSelected` keeps it at
    /// the height of the tree.
    page: u16 = 10,
    /// A node that was expanded and has yet to load, see `takeRequest`.
    request: ?*TreeNode = null,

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

    /// The row a node is on, or null while a parent is collapsed.
    pub fn indexOf(self: *const Tree, node: *const TreeNode) ?usize {
        var counter: usize = 0;
        return findIndex(self.roots, node, &counter);
    }

    fn findIndex(nodes: []const TreeNode, target: *const TreeNode, counter: *usize) ?usize {
        for (nodes) |*node| {
            if (node == target) return counter.*;
            counter.* += 1;
            if (node.expanded) {
                if (findIndex(node.children, target, counter)) |found| return found;
            }
        }
        return null;
    }

    /// Selects the first node with this `id`, expanding its parents.
    /// Returns whether there is one.
    pub fn selectId(self: *Tree, id: u32) bool {
        const node = revealId(self.roots, id) orelse return false;
        self.selected = self.indexOf(node).?;
        return true;
    }

    fn revealId(nodes: []TreeNode, id: u32) ?*TreeNode {
        for (nodes) |*node| {
            if (node.id == id) return node;
            if (revealId(node.children, id)) |found| {
                node.expanded = true;
                return found;
            }
        }
        return null;
    }

    /// The parent of a node, or null for a root.
    pub fn parentOf(self: *Tree, node: *const TreeNode) ?*TreeNode {
        return findParent(self.roots, node);
    }

    fn findParent(nodes: []TreeNode, target: *const TreeNode) ?*TreeNode {
        for (nodes) |*node| {
            for (node.children) |*child| if (child == target) return node;
            if (findParent(node.children, target)) |found| return found;
        }
        return null;
    }

    /// Opens or closes a node, keeping the selection on the same node. If
    /// that one disappears, its closed parent is selected.
    pub fn setExpanded(self: *Tree, node: *TreeNode, expanded: bool) void {
        if (node.isLeaf() or node.expanded == expanded) return;
        const kept = self.selectedNode();
        node.expanded = expanded;
        if (expanded and node.state == .unloaded) {
            node.state = .loading;
            self.request = node;
        }
        if (kept) |selected_node|
            self.selected = self.indexOf(selected_node) orelse self.indexOf(node) orelse self.selected;
    }

    /// The node that was just expanded for the first time, once. Load its
    /// children, set them, and set its `state` to `.ready`:
    ///
    /// ```zig
    /// if (self.tree.takeRequest()) |node| return .start(node, loadChildren);
    /// ```
    pub fn takeRequest(self: *Tree) ?*TreeNode {
        defer self.request = null;
        return self.request;
    }

    /// Expands or collapses the selected node. Leaves are unaffected.
    pub fn toggle(self: *Tree) void {
        const node = self.selectedNode() orelse return;
        self.setExpanded(node, !node.expanded);
    }

    pub fn expand(self: *Tree) void {
        self.setExpanded(self.selectedNode() orelse return, true);
    }

    pub fn collapse(self: *Tree) void {
        self.setExpanded(self.selectedNode() orelse return, false);
    }

    pub fn selectNext(self: *Tree) void {
        self.move(.down);
    }

    pub fn selectPrevious(self: *Tree) void {
        self.move(.up);
    }

    fn move(self: *Tree, by: Viewport.Move) void {
        self.selected = (Viewport{ .total = self.visibleCount(), .height = self.page }).moved(self.selected, by);
    }

    /// Up, Down, paging, Home and End move. Right opens a node, then goes to
    /// its first child. Left closes it, then goes to its parent. Enter and
    /// Space open or close. Returns whether the key was consumed.
    pub fn handleKey(self: *Tree, key: Key) bool {
        if (!self.focused) return false;
        if (Viewport.Move.fromKey(key)) |by| {
            self.move(by);
            return true;
        }
        if (key.mods.ctrl or key.mods.alt) return false;
        const node = self.selectedNode() orelse return false;
        if (key.is(.right)) {
            if (!node.expanded) self.expand() else if (node.children.len > 0) self.move(.down);
            return true;
        }
        if (key.is(.left)) {
            if (node.expanded and !node.isLeaf()) {
                self.collapse();
            } else if (self.parentOf(node)) |parent| self.selected = self.indexOf(parent).?;
            return true;
        }
        if (key.is(.enter) or key.matches(' ', .{})) {
            // Enter on a leaf is for the caller to act on.
            if (node.isLeaf()) return false;
            self.toggle();
            return true;
        }
        return false;
    }

    /// A left press selects the node under it, on its symbol also opens or
    /// closes it, and the wheel scrolls. Returns whether the event was
    /// consumed. `area` is the one passed to `render`.
    pub fn handleMouse(self: *Tree, event: MouseEvent, area: Rect) bool {
        if (!area.contains(event.position())) return false;
        const view: Viewport = .{ .total = self.visibleCount(), .height = area.height, .offset = self.offset };
        if (event.scrolled(self.offset, view.maxOffset())) |offset| {
            self.offset = offset;
            return true;
        }
        if (!event.isLeft(.press)) return false;
        self.selected = view.rowAt(area, event.position()) orelse return false;
        const node = self.selectedNode().?;
        const x = area.x +| self.depthOf(node) *| self.indent;
        const symbol_width = text.width(if (node.expanded) self.expanded_symbol else self.collapsed_symbol);
        if (event.col >= x and event.col < x +| symbol_width) self.toggle();
        return true;
    }

    /// 0 for a root.
    pub fn depthOf(self: *Tree, node: *const TreeNode) u16 {
        var depth: u16 = 0;
        var at = node;
        while (self.parentOf(at)) |parent| : (at = parent) depth += 1;
        return depth;
    }

    /// What is drawn before the name of a node.
    pub fn symbolOf(self: *const Tree, node: *const TreeNode) []const u8 {
        if (node.state == .loading) return self.loading_symbol;
        if (node.isLeaf()) return self.leaf_symbol;
        return if (node.expanded) self.expanded_symbol else self.collapsed_symbol;
    }

    pub fn scrollToSelected(self: *Tree, height: u16) void {
        self.page = @max(height, 1);
        self.offset = (Viewport{ .total = self.visibleCount(), .height = height, .offset = self.offset })
            .reveal(self.selected);
    }

    pub fn render(self: Tree, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        var ctx: RenderContext = .{ .tree = &self, .area = area, .buf = buf };
        ctx.renderNodes(self.roots, 0, 0);
    }

    const RenderContext = struct {
        tree: *const Tree,
        area: Rect,
        buf: *Buffer,
        /// Visible row index of the node being considered.
        index: usize = 0,
        /// Next screen row to draw into.
        y: u16 = 0,

        /// `open` has a bit for each level above whose line goes on
        /// further down.
        fn renderNodes(self: *RenderContext, nodes: []const TreeNode, depth: u16, open: u64) void {
            for (nodes, 1..) |node, n| {
                const more = n < nodes.len;
                const row = self.index;
                self.index += 1;

                if (row >= self.tree.offset) {
                    const screen_y = self.area.y + self.y;
                    if (screen_y >= self.area.bottom()) return;
                    self.renderNode(node, depth, screen_y, row);
                    if (self.tree.guides) self.renderGuides(depth, open, more, screen_y, row);
                    self.y += 1;
                }
                const below = if (more and depth < 64) open | @as(u64, 1) << @intCast(depth) else open;
                if (node.expanded) self.renderNodes(node.children, depth + 1, below);
            }
        }

        fn renderGuides(self: *RenderContext, depth: u16, open: u64, more: bool, y: u16, row: usize) void {
            const tree = self.tree;
            if (tree.indent < 2) return;
            const st = if (row == tree.selected) tree.guide_style.over(tree.selected_style) else tree.guide_style;
            // A node at depth d hangs from the line of depth d - 1. Roots
            // have none.
            for (1..@as(usize, depth) + 1) |level| {
                const x = self.area.x +| @as(u16, @intCast(level - 1)) *| tree.indent;
                if (x + 1 >= self.area.right()) return;
                const goes_on = if (level == depth) more else level < 64 and open & @as(u64, 1) << @intCast(level) != 0;
                const symbol = if (level == depth) (if (goes_on) "├" else "└") else if (goes_on) "│" else " ";
                _ = self.buf.setCell(x, y, symbol, st);
                if (level == depth) self.buf.fill(.init(x + 1, y, @min(tree.indent - 1, self.area.right() - x - 1), 1), "─", st);
            }
        }

        fn renderNode(self: *RenderContext, node: TreeNode, depth: u16, y: u16, row: usize) void {
            const tree = self.tree;
            const is_selected = row == tree.selected;
            const st = if (is_selected) tree.selected_style else tree.style;
            if (is_selected)
                self.buf.fill(.init(self.area.x, y, self.area.width, 1), " ", st);

            const pad = depth *| tree.indent;
            if (pad >= self.area.width) return;

            const symbol = tree.symbolOf(&node);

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

const expectRender = @import("../testing.zig").expectRender;

const Food = struct {
    soups: [2]TreeNode = .{ .{ .label = "Ramen", .id = 11 }, .{ .label = "Pho", .id = 12 } },
    mains: [2]TreeNode = undefined,
    roots: [2]TreeNode = undefined,

    fn tree(self: *Food) Tree {
        self.mains = .{ .{ .label = "Soups", .children = &self.soups, .expanded = true, .id = 1 }, .{ .label = "Tacos", .id = 2 } };
        self.roots = .{ .{ .label = "Mains", .children = &self.mains, .expanded = true, .id = 3 }, .{ .label = "Drinks", .state = .unloaded, .id = 4 } };
        return .{ .roots = &self.roots };
    }
};

test "guides connect children to parents" {
    var food: Food = .{};
    var tree = food.tree();
    tree.guides = true;
    tree.selected = 99;
    try expectRender(testing.allocator, 12, 6, tree,
        \\▾ Mains
        \\├─▾ Soups
        \\│ ├─• Ramen
        \\│ └─• Pho
        \\└─• Tacos
        \\▸ Drinks
    );
}

test "the selection stays on its node when others fold" {
    var food: Food = .{};
    var tree = food.tree();
    tree.selected = 4; // Tacos
    tree.setExpanded(&food.mains[0], false);
    try testing.expectEqualStrings("Tacos", tree.selectedNode().?.label);
    tree.setExpanded(&food.roots[0], false);
    try testing.expectEqualStrings("Mains", tree.selectedNode().?.label);
    try testing.expect(tree.selectId(12));
    try testing.expectEqualStrings("Pho", tree.selectedNode().?.label);
    try testing.expectEqual(3, tree.selected);
    try testing.expect(!tree.selectId(77));
}

test "left and right walk the tree, and expanding asks for children once" {
    var food: Food = .{};
    var tree = food.tree();
    const left: Key = .{ .code = .left };
    const right: Key = .{ .code = .right };
    tree.selected = 3;
    try testing.expect(tree.handleKey(left));
    try testing.expectEqualStrings("Soups", tree.selectedNode().?.label);
    _ = tree.handleKey(left);
    _ = tree.handleKey(left);
    try testing.expectEqualStrings("Mains", tree.selectedNode().?.label);
    _ = tree.handleKey(.{ .code = .end });
    _ = tree.handleKey(right);
    const node = tree.takeRequest().?;
    try testing.expectEqualStrings("Drinks", node.label);
    try testing.expectEqual(null, tree.takeRequest());
    try testing.expectEqual(.loading, node.state);
    var loaded = [_]TreeNode{.{ .label = "Tea" }};
    node.children = &loaded;
    node.state = .ready;
    _ = tree.handleKey(right);
    try testing.expectEqualStrings("Tea", tree.selectedNode().?.label);
    try testing.expect(!tree.handleKey(.{ .code = .enter }));
}

test "a click selects, and on the symbol folds" {
    var food: Food = .{};
    var tree = food.tree();
    const area: Rect = .init(1, 1, 12, 4);
    var press: MouseEvent = .{ .col = 6, .row = 2, .button = .left, .action = .press };
    try testing.expect(tree.handleMouse(press, area));
    try testing.expectEqual(1, tree.selected);
    try testing.expect(food.mains[0].expanded);
    press.col = 3;
    _ = tree.handleMouse(press, area);
    try testing.expect(!food.mains[0].expanded);
    press.row = 6;
    try testing.expect(!tree.handleMouse(press, area));
}

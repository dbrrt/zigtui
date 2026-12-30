//! `CallHierarchy`: callers or callees of a function, indented by depth with
//! each call site and repeat count.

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

pub const CallNode = struct {
    symbol: []const u8,
    file: []const u8 = "",
    line: u32 = 0,
    depth: u8 = 0,
    calls: u32 = 1,
};

pub const CallHierarchy = struct {
    root: []const u8 = "",
    direction: enum { incoming, outgoing } = .incoming,
    nodes: []const CallNode = &.{},
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    focused: bool = true,
    style: Style = .{},
    root_style: Style = Style.default.withFg(.yellow).withBold(),
    symbol_style: Style = Style.default.withFg(.cyan),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = union(enum) { jump: usize, flip_direction };

    /// What the user asked for, once.
    pub fn takeRequest(self: *CallHierarchy) ?Request {
        return rows.take(&self.request);
    }

    fn hasHeader(self: CallHierarchy, area: Rect) bool {
        return area.height > 1 and self.root.len > 0;
    }

    fn listRect(self: CallHierarchy, area: Rect) Rect {
        return if (self.hasHeader(area)) rows.below(area, 1) else area;
    }

    /// Tab or `m` switches between callers and callees, and Enter jumps to the
    /// selected call site.
    pub fn handleKey(self: *CallHierarchy, key: Key, area: Rect) bool {
        if (!self.focused) return false;
        if (key.is(.tab) or key.matches('m', .{})) {
            self.direction = if (self.direction == .incoming) .outgoing else .incoming;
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

    /// Clicking the header switches direction, a double click on a node jumps
    /// to it, and the wheel scrolls.
    pub fn handleMouse(self: *CallHierarchy, event: MouseEvent, area: Rect) bool {
        if (!area.contains(event.position())) return false;
        if (self.hasHeader(area) and event.row == area.y and event.isLeft(.press)) {
            self.direction = if (self.direction == .incoming) .outgoing else .incoming;
            self.selected = 0;
            self.offset = 0;
            self.request = .flip_direction;
            return true;
        }
        const hit = rows.handleMouse(self, event, self.listRect(area), self.nodes.len);
        if (hit == .row and event.clicks == 2) self.request = .{ .jump = hit.row };
        return hit != .none;
    }

    pub fn render(self: CallHierarchy, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const arrow = if (self.direction == .incoming) "← " else "→ ";
        const meta = self.meta_style.over(self.style);
        if (self.hasHeader(area)) {
            const head = rows.rowRect(area, 0);
            const label = if (self.direction == .incoming) "← callers of " else "→ calls from ";
            var rest = rows.left(head, label, meta, buf);
            rest = rows.rightFmt(rest, 4, "{d}", .{self.nodes.len}, meta, buf);
            rows.cut(rest, self.root, self.root_style.over(self.style), buf);
        }
        if (self.nodes.len == 0) return;

        const list = self.listRect(area);
        var it = rows.visible(self, self.nodes.len, list);
        while (it.next()) |row| {
            const node = self.nodes[row.index];
            const base = rows.start(self, row.rect, row.index == @min(self.selected, self.nodes.len - 1), buf);
            const row_meta = self.meta_style.over(base);
            const indent = @min(@as(usize, node.depth) * 2, row.rect.width / 3);
            var rest = rows.skip(row.rect, indent);
            rest = rows.left(rest, arrow, row_meta, buf);
            if (node.file.len > 0) {
                var loc_buf: [128]u8 = undefined;
                const loc = if (node.line > 0)
                    std.fmt.bufPrint(&loc_buf, "{s}:{d}", .{ node.file, node.line }) catch node.file
                else
                    node.file;
                rest = rows.right(rest, loc, 8, row_meta, buf);
            }
            if (node.calls > 1) {
                var num_buf: [32]u8 = undefined;
                var cnt_buf: [36]u8 = undefined;
                const cnt = std.fmt.bufPrint(&cnt_buf, "{s}×", .{format.compact(@floatFromInt(node.calls), &num_buf)}) catch "";
                rest = rows.right(rest, cnt, 6, row_meta, buf);
            }
            rows.cut(rest, node.symbol, self.symbol_style.over(base), buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "call hierarchy indentation, counts and direction toggle" {
    var tree: CallHierarchy = .{
        .root = "totalBill",
        .nodes = &.{
            .{ .symbol = "closeTable", .file = "pay.zig", .line = 44, .calls = 2 },
            .{ .symbol = "handleKey", .file = "app.zig", .line = 91, .depth = 1 },
            .{ .symbol = "printReceipt", .file = "print.zig", .line = 18 },
        },
    };
    try expectRender(testing.allocator, 42, 4, tree,
        \\← callers of totalBill                   3
        \\← closeTable                 2× pay.zig:44
        \\  ← handleKey                   app.zig:91
        \\← printReceipt                print.zig:18
    );
    const area: Rect = .init(0, 0, 42, 4);
    try testing.expect(tree.handleKey(.{ .code = .enter }, area));
    try testing.expectEqual(CallHierarchy.Request{ .jump = 0 }, tree.takeRequest().?);
    try testing.expect(tree.handleKey(.{ .code = .tab }, area));
    try testing.expectEqual(.outgoing, tree.direction);
    try testing.expectEqual(CallHierarchy.Request.flip_direction, tree.takeRequest().?);
    try expectRender(testing.allocator, 0, 0, tree, "");
    try expectRender(testing.allocator, 1, 1, tree, "→");
}

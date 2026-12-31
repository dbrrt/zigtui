//! `McpResourceTree`: connected MCP server URI tree browsing exposed files,
//! database schemas, and active live-update subscriptions.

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

pub const McpResourceKind = enum {
    server,
    file,
    schema,
    stream,
};

pub const McpResource = struct {
    uri: []const u8,
    label: []const u8 = "",
    mime: []const u8 = "",
    depth: u8 = 0,
    kind: McpResourceKind = .file,
    subscribed: bool = false,
};

pub const McpResourceTree = struct {
    title: []const u8 = "MCP Resources",
    resources: []const McpResource = &.{},
    selected: usize = 0,
    show_mime: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No MCP resources",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    server_info_style: Style = Style.default.withFg(.cyan).withBold(),
    schema_accent_style: Style = Style.default.withFg(.magenta),
    sub_success_style: Style = Style.default.withFg(.green).withBold(),
    border_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn subscribedCount(self: McpResourceTree) usize {
        var count: usize = 0;
        for (self.resources) |r| {
            if (r.subscribed) count += 1;
        }
        return count;
    }

    fn kindGlyph(k: McpResourceKind) []const u8 {
        return switch (k) {
            .server => "▼",
            .file => "•",
            .schema => "■",
            .stream => "●",
        };
    }

    fn kindStyle(self: McpResourceTree, k: McpResourceKind) Style {
        return switch (k) {
            .server => self.server_info_style.over(self.style),
            .schema => self.schema_accent_style.over(self.style),
            .stream => self.sub_success_style.over(self.style),
            .file => self.label_style.over(self.style),
        };
    }

    pub fn handleKey(self: *McpResourceTree, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('m', .{})) {
            self.show_mime = !self.show_mime;
            return true;
        }
        const n = self.resources.len;
        if (n == 0) return false;
        const cur: usize = @min(self.selected, n - 1);
        if (key.is(.up) or key.matches('k', .{})) {
            self.selected = cur -| 1;
            return true;
        }
        if (key.is(.down) or key.matches('j', .{})) {
            self.selected = @min(cur + 1, n - 1);
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *McpResourceTree, event: MouseEvent, area: Rect) bool {
        const n = self.resources.len;
        if (n == 0 or area.isEmpty() or !area.contains(event.position())) return false;
        const cur: usize = @min(self.selected, n - 1);
        if (event.action == .scroll_up) {
            self.selected = cur -| 1;
            return true;
        }
        if (event.action == .scroll_down) {
            self.selected = @min(cur + 1, n - 1);
            return true;
        }
        if (event.isLeft(.press)) {
            const has_hdr = self.show_header and area.height > 1;
            const body = rows.below(area, @intFromBool(has_hdr));
            if (body.isEmpty() or !body.contains(event.position())) return false;
            const vis: usize = body.height;
            const top: usize = if (cur >= vis) cur - vis + 1 else 0;
            self.selected = @min(top + (event.row - body.y), n - 1);
            return true;
        }
        return false;
    }

    pub fn render(self: McpResourceTree, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.resources.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const subs = self.subscribedCount();
        const sub_st = self.sub_success_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} nodes sub:{d}",
                .{ n, subs },
                if (subs > 0) sub_st else meta,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;
        const brd_st = self.border_style.over(self.style);

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const res = self.resources[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (res.subscribed) {
                rem = rows.right(rem, "[SUB]", 4, sub_st, buf);
            }
            if (self.show_mime and res.mime.len > 0) {
                rem = rows.rightFmt(rem, 4, "{s} ", .{res.mime}, meta, buf);
            }

            const indent: u8 = @min(res.depth, 4);
            var d: u8 = 0;
            while (d < indent and rem.width > 4) : (d += 1) {
                rem = rows.left(rem, "│ ", brd_st, buf);
            }

            const k_st = self.kindStyle(res.kind);
            var gbuf: [8]u8 = undefined;
            const gtxt = std.fmt.bufPrint(&gbuf, "{s} ", .{kindGlyph(res.kind)}) catch "";
            rem = rows.left(rem, gtxt, k_st, buf);

            const txt = if (res.label.len > 0) res.label else res.uri;
            rows.cut(
                rem,
                txt,
                if (is_sel) self.selected_style.over(self.style) else k_st,
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "mcp resource tree counts live subscriptions and toggles mime display" {
    var mrt: McpResourceTree = .{
        .title = "MCP Resources",
        .resources = &.{
            .{ .uri = "mcp://pantry-db", .label = "pantry-db", .kind = .server },
            .{ .uri = "postgres://pantry/stock", .label = "schema: stock_lots", .mime = "sql", .depth = 1, .kind = .schema },
            .{ .uri = "pantry://orders/live", .label = "orders/live", .mime = "ndjson", .depth = 1, .kind = .stream, .subscribed = true },
            .{ .uri = "file:///recipes/risotto.md", .label = "risotto.md", .mime = "md", .depth = 1, .kind = .file },
        },
    };
    try testing.expectEqual(@as(usize, 1), mrt.subscribedCount());
    try testing.expect(mrt.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), mrt.selected);
    try testing.expect(mrt.handleKey(.{ .code = .{ .char = 'm' } }));
    try testing.expect(!mrt.show_mime);
    try testing.expect(mrt.handleMouse(.{ .col = 8, .row = 3, .button = .left, .action = .press }, .init(0, 0, 52, 6)));
    try testing.expectEqual(@as(usize, 2), mrt.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 52, 6));
    defer buf.deinit();
    mrt.render(.init(0, 0, 52, 6), &buf);
    try expectRender(testing.allocator, 0, 0, mrt, "");
    try expectRender(testing.allocator, 1, 1, McpResourceTree{}, "N");
}

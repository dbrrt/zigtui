//! `McpPromptList`: server-advertised MCP prompt templates listing server
//! namespace, required argument chips, description preview, and invoke requests.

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

pub const McpPromptItem = struct {
    server: []const u8,
    name: []const u8,
    required_args: []const []const u8 = &.{},
    description: []const u8 = "",
};

pub const McpPromptList = struct {
    title: []const u8 = "MCP Prompts",
    items: []const McpPromptItem = &.{},
    selected: usize = 0,
    invoke_requested: ?usize = null,
    show_header: bool = true,
    empty_text: []const u8 = "No MCP prompts advertised",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    server_info_style: Style = Style.default.withFg(.magenta),
    prompt_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    arg_warning_style: Style = Style.default.withFg(.yellow),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn takeInvoke(self: *McpPromptList) ?usize {
        const req = self.invoke_requested;
        self.invoke_requested = null;
        return req;
    }

    pub fn handleKey(self: *McpPromptList, key: Key) bool {
        const n = self.items.len;
        if (!self.focused or n == 0) return false;
        const cur: usize = @min(self.selected, n - 1);
        if (key.is(.up) or key.matches('k', .{})) {
            self.selected = cur -| 1;
            return true;
        }
        if (key.is(.down) or key.matches('j', .{})) {
            self.selected = @min(cur + 1, n - 1);
            return true;
        }
        if (key.is(.enter)) {
            self.invoke_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *McpPromptList, event: MouseEvent, area: Rect) bool {
        const n = self.items.len;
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
            const has_desc = body.height >= 3 and self.items[cur].description.len > 0;
            const list_h: u16 = if (has_desc) body.height - 1 else body.height;
            if (event.row >= body.y + list_h) return false;
            const vis: usize = list_h;
            const top: usize = if (cur >= vis) cur - vis + 1 else 0;
            const next = @min(top + (event.row - body.y), n - 1);
            if (next == cur) self.invoke_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: McpPromptList, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.items.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(hdr, 6, "{d} templates", .{n}, meta, buf);
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const cur_item = self.items[sel];
        const has_desc = body.height >= 3 and cur_item.description.len > 0;
        const list_h: u16 = if (has_desc) body.height - 1 else body.height;
        const vis: usize = list_h;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        const srv_st = self.server_info_style.over(self.style);
        const prm_st = self.prompt_accent_style.over(self.style);
        const arg_st = self.arg_warning_style.over(self.style);

        var r: u16 = 0;
        while (r < list_h and top + r < n) : (r += 1) {
            const idx = top + r;
            const it = self.items[idx];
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

            var sbuf: [28]u8 = undefined;
            const stxt = std.fmt.bufPrint(&sbuf, "{s}:", .{it.server}) catch it.server;
            rem = rows.left(rem, stxt, srv_st, buf);

            var nbuf: [36]u8 = undefined;
            const ntxt = std.fmt.bufPrint(&nbuf, "/{s} ", .{it.name}) catch it.name;
            rem = rows.left(
                rem,
                ntxt,
                if (is_sel) self.selected_style.over(self.style) else prm_st,
                buf,
            );

            for (it.required_args) |a| {
                if (rem.width < 4) break;
                var abuf: [28]u8 = undefined;
                const atxt = std.fmt.bufPrint(&abuf, "<{s}*> ", .{a}) catch a;
                rem = rows.left(rem, atxt, arg_st, buf);
            }
        }

        if (has_desc) {
            var dbuf: [96]u8 = undefined;
            const dtxt = std.fmt.bufPrint(&dbuf, "  ▸ {s}", .{cur_item.description}) catch cur_item.description;
            rows.cut(.init(body.x, body.y + list_h, body.width, 1), dtxt, meta, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "mcp prompt list browses server templates and records invoke requests" {
    var mpl: McpPromptList = .{
        .title = "MCP Prompts",
        .items = &.{
            .{ .server = "cellar", .name = "pair-course", .required_args = &.{ "dish", "course" }, .description = "Match vintage bottles from cellar inventory." },
            .{ .server = "pantry", .name = "cost-recipe", .required_args = &.{"recipe_id"}, .description = "Compute per-portion food cost percentage." },
        },
    };
    try testing.expect(mpl.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), mpl.selected);
    try testing.expect(mpl.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), mpl.takeInvoke());
    try testing.expect(mpl.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 52, 5)));
    try testing.expectEqual(@as(usize, 0), mpl.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 52, 5));
    defer buf.deinit();
    mpl.render(.init(0, 0, 52, 5), &buf);
    try expectRender(testing.allocator, 0, 0, mpl, "");
    try expectRender(testing.allocator, 1, 1, McpPromptList{}, "N");
}

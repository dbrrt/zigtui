//! `PromptLibrary`: categorized saved-prompt browser showing version tags,
//! `{{variable}}` chips, token counts, preview line, and insert requests.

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

pub const SavedPrompt = struct {
    category: []const u8,
    name: []const u8,
    version: []const u8 = "v1",
    variables: []const []const u8 = &.{},
    preview: []const u8 = "",
    tokens: u32 = 0,
};

pub const PromptLibrary = struct {
    title: []const u8 = "Prompt Library",
    prompts: []const SavedPrompt = &.{},
    selected: usize = 0,
    insert_requested: ?usize = null,
    show_header: bool = true,
    empty_text: []const u8 = "No saved prompts",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    category_info_style: Style = Style.default.withFg(.magenta),
    version_success_style: Style = Style.default.withFg(.green),
    var_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn takeInsertRequest(self: *PromptLibrary) ?usize {
        const req = self.insert_requested;
        self.insert_requested = null;
        return req;
    }

    pub fn handleKey(self: *PromptLibrary, key: Key) bool {
        const n = self.prompts.len;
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
            self.insert_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *PromptLibrary, event: MouseEvent, area: Rect) bool {
        const n = self.prompts.len;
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
            const has_prev = body.height >= 3 and self.prompts[cur].preview.len > 0;
            const list_h: u16 = if (has_prev) body.height - 1 else body.height;
            if (event.row >= body.y + list_h) return false;
            const vis: usize = list_h;
            const top: usize = if (cur >= vis) cur - vis + 1 else 0;
            const next = @min(top + (event.row - body.y), n - 1);
            if (next == cur) self.insert_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: PromptLibrary, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.prompts.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(hdr, 6, "{d}/{d} [Enter:insert]", .{ sel + 1, n }, meta, buf);
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const sp = self.prompts[sel];
        const has_prev = body.height >= 3 and sp.preview.len > 0;
        const list_h: u16 = if (has_prev) body.height - 1 else body.height;
        const vis: usize = list_h;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        const cat_st = self.category_info_style.over(self.style);
        const ver_st = self.version_success_style.over(self.style);
        const var_st = self.var_accent_style.over(self.style);

        var r: u16 = 0;
        while (r < list_h and top + r < n) : (r += 1) {
            const idx = top + r;
            const p = self.prompts[idx];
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
            rem = rows.rightFmt(rem, 4, "{d}t", .{p.tokens}, meta, buf);
            rem = rows.rightFmt(rem, 4, "{s} ", .{p.version}, ver_st, buf);

            var cbuf: [28]u8 = undefined;
            const ctxt = std.fmt.bufPrint(&cbuf, "[{s}] ", .{p.category}) catch p.category;
            rem = rows.left(rem, ctxt, cat_st, buf);

            var nbuf: [36]u8 = undefined;
            const ntxt = std.fmt.bufPrint(&nbuf, "{s} ", .{p.name}) catch p.name;
            rem = rows.left(
                rem,
                ntxt,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );

            for (p.variables) |v| {
                if (rem.width < 4) break;
                var vbuf: [28]u8 = undefined;
                const vtxt = std.fmt.bufPrint(&vbuf, "{{{{{s}}}}} ", .{v}) catch v;
                rem = rows.left(rem, vtxt, var_st, buf);
            }
        }

        if (has_prev) {
            var pbuf: [96]u8 = undefined;
            const ptxt = std.fmt.bufPrint(&pbuf, "  ▸ {s}", .{sp.preview}) catch sp.preview;
            rows.cut(.init(body.x, body.y + list_h, body.width, 1), ptxt, meta, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "prompt library browses categorized templates and emits insert requests" {
    var pl: PromptLibrary = .{
        .title = "Chef Prompts",
        .prompts = &.{
            .{ .category = "menu", .name = "Wine Pairing", .version = "v4", .variables = &.{ "dish", "cap" }, .preview = "Suggest 2 wines for {{dish}} under {{cap}}.", .tokens = 168 },
            .{ .category = "prep", .name = "Mise Checklist", .version = "v2", .variables = &.{"covers"}, .preview = "Build station prep timeline for {{covers}} covers.", .tokens = 214 },
        },
    };
    try testing.expect(pl.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), pl.selected);
    try testing.expect(pl.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), pl.takeInsertRequest());
    try testing.expect(pl.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 52, 5)));
    try testing.expectEqual(@as(usize, 0), pl.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 52, 5));
    defer buf.deinit();
    pl.render(.init(0, 0, 52, 5), &buf);
    try expectRender(testing.allocator, 0, 0, pl, "");
    try expectRender(testing.allocator, 1, 1, PromptLibrary{}, "N");
}

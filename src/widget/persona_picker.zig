//! `PersonaPicker`: agent profile selector displaying avatar badge, model
//! preset, enabled tool count, active checkmark, and tone description.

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

pub const AgentPersona = struct {
    avatar: []const u8 = "●",
    name: []const u8,
    model: []const u8,
    tool_count: u16 = 0,
    tone: []const u8 = "",
};

pub const PersonaPicker = struct {
    title: []const u8 = "Agent Persona",
    personas: []const AgentPersona = &.{},
    selected: usize = 0,
    active: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No agent personas",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    active_success_style: Style = Style.default.withFg(.green).withBold(),
    model_info_style: Style = Style.default.withFg(.cyan),
    tools_accent_style: Style = Style.default.withFg(.magenta),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn handleKey(self: *PersonaPicker, key: Key) bool {
        const n = self.personas.len;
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
        if (key.is(.enter) or key.matches(' ', .{})) {
            self.active = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *PersonaPicker, event: MouseEvent, area: Rect) bool {
        const n = self.personas.len;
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
            const has_tone = body.height >= 3 and self.personas[cur].tone.len > 0;
            const list_h: u16 = if (has_tone) body.height - 1 else body.height;
            if (event.row >= body.y + list_h) return false;
            const vis: usize = list_h;
            const top: usize = if (cur >= vis) cur - vis + 1 else 0;
            const next = @min(top + (event.row - body.y), n - 1);
            self.selected = next;
            self.active = next;
            return true;
        }
        return false;
    }

    pub fn render(self: PersonaPicker, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.personas.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const act: usize = @min(self.active, n - 1);
        const act_p = self.personas[act];

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "active: {s}",
                .{act_p.name},
                self.active_success_style.over(self.style),
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const sp = self.personas[sel];
        const has_tone = body.height >= 3 and sp.tone.len > 0;
        const list_h: u16 = if (has_tone) body.height - 1 else body.height;
        const vis: usize = list_h;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        const act_st = self.active_success_style.over(self.style);
        const mod_st = self.model_info_style.over(self.style);
        const tl_st = self.tools_accent_style.over(self.style);

        var r: u16 = 0;
        while (r < list_h and top + r < n) : (r += 1) {
            const idx = top + r;
            const p = self.personas[idx];
            const is_sel = (idx == sel) and self.focused;
            const is_act = idx == act;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 1) continue;

            _ = buf.setCell(body.x + 1, y, if (is_act) "✓" else "·", if (is_act) act_st else meta);
            if (body.width <= 3) continue;

            var rem: Rect = .init(body.x + 3, y, body.width - 3, 1);
            rem = rows.rightFmt(rem, 4, "{d} tools", .{p.tool_count}, tl_st, buf);
            rem = rows.rightFmt(rem, 4, "{s} ", .{p.model}, mod_st, buf);

            if (p.avatar.len > 0) {
                rem = rows.left(rem, p.avatar, act_st, buf);
                rem = rows.left(rem, " ", self.style, buf);
            }
            rows.cut(
                rem,
                p.name,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }

        if (has_tone) {
            var tbuf: [96]u8 = undefined;
            const ttxt = std.fmt.bufPrint(&tbuf, "  Tone: {s}", .{sp.tone}) catch sp.tone;
            rows.cut(.init(body.x, body.y + list_h, body.width, 1), ttxt, meta, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "persona picker selects and activates agent profiles" {
    var pp: PersonaPicker = .{
        .title = "Kitchen Personas",
        .personas = &.{
            .{ .avatar = "S", .name = "Sommelier", .model = "sonnet-4", .tool_count = 6, .tone = "Warm, terroir-focused pairing advice" },
            .{ .avatar = "P", .name = "Pastry Scientist", .model = "opus-4", .tool_count = 9, .tone = "Exact ratios, hydration, and bake curves" },
        },
    };
    try testing.expect(pp.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), pp.selected);
    try testing.expect(pp.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(usize, 1), pp.active);
    try testing.expect(pp.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 50, 5)));
    try testing.expectEqual(@as(usize, 0), pp.active);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 50, 5));
    defer buf.deinit();
    pp.render(.init(0, 0, 50, 5), &buf);
    try expectRender(testing.allocator, 0, 0, pp, "");
    try expectRender(testing.allocator, 1, 1, PersonaPicker{}, "N");
}

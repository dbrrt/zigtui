//! `LabelPicker`: multi-select forge label popup with color tags,
//! descriptions, and inline create-label action.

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

pub const ForgeLabelOption = struct {
    name: []const u8,
    color_tag: []const u8 = "",
    description: []const u8 = "",
    applied: bool = false,
};

pub const LabelPicker = struct {
    title: []const u8 = "PR Labels",
    filter_query: []const u8 = "",
    labels: []const ForgeLabelOption = &.{},
    selected: usize = 0,
    toggle_requested: ?usize = null,
    create_requested: bool = false,
    show_descriptions: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No forge labels",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    on_success_style: Style = Style.default.withFg(.green).withBold(),
    tag_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    desc_muted_style: Style = Style.default.withDim(),
    create_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn appliedCount(self: LabelPicker) usize {
        var count: usize = 0;
        for (self.labels) |lb| {
            if (lb.applied) count += 1;
        }
        return count;
    }

    pub fn takeToggle(self: *LabelPicker) ?usize {
        const t = self.toggle_requested;
        self.toggle_requested = null;
        return t;
    }

    pub fn takeCreate(self: *LabelPicker) bool {
        const c = self.create_requested;
        self.create_requested = false;
        return c;
    }

    pub fn handleKey(self: *LabelPicker, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('d', .{})) {
            self.show_descriptions = !self.show_descriptions;
            return true;
        }
        if (key.matches('n', .{})) {
            self.create_requested = true;
            return true;
        }
        const n = self.labels.len;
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
        if (key.is(.enter) or key.matches(' ', .{})) {
            self.toggle_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *LabelPicker, event: MouseEvent, area: Rect) bool {
        const n = self.labels.len;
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
            const next = @min(top + (event.row - body.y), n - 1);
            if (next == cur) self.toggle_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: LabelPicker, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.labels.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const on_st = self.on_success_style.over(self.style);
        const tag_st = self.tag_accent_style.over(self.style);
        const dsc_st = self.desc_muted_style.over(self.style);
        const crt_st = self.create_info_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(hdr, 6, "{d} applied [+n new]", .{self.appliedCount()}, crt_st, buf);
            if (self.filter_query.len > 0) {
                var fbuf: [48]u8 = undefined;
                const ftxt = std.fmt.bufPrint(&fbuf, "{s} /{s}", .{ self.title, self.filter_query }) catch self.title;
                rows.cut(hdr, ftxt, self.header_style.over(self.style), buf);
            } else {
                rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
            }
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const lb = self.labels[idx];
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
            rem = rows.left(
                rem,
                if (lb.applied) "[✓] " else "[ ] ",
                if (lb.applied) on_st else meta,
                buf,
            );

            if (lb.color_tag.len > 0) {
                var cbuf: [16]u8 = undefined;
                const ctxt = std.fmt.bufPrint(&cbuf, "■{s} ", .{lb.color_tag}) catch "";
                rem = rows.left(rem, ctxt, tag_st, buf);
            }

            var nbuf: [24]u8 = undefined;
            const ntxt = std.fmt.bufPrint(&nbuf, "{s:<14} ", .{lb.name}) catch lb.name;
            rem = rows.left(
                rem,
                ntxt,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );

            if (self.show_descriptions and lb.description.len > 0) {
                rows.cut(rem, lb.description, dsc_st, buf);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "label picker toggles multi-select forge labels and requests inline creation" {
    var lp: LabelPicker = .{
        .filter_query = "sauce",
        .labels = &.{
            .{ .name = "area:sauces", .color_tag = "#e06c75", .description = "Emulsions & reductions", .applied = true },
            .{ .name = "backport:v1", .color_tag = "#61afef", .description = "Cherry-pick to v1.x", .applied = false },
        },
    };
    try testing.expectEqual(@as(usize, 1), lp.appliedCount());
    try testing.expect(lp.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), lp.selected);
    try testing.expect(lp.handleKey(.{ .code = .{ .char = ' ' } }));
    try testing.expectEqual(@as(?usize, 1), lp.takeToggle());
    try testing.expect(lp.handleKey(.{ .code = .{ .char = 'n' } }));
    try testing.expect(lp.takeCreate());
    try testing.expect(lp.handleKey(.{ .code = .{ .char = 'd' } }));
    try testing.expect(!lp.show_descriptions);
    try testing.expect(lp.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), lp.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    lp.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, lp, "");
    try expectRender(testing.allocator, 1, 1, LabelPicker{}, "N");
}

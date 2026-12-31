//! `GoldenSetBrowser`: curated benchmark test-case manager with tag filtering,
//! expected-tool assertions, and test-case edit requests.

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

pub const GoldenCase = struct {
    id: []const u8,
    tag: []const u8 = "core",
    prompt: []const u8,
    expected_tool: []const u8 = "",
};

pub const GoldenSetBrowser = struct {
    title: []const u8 = "Golden Benchmark Set",
    filter_tag: []const u8 = "",
    cases: []const GoldenCase = &.{},
    selected: usize = 0,
    edit_requested: ?usize = null,
    show_tools: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No golden benchmark cases",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    tag_accent_style: Style = Style.default.withFg(.magenta),
    tool_info_style: Style = Style.default.withFg(.cyan),
    count_success_style: Style = Style.default.withFg(.green).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    fn matchesFilter(self: GoldenSetBrowser, c: GoldenCase) bool {
        return self.filter_tag.len == 0 or std.mem.eql(u8, c.tag, self.filter_tag);
    }

    pub fn matchingCount(self: GoldenSetBrowser) usize {
        var count: usize = 0;
        for (self.cases) |c| {
            if (self.matchesFilter(c)) count += 1;
        }
        return count;
    }

    pub fn takeEdit(self: *GoldenSetBrowser) ?usize {
        const e = self.edit_requested;
        self.edit_requested = null;
        return e;
    }

    pub fn handleKey(self: *GoldenSetBrowser, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('t', .{})) {
            self.show_tools = !self.show_tools;
            return true;
        }
        const m = self.matchingCount();
        if (m == 0) return false;
        const cur: usize = @min(self.selected, m - 1);
        if (key.is(.up) or key.matches('k', .{})) {
            self.selected = cur -| 1;
            return true;
        }
        if (key.is(.down) or key.matches('j', .{})) {
            self.selected = @min(cur + 1, m - 1);
            return true;
        }
        if (key.matches('e', .{}) or key.is(.enter)) {
            var seen: usize = 0;
            for (self.cases, 0..) |c, idx| {
                if (!self.matchesFilter(c)) continue;
                if (seen == cur) {
                    self.edit_requested = idx;
                    return true;
                }
                seen += 1;
            }
        }
        return false;
    }

    pub fn handleMouse(self: *GoldenSetBrowser, event: MouseEvent, area: Rect) bool {
        const m = self.matchingCount();
        if (m == 0 or area.isEmpty() or !area.contains(event.position())) return false;
        const cur: usize = @min(self.selected, m - 1);
        if (event.action == .scroll_up) {
            self.selected = cur -| 1;
            return true;
        }
        if (event.action == .scroll_down) {
            self.selected = @min(cur + 1, m - 1);
            return true;
        }
        if (event.isLeft(.press)) {
            const has_hdr = self.show_header and area.height > 1;
            const body = rows.below(area, @intFromBool(has_hdr));
            if (body.isEmpty() or !body.contains(event.position())) return false;
            const vis: usize = body.height;
            const top: usize = if (cur >= vis) cur - vis + 1 else 0;
            self.selected = @min(top + (event.row - body.y), m - 1);
            return true;
        }
        return false;
    }

    pub fn render(self: GoldenSetBrowser, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const m = self.matchingCount();
        if (m == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, m - 1);
        const tag_st = self.tag_accent_style.over(self.style);
        const tool_st = self.tool_info_style.over(self.style);
        const cnt_st = self.count_success_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            if (self.filter_tag.len > 0) {
                hdr = rows.rightFmt(hdr, 6, "{d}/{d} #{s}", .{ m, self.cases.len, self.filter_tag }, cnt_st, buf);
            } else {
                hdr = rows.rightFmt(hdr, 6, "{d} cases", .{m}, cnt_st, buf);
            }
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var seen: usize = 0;
        var r: u16 = 0;
        for (self.cases) |c| {
            if (!self.matchesFilter(c)) continue;
            defer seen += 1;
            if (seen < top) continue;
            if (r >= body.height) break;

            const is_sel = (seen == sel) and self.focused;
            const y = body.y + r;
            r += 1;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (self.show_tools and c.expected_tool.len > 0) {
                rem = rows.rightFmt(rem, 4, " -> {s}()", .{c.expected_tool}, tool_st, buf);
            }

            var ibuf: [20]u8 = undefined;
            const itxt = std.fmt.bufPrint(&ibuf, "{s} ", .{c.id}) catch c.id;
            rem = rows.left(rem, itxt, meta, buf);

            var tbuf: [24]u8 = undefined;
            const ttxt = std.fmt.bufPrint(&tbuf, "[#{s}] ", .{c.tag}) catch "";
            rem = rows.left(rem, ttxt, tag_st, buf);

            rows.cut(
                rem,
                c.prompt,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "golden set browser filters benchmark cases by tag and emits edit requests" {
    var gsb: GoldenSetBrowser = .{
        .title = "Golden Benchmark Set",
        .cases = &.{
            .{ .id = "G-01", .tag = "safety", .prompt = "Raw oyster advisory for pregnant diner", .expected_tool = "check_allergen" },
            .{ .id = "G-02", .tag = "math", .prompt = "Scale 72% hydration dough to 18 loaves", .expected_tool = "scale_recipe" },
            .{ .id = "G-03", .tag = "safety", .prompt = "Sous-vide poultry minimum hold time at 60C", .expected_tool = "usda_hold_table" },
        },
    };
    try testing.expectEqual(@as(usize, 3), gsb.matchingCount());
    try testing.expect(gsb.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), gsb.selected);
    try testing.expect(gsb.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), gsb.takeEdit());
    try testing.expect(gsb.handleKey(.{ .code = .{ .char = 't' } }));
    try testing.expect(!gsb.show_tools);
    try testing.expect(gsb.handleMouse(.{ .col = 8, .row = 3, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 2), gsb.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    gsb.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, gsb, "");
    try expectRender(testing.allocator, 1, 1, GoldenSetBrowser{}, "N");
}

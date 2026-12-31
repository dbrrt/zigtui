//! `BlackboardView`: shared multi-agent key-value workspace highlighting the
//! most recent writer agent, revision counters, and freshly mutated keys.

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

pub const BlackboardEntry = struct {
    key: []const u8,
    value: []const u8,
    writer: []const u8,
    revision: u32 = 1,
    fresh: bool = false,
};

pub const BlackboardView = struct {
    title: []const u8 = "Agent Blackboard",
    entries: []const BlackboardEntry = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "Blackboard empty",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    fresh_accent_style: Style = Style.default.withFg(.yellow).withBold(),
    writer_info_style: Style = Style.default.withFg(.magenta),
    rev_warning_style: Style = Style.default.withFg(.cyan),
    key_success_style: Style = Style.default.withFg(.green).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn totalRevisions(self: BlackboardView) u64 {
        var sum: u64 = 0;
        for (self.entries) |e| sum += e.revision;
        return sum;
    }

    pub fn freshCount(self: BlackboardView) usize {
        var count: usize = 0;
        for (self.entries) |e| {
            if (e.fresh) count += 1;
        }
        return count;
    }

    pub fn handleKey(self: *BlackboardView, key: Key) bool {
        const n = self.entries.len;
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
        return false;
    }

    pub fn handleMouse(self: *BlackboardView, event: MouseEvent, area: Rect) bool {
        const n = self.entries.len;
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

    pub fn render(self: BlackboardView, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.entries.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const fresh_n = self.freshCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} keys rev:{d} *{d}",
                .{ n, self.totalRevisions(), fresh_n },
                if (fresh_n > 0) self.fresh_accent_style.over(self.style) else meta,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;
        const key_st = self.key_success_style.over(self.style);
        const wr_st = self.writer_info_style.over(self.style);
        const rev_st = self.rev_warning_style.over(self.style);
        const fr_st = self.fresh_accent_style.over(self.style);

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const e = self.entries[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 1) continue;

            _ = buf.setCell(body.x + 1, y, if (e.fresh) "*" else " ", if (e.fresh) fr_st else meta);
            if (body.width <= 3) continue;

            var rem: Rect = .init(body.x + 3, y, body.width - 3, 1);
            rem = rows.rightFmt(rem, 4, "r{d}", .{e.revision}, rev_st, buf);
            rem = rows.rightFmt(rem, 4, "@{s} ", .{e.writer}, wr_st, buf);

            var kbuf: [36]u8 = undefined;
            const ktxt = std.fmt.bufPrint(&kbuf, "{s}: ", .{e.key}) catch e.key;
            rem = rows.left(
                rem,
                ktxt,
                if (is_sel) self.selected_style.over(self.style) else key_st,
                buf,
            );

            rows.cut(
                rem,
                e.value,
                if (e.fresh) fr_st else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "blackboard view tracks writer revisions and fresh mutations" {
    var bb: BlackboardView = .{
        .title = "Service Blackboard",
        .entries = &.{
            .{ .key = "covers", .value = "42", .writer = "host", .revision = 3 },
            .{ .key = "allergen_alert", .value = "Table 6: shellfish", .writer = "intake", .revision = 2, .fresh = true },
            .{ .key = "wine_flight", .value = "Chablis / Barolo", .writer = "somm", .revision = 4, .fresh = true },
        },
    };
    try testing.expectEqual(@as(u64, 9), bb.totalRevisions());
    try testing.expectEqual(@as(usize, 2), bb.freshCount());
    try testing.expect(bb.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), bb.selected);
    try testing.expect(bb.handleMouse(.{ .col = 8, .row = 3, .button = .left, .action = .press }, .init(0, 0, 50, 5)));
    try testing.expectEqual(@as(usize, 2), bb.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 50, 5));
    defer buf.deinit();
    bb.render(.init(0, 0, 50, 5), &buf);
    try expectRender(testing.allocator, 0, 0, bb, "");
    try expectRender(testing.allocator, 1, 1, BlackboardView{}, "B");
}

//! `RerereList`: recorded conflict-resolution cache (`git rerere`) listing
//! fingerprint, matched path, recorded age, and apply/forget actions.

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

pub const RerereAction = enum {
    apply,
    forget,
};

pub const RerereCacheEntry = struct {
    id: []const u8,
    path: []const u8,
    age_days: u16 = 0,
    applied_count: u16 = 1,
};

pub const RerereRequest = struct {
    index: usize,
    action: RerereAction,
};

pub const RerereList = struct {
    title: []const u8 = "Rerere Cache",
    entries: []const RerereCacheEntry = &.{},
    selected: usize = 0,
    request: ?RerereRequest = null,
    show_age: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No recorded resolutions",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    id_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    hit_success_style: Style = Style.default.withFg(.green).withBold(),
    stale_warning_style: Style = Style.default.withFg(.yellow),
    path_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn takeRequest(self: *RerereList) ?RerereRequest {
        const r = self.request;
        self.request = null;
        return r;
    }

    pub fn handleKey(self: *RerereList, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('t', .{})) {
            self.show_age = !self.show_age;
            return true;
        }
        const n = self.entries.len;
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
        if (key.is(.enter) or key.matches('a', .{})) {
            self.request = .{ .index = cur, .action = .apply };
            return true;
        }
        if (key.matches('x', .{}) or key.matches('f', .{})) {
            self.request = .{ .index = cur, .action = .forget };
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *RerereList, event: MouseEvent, area: Rect) bool {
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
            const next = @min(top + (event.row - body.y), n - 1);
            if (next == cur) self.request = .{ .index = cur, .action = .apply };
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: RerereList, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.entries.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const id_st = self.id_accent_style.over(self.style);
        const hit_st = self.hit_success_style.over(self.style);
        const stl_st = self.stale_warning_style.over(self.style);
        const pth_st = self.path_info_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(hdr, 6, "{d} cached [a]pply [f]orget", .{n}, meta, buf);
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const en = self.entries[idx];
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
            if (self.show_age) {
                rem = rows.rightFmt(
                    rem,
                    4,
                    " {d}d",
                    .{en.age_days},
                    if (en.age_days >= 30) stl_st else meta,
                    buf,
                );
            }
            rem = rows.rightFmt(rem, 4, " {d}x", .{en.applied_count}, hit_st, buf);

            rem = rows.left(rem, en.id, id_st, buf);
            rem = rows.left(rem, " ", meta, buf);
            rows.cut(
                rem,
                en.path,
                if (is_sel) self.selected_style.over(self.style) else pth_st,
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "rerere list dispatches apply and forget cache actions" {
    var rl: RerereList = .{
        .entries = &.{
            .{ .id = "8c2f91a", .path = "src/hollandaise.zig", .age_days = 4, .applied_count = 3 },
            .{ .id = "19e0b4d", .path = "src/roux_table.zig", .age_days = 42, .applied_count = 1 },
        },
    };
    try testing.expect(rl.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), rl.selected);
    try testing.expect(rl.handleKey(.{ .code = .{ .char = 'f' } }));
    const req = rl.takeRequest().?;
    try testing.expectEqual(@as(usize, 1), req.index);
    try testing.expectEqual(RerereAction.forget, req.action);
    try testing.expect(rl.handleKey(.{ .code = .{ .char = 't' } }));
    try testing.expect(!rl.show_age);
    try testing.expect(rl.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), rl.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    rl.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, rl, "");
    try expectRender(testing.allocator, 1, 1, RerereList{}, "N");
}

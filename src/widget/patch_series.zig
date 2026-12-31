//! `PatchSeries`: numbered `format-patch` / mailing-list stack (`[PATCH 0/N]`
//! .. `N/N`) with cover-letter status, Acked-by count, and version tag.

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

pub const PatchMailState = enum {
    draft,
    sent,
    acked,
    needs_revision,
};

pub const PatchMailItem = struct {
    index: u16 = 0,
    subject: []const u8,
    state: PatchMailState = .draft,
    acks: u8 = 0,
    is_cover: bool = false,
};

pub const PatchSeries = struct {
    title: []const u8 = "Patch Series",
    version: u8 = 1,
    patches: []const PatchMailItem = &.{},
    selected: usize = 0,
    send_requested: ?usize = null,
    show_acks: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No patches in series",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    ack_success_style: Style = Style.default.withFg(.green).withBold(),
    sent_info_style: Style = Style.default.withFg(.cyan),
    rev_danger_style: Style = Style.default.withFg(.red).withBold(),
    draft_warning_style: Style = Style.default.withFg(.yellow),
    tag_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn ackedCount(self: PatchSeries) usize {
        var count: usize = 0;
        for (self.patches) |p| {
            if (p.state == .acked) count += 1;
        }
        return count;
    }

    pub fn totalCodePatches(self: PatchSeries) usize {
        var count: usize = 0;
        for (self.patches) |p| {
            if (!p.is_cover) count += 1;
        }
        return count;
    }

    pub fn takeSend(self: *PatchSeries) ?usize {
        const s = self.send_requested;
        self.send_requested = null;
        return s;
    }

    pub fn stateTag(st: PatchMailState) []const u8 {
        return switch (st) {
            .draft => "DRAFT",
            .sent => "SENT ",
            .acked => "ACKED",
            .needs_revision => "NACK ",
        };
    }

    pub fn handleKey(self: *PatchSeries, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('a', .{})) {
            self.show_acks = !self.show_acks;
            return true;
        }
        const n = self.patches.len;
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
        if (key.is(.enter) or key.matches('s', .{})) {
            self.send_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *PatchSeries, event: MouseEvent, area: Rect) bool {
        const n = self.patches.len;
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
            if (next == cur) self.send_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: PatchSeries, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.patches.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const ack_st = self.ack_success_style.over(self.style);
        const snt_st = self.sent_info_style.over(self.style);
        const rev_st = self.rev_danger_style.over(self.style);
        const drf_st = self.draft_warning_style.over(self.style);
        const tag_st = self.tag_accent_style.over(self.style);

        const tot_code = @max(self.totalCodePatches(), 1);
        const ver: u8 = @max(self.version, 1);
        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "v{d} ({d}/{d} acked)",
                .{ ver, self.ackedCount(), n },
                ack_st,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const p = self.patches[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const s_st = switch (p.state) {
                .acked => ack_st,
                .sent => snt_st,
                .needs_revision => rev_st,
                .draft => drf_st,
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (self.show_acks) {
                rem = rows.rightFmt(rem, 4, " {s} ({d}a)", .{ stateTag(p.state), p.acks }, s_st, buf);
            }

            var pbuf: [24]u8 = undefined;
            const ptxt = if (ver > 1)
                std.fmt.bufPrint(&pbuf, "[PATCH v{d} {d}/{d}] ", .{ ver, p.index, tot_code }) catch ""
            else
                std.fmt.bufPrint(&pbuf, "[PATCH {d}/{d}] ", .{ p.index, tot_code }) catch "";
            rem = rows.left(rem, ptxt, tag_st, buf);

            rows.cut(
                rem,
                p.subject,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "patch series formats mailing list prefixes and tracks Acked-by counts" {
    var ps: PatchSeries = .{
        .version = 2,
        .patches = &.{
            .{ .index = 0, .subject = "cover: Sauce reduction pipeline", .state = .sent, .is_cover = true },
            .{ .index = 1, .subject = "sauce: add brix refractometer", .state = .acked, .acks = 2 },
            .{ .index = 2, .subject = "sauce: clamp hollandaise heat", .state = .needs_revision, .acks = 0 },
        },
    };
    try testing.expectEqual(@as(usize, 1), ps.ackedCount());
    try testing.expectEqual(@as(usize, 2), ps.totalCodePatches());
    try testing.expect(ps.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), ps.selected);
    try testing.expect(ps.handleKey(.{ .code = .{ .char = 's' } }));
    try testing.expectEqual(@as(?usize, 1), ps.takeSend());
    try testing.expect(ps.handleKey(.{ .code = .{ .char = 'a' } }));
    try testing.expect(!ps.show_acks);
    try testing.expect(ps.handleMouse(.{ .col = 6, .row = 3, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 2), ps.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    ps.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, ps, "");
    try expectRender(testing.allocator, 1, 1, PatchSeries{}, "N");
}

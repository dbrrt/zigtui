//! `RangeDiffView`: rebased series comparison (`git range-diff`) matching old
//! and new commits and highlighting meta-diffs inside modified patches.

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

pub const RangeMatchKind = enum {
    unchanged,
    modified,
    added,
    dropped,
};

pub const RangeCommitPair = struct {
    old_idx: u16 = 0,
    old_sha: []const u8 = "-------",
    new_idx: u16 = 0,
    new_sha: []const u8 = "-------",
    subject: []const u8,
    match_kind: RangeMatchKind = .unchanged,
    patch_delta: []const u8 = "",
};

pub const RangeDiffView = struct {
    title: []const u8 = "Range Diff",
    range_spec: []const u8 = "v1...v2",
    pairs: []const RangeCommitPair = &.{},
    selected: usize = 0,
    inspect_requested: ?usize = null,
    show_patch_delta: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No range diff pairs",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    eq_muted_style: Style = Style.default.withDim(),
    mod_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    add_success_style: Style = Style.default.withFg(.green).withBold(),
    drop_danger_style: Style = Style.default.withFg(.red).withBold(),
    sha_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn changedCount(self: RangeDiffView) usize {
        var count: usize = 0;
        for (self.pairs) |pr| {
            if (pr.match_kind != .unchanged) count += 1;
        }
        return count;
    }

    pub fn takeInspect(self: *RangeDiffView) ?usize {
        const i = self.inspect_requested;
        self.inspect_requested = null;
        return i;
    }

    pub fn matchSym(k: RangeMatchKind) []const u8 {
        return switch (k) {
            .unchanged => "=",
            .modified => "!",
            .added => ">",
            .dropped => "<",
        };
    }

    pub fn handleKey(self: *RangeDiffView, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('d', .{})) {
            self.show_patch_delta = !self.show_patch_delta;
            return true;
        }
        const n = self.pairs.len;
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
        if (key.is(.enter) or key.matches('i', .{})) {
            self.inspect_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *RangeDiffView, event: MouseEvent, area: Rect) bool {
        const n = self.pairs.len;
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
            if (next == cur) self.inspect_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: RangeDiffView, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.pairs.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const eq_st = self.eq_muted_style.over(self.style);
        const mod_st = self.mod_warning_style.over(self.style);
        const add_st = self.add_success_style.over(self.style);
        const drp_st = self.drop_danger_style.over(self.style);
        const sha_st = self.sha_info_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{s} ({d} changed)",
                .{ self.range_spec, self.changedCount() },
                mod_st,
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
            const pr = self.pairs[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const k_st = switch (pr.match_kind) {
                .unchanged => eq_st,
                .modified => mod_st,
                .added => add_st,
                .dropped => drp_st,
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (self.show_patch_delta and pr.patch_delta.len > 0) {
                rem = rows.rightFmt(rem, 4, " [{s}]", .{pr.patch_delta}, k_st, buf);
            }

            var obuf: [20]u8 = undefined;
            const otxt = if (pr.old_idx > 0)
                std.fmt.bufPrint(&obuf, "{d}:{s} ", .{ pr.old_idx, pr.old_sha }) catch ""
            else
                std.fmt.bufPrint(&obuf, "-:{s} ", .{pr.old_sha}) catch "";
            rem = rows.left(rem, otxt, sha_st, buf);

            rem = rows.left(rem, matchSym(pr.match_kind), k_st, buf);
            rem = rows.left(rem, " ", meta, buf);

            var nbuf: [20]u8 = undefined;
            const ntxt = if (pr.new_idx > 0)
                std.fmt.bufPrint(&nbuf, "{d}:{s} ", .{ pr.new_idx, pr.new_sha }) catch ""
            else
                std.fmt.bufPrint(&nbuf, "-:{s} ", .{pr.new_sha}) catch "";
            rem = rows.left(rem, ntxt, sha_st, buf);

            rows.cut(
                rem,
                pr.subject,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "range diff view pairs rebased commits and counts modified patches" {
    var rd: RangeDiffView = .{
        .pairs = &.{
            .{ .old_idx = 1, .old_sha = "a12b34c", .new_idx = 1, .new_sha = "f89e01d", .subject = "Prep mirepoix", .match_kind = .unchanged },
            .{ .old_idx = 2, .old_sha = "b45c67d", .new_idx = 2, .new_sha = "c90a12e", .subject = "Deglaze pan", .match_kind = .modified, .patch_delta = "+4/-2" },
            .{ .new_idx = 3, .new_sha = "d11b22f", .subject = "Mount butter", .match_kind = .added, .patch_delta = "new" },
        },
    };
    try testing.expectEqual(@as(usize, 2), rd.changedCount());
    try testing.expect(rd.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), rd.selected);
    try testing.expect(rd.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), rd.takeInspect());
    try testing.expect(rd.handleKey(.{ .code = .{ .char = 'd' } }));
    try testing.expect(!rd.show_patch_delta);
    try testing.expect(rd.handleMouse(.{ .col = 6, .row = 3, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 2), rd.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    rd.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, rd, "");
    try expectRender(testing.allocator, 1, 1, RangeDiffView{}, "N");
}

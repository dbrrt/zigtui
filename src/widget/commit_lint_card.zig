//! `CommitLintCard`: conventional-commit validator checking subject length,
//! type/scope enum, breaking `!`, and required trailers.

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

pub const CommitLintStatus = enum {
    pass,
    warn,
    fail,
};

pub const CommitLintCheck = struct {
    rule: []const u8,
    status: CommitLintStatus = .pass,
    message: []const u8 = "",
};

pub const CommitLintCard = struct {
    subject: []const u8 = "feat: commit",
    checks: []const CommitLintCheck = &.{},
    selected: usize = 0,
    reword_requested: bool = false,
    show_messages: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No commit lint rules",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    pass_success_style: Style = Style.default.withFg(.green).withBold(),
    warn_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    fail_danger_style: Style = Style.default.withFg(.red).withBold(),
    subj_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn failCount(self: CommitLintCard) usize {
        var count: usize = 0;
        for (self.checks) |ck| {
            if (ck.status == .fail) count += 1;
        }
        return count;
    }

    pub fn isValid(self: CommitLintCard) bool {
        return self.failCount() == 0;
    }

    pub fn takeReword(self: *CommitLintCard) bool {
        const r = self.reword_requested;
        self.reword_requested = false;
        return r;
    }

    pub fn handleKey(self: *CommitLintCard, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('m', .{})) {
            self.show_messages = !self.show_messages;
            return true;
        }
        if (key.is(.enter) or key.matches('r', .{})) {
            self.reword_requested = true;
            return true;
        }
        const n = self.checks.len;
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

    pub fn handleMouse(self: *CommitLintCard, event: MouseEvent, area: Rect) bool {
        const n = self.checks.len;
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
            if (next == cur) self.reword_requested = true;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: CommitLintCard, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.checks.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const ok_st = self.pass_success_style.over(self.style);
        const wrn_st = self.warn_warning_style.over(self.style);
        const fl_st = self.fail_danger_style.over(self.style);
        const sbj_st = self.subj_info_style.over(self.style);

        const fails = self.failCount();
        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{s} ({d}c)",
                .{ if (fails == 0) "VALID" else "FAIL", self.subject.len },
                if (fails == 0) ok_st else fl_st,
                buf,
            );
            rows.cut(hdr, self.subject, sbj_st, buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const ck = self.checks[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const badge = switch (ck.status) {
                .pass => "[✓] ",
                .warn => "[!] ",
                .fail => "[✕] ",
            };
            const s_st = switch (ck.status) {
                .pass => ok_st,
                .warn => wrn_st,
                .fail => fl_st,
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            rem = rows.left(rem, badge, s_st, buf);

            var rbuf: [24]u8 = undefined;
            const rtxt = std.fmt.bufPrint(&rbuf, "{s:<16} ", .{ck.rule}) catch ck.rule;
            rem = rows.left(
                rem,
                rtxt,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );

            if (self.show_messages and ck.message.len > 0) {
                rows.cut(rem, ck.message, meta, buf);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "commit lint card validates conventional commit rules and triggers reword" {
    var cl: CommitLintCard = .{
        .subject = "feat(sauce)!: clamp hollandaise temperature",
        .checks = &.{
            .{ .rule = "type-enum", .status = .pass, .message = "feat allowed" },
            .{ .rule = "header-max-len", .status = .pass, .message = "43 <= 72" },
            .{ .rule = "breaking-footer", .status = .fail, .message = "missing BREAKING CHANGE:" },
        },
    };
    try testing.expect(!cl.isValid());
    try testing.expectEqual(@as(usize, 1), cl.failCount());
    try testing.expect(cl.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), cl.selected);
    try testing.expect(cl.handleKey(.{ .code = .{ .char = 'r' } }));
    try testing.expect(cl.takeReword());
    try testing.expect(cl.handleKey(.{ .code = .{ .char = 'm' } }));
    try testing.expect(!cl.show_messages);
    try testing.expect(cl.handleMouse(.{ .col = 6, .row = 3, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 2), cl.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    cl.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, cl, "");
    try expectRender(testing.allocator, 1, 1, CommitLintCard{}, "N");
}

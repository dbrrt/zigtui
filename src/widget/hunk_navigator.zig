//! `HunkNavigator`: focused hunk-by-hunk patch stepper with context radius
//! adjustment, stage/discard/split keys, and progress pill.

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

pub const HunkDecision = enum {
    stage,
    discard,
    split,
};

pub const HunkLineKind = enum {
    context,
    added,
    removed,
};

pub const HunkDiffLine = struct {
    kind: HunkLineKind = .context,
    text: []const u8,
};

pub const HunkActionRequest = struct {
    hunk_index: usize,
    decision: HunkDecision,
};

pub const HunkNavigator = struct {
    file_path: []const u8 = "patch.diff",
    hunk_index: usize = 0,
    total_hunks: usize = 1,
    header_range: []const u8 = "@@ -1,4 +1,5 @@",
    context_lines: u8 = 3,
    lines: []const HunkDiffLine = &.{},
    selected_line: usize = 0,
    action_requested: ?HunkActionRequest = null,
    show_controls: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No diff hunk selected",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    add_success_style: Style = Style.default.withFg(.green).withBold(),
    rem_danger_style: Style = Style.default.withFg(.red).withBold(),
    range_info_style: Style = Style.default.withFg(.cyan),
    pill_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn takeAction(self: *HunkNavigator) ?HunkActionRequest {
        const a = self.action_requested;
        self.action_requested = null;
        return a;
    }

    pub fn handleKey(self: *HunkNavigator, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('c', .{})) {
            self.show_controls = !self.show_controls;
            return true;
        }
        if (key.matches('+', .{}) or key.matches('=', .{})) {
            self.context_lines = @min(self.context_lines +| 1, 15);
            return true;
        }
        if (key.matches('-', .{})) {
            self.context_lines = self.context_lines -| 1;
            return true;
        }
        const tot: usize = @max(self.total_hunks, 1);
        const cur_h: usize = @min(self.hunk_index, tot - 1);
        if (key.matches('[', .{}) or key.matches('p', .{})) {
            self.hunk_index = cur_h -| 1;
            return true;
        }
        if (key.matches(']', .{}) or key.matches('n', .{})) {
            self.hunk_index = @min(cur_h + 1, tot - 1);
            return true;
        }
        if (key.matches('s', .{}) or key.is(.enter)) {
            self.action_requested = .{ .hunk_index = cur_h, .decision = .stage };
            return true;
        }
        if (key.matches('d', .{})) {
            self.action_requested = .{ .hunk_index = cur_h, .decision = .discard };
            return true;
        }
        if (key.matches('x', .{})) {
            self.action_requested = .{ .hunk_index = cur_h, .decision = .split };
            return true;
        }
        const n = self.lines.len;
        if (n == 0) return false;
        const cur_l: usize = @min(self.selected_line, n - 1);
        if (key.is(.up) or key.matches('k', .{})) {
            self.selected_line = cur_l -| 1;
            return true;
        }
        if (key.is(.down) or key.matches('j', .{})) {
            self.selected_line = @min(cur_l + 1, n - 1);
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *HunkNavigator, event: MouseEvent, area: Rect) bool {
        const n = self.lines.len;
        if (n == 0 or area.isEmpty() or !area.contains(event.position())) return false;
        const cur_l: usize = @min(self.selected_line, n - 1);
        if (event.action == .scroll_up) {
            self.selected_line = cur_l -| 1;
            return true;
        }
        if (event.action == .scroll_down) {
            self.selected_line = @min(cur_l + 1, n - 1);
            return true;
        }
        if (event.isLeft(.press)) {
            const has_hdr = self.show_header and area.height > 1;
            const body = rows.below(area, @intFromBool(has_hdr));
            if (body.isEmpty() or !body.contains(event.position())) return false;
            const vis: usize = body.height;
            const top: usize = if (cur_l >= vis) cur_l - vis + 1 else 0;
            const next = @min(top + (event.row - body.y), n - 1);
            if (next == cur_l) {
                const tot: usize = @max(self.total_hunks, 1);
                self.action_requested = .{ .hunk_index = @min(self.hunk_index, tot - 1), .decision = .stage };
            }
            self.selected_line = next;
            return true;
        }
        return false;
    }

    pub fn render(self: HunkNavigator, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.lines.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel_l: usize = @min(self.selected_line, n - 1);
        const tot: usize = @max(self.total_hunks, 1);
        const cur_h: usize = @min(self.hunk_index, tot - 1);
        const add_st = self.add_success_style.over(self.style);
        const rem_st = self.rem_danger_style.over(self.style);
        const rng_st = self.range_info_style.over(self.style);
        const pil_st = self.pill_accent_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            if (self.show_controls) {
                hdr = rows.right(hdr, " [s]tage [d]isc [x]split", 6, meta, buf);
            }
            hdr = rows.rightFmt(hdr, 6, " [{d}/{d} U{d}]", .{ cur_h +| 1, tot, self.context_lines }, pil_st, buf);
            hdr = rows.left(hdr, self.file_path, self.header_style.over(self.style), buf);
            hdr = rows.left(hdr, " ", meta, buf);
            rows.cut(hdr, self.header_range, rng_st, buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel_l >= vis) sel_l - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const ln = self.lines[idx];
            const is_sel = (idx == sel_l) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const pfx = switch (ln.kind) {
                .context => "  ",
                .added => "+ ",
                .removed => "- ",
            };
            const l_st = switch (ln.kind) {
                .context => self.label_style.over(self.style),
                .added => add_st,
                .removed => rem_st,
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            rem = rows.left(rem, pfx, l_st, buf);
            rows.cut(
                rem,
                ln.text,
                if (is_sel) self.selected_style.over(self.style) else l_st,
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "hunk navigator steps hunks adjusts context radius and dispatches hunk actions" {
    var hn: HunkNavigator = .{
        .file_path = "src/emulsion.zig",
        .hunk_index = 0,
        .total_hunks = 3,
        .lines = &.{
            .{ .kind = .context, .text = "const target_temp = 64.0;" },
            .{ .kind = .removed, .text = "const max_temp = 72.0;" },
            .{ .kind = .added, .text = "const max_temp = 68.5;" },
        },
    };
    try testing.expect(hn.handleKey(.{ .code = .{ .char = ']' } }));
    try testing.expectEqual(@as(usize, 1), hn.hunk_index);
    try testing.expect(hn.handleKey(.{ .code = .{ .char = '+' } }));
    try testing.expectEqual(@as(u8, 4), hn.context_lines);
    try testing.expect(hn.handleKey(.{ .code = .{ .char = 'x' } }));
    const act = hn.takeAction().?;
    try testing.expectEqual(@as(usize, 1), act.hunk_index);
    try testing.expectEqual(HunkDecision.split, act.decision);
    try testing.expect(hn.handleKey(.{ .code = .{ .char = 'c' } }));
    try testing.expect(!hn.show_controls);
    try testing.expect(hn.handleMouse(.{ .col = 6, .row = 2, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 1), hn.selected_line);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    hn.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, hn, "");
    try expectRender(testing.allocator, 1, 1, HunkNavigator{}, "N");
}

//! `MergeQueueView`: speculative CI merge train displaying queued PR batches,
//! predicted wait time, and bisect-on-failure slot.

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

pub const MergeTrainState = enum {
    ready_to_land,
    testing,
    queued,
    bisecting,
};

pub const MergeTrainSlot = struct {
    pr_number: u32,
    title: []const u8,
    author: []const u8 = "",
    state: MergeTrainState = .queued,
    eta_mins: u16 = 0,
    batch_id: u8 = 1,
};

pub const MergeQueueView = struct {
    title: []const u8 = "Merge Queue",
    target_branch: []const u8 = "main",
    slots: []const MergeTrainSlot = &.{},
    selected: usize = 0,
    dequeue_requested: ?usize = null,
    show_eta: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "Merge train idle",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    ready_success_style: Style = Style.default.withFg(.green).withBold(),
    test_info_style: Style = Style.default.withFg(.cyan).withBold(),
    bisect_danger_style: Style = Style.default.withFg(.red).withBold(),
    queue_warning_style: Style = Style.default.withFg(.yellow),
    pr_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn bisectingCount(self: MergeQueueView) usize {
        var count: usize = 0;
        for (self.slots) |sl| {
            if (sl.state == .bisecting) count += 1;
        }
        return count;
    }

    pub fn takeDequeue(self: *MergeQueueView) ?usize {
        const d = self.dequeue_requested;
        self.dequeue_requested = null;
        return d;
    }

    pub fn stateBadge(st: MergeTrainState) []const u8 {
        return switch (st) {
            .ready_to_land => "✓ LAND ",
            .testing => "~ CI   ",
            .queued => "• WAIT ",
            .bisecting => "! BISEC",
        };
    }

    pub fn handleKey(self: *MergeQueueView, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('e', .{})) {
            self.show_eta = !self.show_eta;
            return true;
        }
        const n = self.slots.len;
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
        if (key.is(.enter) or key.matches('x', .{})) {
            self.dequeue_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *MergeQueueView, event: MouseEvent, area: Rect) bool {
        const n = self.slots.len;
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
            if (next == cur) self.dequeue_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: MergeQueueView, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.slots.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const rdy_st = self.ready_success_style.over(self.style);
        const tst_st = self.test_info_style.over(self.style);
        const bis_st = self.bisect_danger_style.over(self.style);
        const que_st = self.queue_warning_style.over(self.style);
        const pr_st = self.pr_accent_style.over(self.style);

        const bis = self.bisectingCount();
        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "->{s} ({d} queued, {d} bisect)",
                .{ self.target_branch, n, bis },
                if (bis > 0) bis_st else tst_st,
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
            const sl = self.slots[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const s_st = switch (sl.state) {
                .ready_to_land => rdy_st,
                .testing => tst_st,
                .bisecting => bis_st,
                .queued => que_st,
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (self.show_eta) {
                rem = rows.rightFmt(rem, 4, " ~{d}m", .{sl.eta_mins}, meta, buf);
            }
            rem = rows.rightFmt(rem, 4, " B{d}", .{sl.batch_id}, meta, buf);

            var sbuf: [16]u8 = undefined;
            const stxt = std.fmt.bufPrint(&sbuf, "[{s}] ", .{stateBadge(sl.state)}) catch "";
            rem = rows.left(rem, stxt, s_st, buf);

            var pbuf: [16]u8 = undefined;
            const ptxt = std.fmt.bufPrint(&pbuf, "#{d} ", .{sl.pr_number}) catch "";
            rem = rows.left(rem, ptxt, pr_st, buf);

            rows.cut(
                rem,
                sl.title,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "merge queue view tracks speculative CI batches and bisecting slots" {
    var mq: MergeQueueView = .{
        .slots = &.{
            .{ .pr_number = 501, .title = "sauce: calibrate brix table", .state = .testing, .eta_mins = 4, .batch_id = 1 },
            .{ .pr_number = 504, .title = "pastry: laminate 27 layers", .state = .bisecting, .eta_mins = 11, .batch_id = 2 },
            .{ .pr_number = 507, .title = "menu: add autumn tasting", .state = .queued, .eta_mins = 18, .batch_id = 3 },
        },
    };
    try testing.expectEqual(@as(usize, 1), mq.bisectingCount());
    try testing.expect(mq.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), mq.selected);
    try testing.expect(mq.handleKey(.{ .code = .{ .char = 'x' } }));
    try testing.expectEqual(@as(?usize, 1), mq.takeDequeue());
    try testing.expect(mq.handleKey(.{ .code = .{ .char = 'e' } }));
    try testing.expect(!mq.show_eta);
    try testing.expect(mq.handleMouse(.{ .col = 6, .row = 3, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 2), mq.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    mq.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, mq, "");
    try expectRender(testing.allocator, 1, 1, MergeQueueView{}, "M");
}

//! `AsyncTaskTree`: cooperative async tasks and futures tree showing poll
//! count, awaited resource, wake source, and task age.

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

pub const AsyncTaskRow = struct {
    task_id: u32,
    future_name: []const u8,
    depth: u8 = 0,
    polls: u32 = 0,
    awaited_on: []const u8 = "",
    wake_source: []const u8 = "",
    age_ms: u32 = 0,
};

pub const AsyncTaskTree = struct {
    title: []const u8 = "Async Tasks",
    tasks: []const AsyncTaskRow = &.{},
    selected: usize = 0,
    inspect_requested: ?usize = null,
    show_wakers: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No active async tasks",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    active_success_style: Style = Style.default.withFg(.green).withBold(),
    await_warning_style: Style = Style.default.withFg(.yellow),
    waker_info_style: Style = Style.default.withFg(.cyan),
    tree_accent_style: Style = Style.default.withFg(.magenta),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn totalPolls(self: AsyncTaskTree) u64 {
        var sum: u64 = 0;
        for (self.tasks) |t| {
            sum +|= t.polls;
        }
        return sum;
    }

    pub fn takeInspect(self: *AsyncTaskTree) ?usize {
        const i = self.inspect_requested;
        self.inspect_requested = null;
        return i;
    }

    pub fn handleKey(self: *AsyncTaskTree, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('w', .{})) {
            self.show_wakers = !self.show_wakers;
            return true;
        }
        const n = self.tasks.len;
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

    pub fn handleMouse(self: *AsyncTaskTree, event: MouseEvent, area: Rect) bool {
        const n = self.tasks.len;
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

    pub fn render(self: AsyncTaskTree, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.tasks.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const act_st = self.active_success_style.over(self.style);
        const awt_st = self.await_warning_style.over(self.style);
        const wak_st = self.waker_info_style.over(self.style);
        const tre_st = self.tree_accent_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(hdr, 6, "{d} tasks · {d} polls", .{ n, self.totalPolls() }, act_st, buf);
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const tk = self.tasks[idx];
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
            rem = rows.rightFmt(rem, 4, " {d}ms", .{tk.age_ms}, meta, buf);
            rem = rows.rightFmt(rem, 4, " {d}p", .{tk.polls}, meta, buf);
            if (self.show_wakers and tk.wake_source.len > 0) {
                rem = rows.rightFmt(rem, 4, " [{s}]", .{tk.wake_source}, wak_st, buf);
            }

            const indent: u16 = @min(@as(u16, @min(tk.depth, 3)) * 2, rem.width);
            if (indent > 0) {
                rem = .init(rem.x + indent, y, rem.width - indent, 1);
            }
            rem = rows.left(rem, if (tk.depth == 0) "▸ " else "└ ", tre_st, buf);
            rem = rows.left(
                rem,
                tk.future_name,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
            if (tk.awaited_on.len > 0) {
                var abuf: [32]u8 = undefined;
                const atxt = std.fmt.bufPrint(&abuf, " ~{s}", .{tk.awaited_on}) catch "";
                rows.cut(rem, atxt, awt_st, buf);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "async task tree sums poll counts and toggles waker badges" {
    var at: AsyncTaskTree = .{
        .tasks = &.{
            .{ .task_id = 1, .future_name = "serveOrder", .depth = 0, .polls = 18, .awaited_on = "oven", .wake_source = "kqueue", .age_ms = 42 },
            .{ .task_id = 2, .future_name = "bakeTart", .depth = 1, .polls = 7, .awaited_on = "timer", .wake_source = "timerfd", .age_ms = 39 },
        },
    };
    try testing.expectEqual(@as(u64, 25), at.totalPolls());
    try testing.expect(at.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), at.selected);
    try testing.expect(at.handleKey(.{ .code = .{ .char = 'i' } }));
    try testing.expectEqual(@as(?usize, 1), at.takeInspect());
    try testing.expect(at.handleKey(.{ .code = .{ .char = 'w' } }));
    try testing.expect(!at.show_wakers);
    try testing.expect(at.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), at.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    at.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, at, "");
    try expectRender(testing.allocator, 1, 1, AsyncTaskTree{}, "N");
}

//! `RtosTasks`: real-time OS task table (`FreeRTOS`/`Zephyr`) displaying task
//! priority, scheduler state, stack high-water mark gauge, and CPU load `%`.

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

pub const RtosTaskState = enum {
    running,
    ready,
    blocked,
    suspended,
};

pub const RtosTaskRow = struct {
    task_name: []const u8,
    priority: u8 = 1,
    state: RtosTaskState = .ready,
    stack_used_b: u32 = 512,
    stack_total_b: u32 = 2048,
    cpu_pct: u8 = 0,
};

pub const RtosTasks = struct {
    kernel_title: []const u8 = "RTOS Tasks (Zephyr 3.7)",
    tasks: []const RtosTaskRow = &.{},
    selected: usize = 0,
    suspend_resume_requested: ?usize = null,
    show_stack_hwm: bool = true,
    show_cpu_pct: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No RTOS kernel tasks scheduled",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    running_success_style: Style = Style.default.withFg(.green).withBold(),
    tight_stack_danger_style: Style = Style.default.withFg(.red).withBold(),
    blocked_info_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn stateTag(st: RtosTaskState) []const u8 {
        return switch (st) {
            .running => "RUN",
            .ready => "RDY",
            .blocked => "BLK",
            .suspended => "SUS",
        };
    }

    pub fn tightStackCount(self: RtosTasks) usize {
        var count: usize = 0;
        for (self.tasks) |t| {
            const tot: u32 = @max(t.stack_total_b, 1);
            const pct: usize = (@as(usize, @min(t.stack_used_b, tot)) * 100) / @as(usize, tot);
            if (pct >= 85) count += 1;
        }
        return count;
    }

    pub fn takeTaskToggle(self: *RtosTasks) ?usize {
        const req = self.suspend_resume_requested;
        self.suspend_resume_requested = null;
        return req;
    }

    pub fn handleKey(self: *RtosTasks, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('s', .{})) {
            self.show_stack_hwm = !self.show_stack_hwm;
            return true;
        }
        if (key.matches('c', .{})) {
            self.show_cpu_pct = !self.show_cpu_pct;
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
        if (key.is(.enter) or key.matches('p', .{})) {
            self.suspend_resume_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *RtosTasks, event: MouseEvent, area: Rect) bool {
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
            if (next == cur) self.suspend_resume_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: RtosTasks, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.tasks.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const run_st = self.running_success_style.over(self.style);
        const ovf_st = self.tight_stack_danger_style.over(self.style);
        const blk_st = self.blocked_info_style.over(self.style);
        const trk_st = self.track_style.over(self.style);
        const tight = self.tightStackCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} tasks ({d} HWM!)",
                .{ n, tight },
                if (tight > 0) ovf_st else run_st,
                buf,
            );
            rows.cut(hdr, self.kernel_title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;
        const bar_w: usize = 6;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const t = self.tasks[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const tot: u32 = @max(t.stack_total_b, 1);
            const hwm_pct: usize = (@as(usize, @min(t.stack_used_b, tot)) * 100) / @as(usize, tot);
            const st_st = switch (t.state) {
                .running => run_st,
                .ready, .blocked => blk_st,
                .suspended => meta,
            };
            const hwm_st = if (hwm_pct >= 85) ovf_st else st_st;

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);

            if (self.show_stack_hwm and rem.width > bar_w + 12) {
                const filled: usize = (hwm_pct * bar_w) / 100;
                const bx: u16 = rem.x + rem.width - @as(u16, @intCast(bar_w));
                var bi: usize = 0;
                while (bi < bar_w) : (bi += 1) {
                    _ = buf.setCell(
                        bx + @as(u16, @intCast(bi)),
                        y,
                        if (bi < filled) "█" else "░",
                        if (bi < filled) hwm_st else trk_st,
                    );
                }
                rem.width -= @as(u16, @intCast(bar_w));
                rem = rows.rightFmt(rem, 6, " {d}/{d}B ", .{ t.stack_used_b, tot }, hwm_st, buf);
            }

            if (self.show_cpu_pct) {
                const cp: u8 = @min(t.cpu_pct, 100);
                rem = rows.rightFmt(rem, 4, " {d}%", .{cp}, st_st, buf);
            }

            var pbuf: [10]u8 = undefined;
            const pstr = std.fmt.bufPrint(&pbuf, "P{d:0>2} ", .{t.priority}) catch "";
            rem = rows.left(rem, pstr, meta, buf);
            rem = rows.left(rem, stateTag(t.state), st_st, buf);
            rem = rows.left(rem, " ", meta, buf);

            rows.cut(
                rem,
                t.task_name,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "rtos tasks flags high-water mark stacks and toggles stack and cpu" {
    var rt: RtosTasks = .{
        .tasks = &.{
            .{ .task_name = "pid_ctrl", .priority = 2, .state = .running, .stack_used_b = 1920, .stack_total_b = 2048, .cpu_pct = 34 },
            .{ .task_name = "can_rx", .priority = 5, .state = .blocked, .stack_used_b = 640, .stack_total_b = 2048, .cpu_pct = 8 },
        },
    };
    try testing.expectEqual(@as(usize, 1), rt.tightStackCount());
    try testing.expect(rt.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), rt.selected);
    try testing.expect(rt.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), rt.takeTaskToggle());
    try testing.expect(rt.handleKey(.{ .code = .{ .char = 's' } }));
    try testing.expect(!rt.show_stack_hwm);
    try testing.expect(rt.handleKey(.{ .code = .{ .char = 'c' } }));
    try testing.expect(!rt.show_cpu_pct);
    try testing.expect(rt.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), rt.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    rt.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, rt, "");
    try expectRender(testing.allocator, 1, 1, RtosTasks{}, "N");
}

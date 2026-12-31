//! `CoreThreadMatrix`: CPU-core by OS-thread grid coloring running, runnable,
//! mutex-blocked, and I/O-waiting scheduler states.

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

pub const CoreSchedState = enum {
    idle,
    running,
    runnable,
    mutex_blocked,
    io_wait,
};

pub const CoreCellTarget = struct {
    row: usize,
    core: usize,
};

pub const ThreadCoreRow = struct {
    tid: u32,
    name: []const u8,
    cores: [6]CoreSchedState = .{ .idle, .idle, .idle, .idle, .idle, .idle },
};

pub const CoreThreadMatrix = struct {
    title: []const u8 = "Core / Thread Matrix",
    core_count: u8 = 6,
    threads: []const ThreadCoreRow = &.{},
    selected_row: usize = 0,
    selected_col: usize = 0,
    pin_requested: ?CoreCellTarget = null,
    show_tids: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No OS threads sampled",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    run_success_style: Style = Style.default.withFg(.green).withBold(),
    ready_info_style: Style = Style.default.withFg(.cyan),
    mutex_danger_style: Style = Style.default.withFg(.red).withBold(),
    io_warning_style: Style = Style.default.withFg(.yellow),
    idle_muted_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn stateCell(st: CoreSchedState, active: bool) []const u8 {
        return if (active) switch (st) {
            .running => " [█]",
            .runnable => " [▒]",
            .mutex_blocked => " [✕]",
            .io_wait => " [~]",
            .idle => " [·]",
        } else switch (st) {
            .running => "  █ ",
            .runnable => "  ▒ ",
            .mutex_blocked => "  ✕ ",
            .io_wait => "  ~ ",
            .idle => "  · ",
        };
    }

    pub fn takePin(self: *CoreThreadMatrix) ?CoreCellTarget {
        const p = self.pin_requested;
        self.pin_requested = null;
        return p;
    }

    pub fn handleKey(self: *CoreThreadMatrix, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('t', .{})) {
            self.show_tids = !self.show_tids;
            return true;
        }
        const n = self.threads.len;
        const cols: usize = @min(@max(self.core_count, 1), 6);
        if (n == 0) return false;
        const cur_r: usize = @min(self.selected_row, n - 1);
        const cur_c: usize = @min(self.selected_col, cols - 1);
        if (key.is(.up) or key.matches('k', .{})) {
            self.selected_row = cur_r -| 1;
            return true;
        }
        if (key.is(.down) or key.matches('j', .{})) {
            self.selected_row = @min(cur_r + 1, n - 1);
            return true;
        }
        if (key.is(.left) or key.matches('h', .{})) {
            self.selected_col = cur_c -| 1;
            return true;
        }
        if (key.is(.right) or key.matches('l', .{})) {
            self.selected_col = @min(cur_c + 1, cols - 1);
            return true;
        }
        if (key.is(.enter) or key.matches('p', .{})) {
            self.pin_requested = .{ .row = cur_r, .core = cur_c };
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *CoreThreadMatrix, event: MouseEvent, area: Rect) bool {
        const n = self.threads.len;
        const cols: usize = @min(@max(self.core_count, 1), 6);
        if (n == 0 or area.isEmpty() or !area.contains(event.position())) return false;
        const cur_r: usize = @min(self.selected_row, n - 1);
        if (event.action == .scroll_up) {
            self.selected_row = cur_r -| 1;
            return true;
        }
        if (event.action == .scroll_down) {
            self.selected_row = @min(cur_r + 1, n - 1);
            return true;
        }
        if (event.isLeft(.press)) {
            const has_hdr = self.show_header and area.height > 1;
            const body = rows.below(area, @intFromBool(has_hdr));
            if (body.isEmpty() or !body.contains(event.position())) return false;
            const vis: usize = body.height;
            const top: usize = if (cur_r >= vis) cur_r - vis + 1 else 0;
            const next_r = @min(top + (event.row - body.y), n - 1);
            const grid_w: u16 = @intCast(cols * 4);
            if (area.width > grid_w and event.col >= area.x + area.width - grid_w) {
                const rel: usize = event.col - (area.x + area.width - grid_w);
                self.selected_col = @min(rel / 4, cols - 1);
            }
            if (next_r == cur_r) {
                self.pin_requested = .{ .row = next_r, .core = @min(self.selected_col, cols - 1) };
            }
            self.selected_row = next_r;
            return true;
        }
        return false;
    }

    pub fn render(self: CoreThreadMatrix, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.threads.len;
        const cols: usize = @min(@max(self.core_count, 1), 6);
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel_r: usize = @min(self.selected_row, n - 1);
        const sel_c: usize = @min(self.selected_col, cols - 1);
        const run_st = self.run_success_style.over(self.style);
        const rdy_st = self.ready_info_style.over(self.style);
        const mtx_st = self.mutex_danger_style.over(self.style);
        const io_st = self.io_warning_style.over(self.style);
        const idl_st = self.idle_muted_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            var ci: usize = cols;
            while (ci > 0) {
                ci -= 1;
                hdr = rows.rightFmt(hdr, 4, "  C{d}", .{ci}, self.header_style.over(self.style), buf);
            }
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel_r >= vis) sel_r - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const th = self.threads[idx];
            const is_sel_r = (idx == sel_r) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel_r) "◆" else " ",
                if (is_sel_r) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            var ci: usize = cols;
            while (ci > 0) {
                ci -= 1;
                const st = th.cores[ci];
                const is_cell = is_sel_r and (ci == sel_c);
                const cst = if (is_cell)
                    self.selected_style.over(self.style)
                else switch (st) {
                    .running => run_st,
                    .runnable => rdy_st,
                    .mutex_blocked => mtx_st,
                    .io_wait => io_st,
                    .idle => idl_st,
                };
                rem = rows.right(rem, stateCell(st, is_cell), 4, cst, buf);
            }

            if (self.show_tids) {
                var tbuf: [16]u8 = undefined;
                const ttxt = std.fmt.bufPrint(&tbuf, "T{d:<4} ", .{th.tid}) catch "";
                rem = rows.left(rem, ttxt, meta, buf);
            }
            rows.cut(
                rem,
                th.name,
                if (is_sel_r) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "core thread matrix navigates cores and emits thread affinity pin target" {
    var cm: CoreThreadMatrix = .{
        .core_count = 4,
        .threads = &.{
            .{ .tid = 101, .name = "whisk-0", .cores = .{ .running, .idle, .idle, .idle, .idle, .idle } },
            .{ .tid = 102, .name = "oven-io", .cores = .{ .idle, .io_wait, .mutex_blocked, .idle, .idle, .idle } },
        },
    };
    try testing.expect(cm.handleKey(.{ .code = .down }));
    try testing.expect(cm.handleKey(.{ .code = .right }));
    try testing.expect(cm.handleKey(.{ .code = .{ .char = 'p' } }));
    const pin = cm.takePin().?;
    try testing.expectEqual(@as(usize, 1), pin.row);
    try testing.expectEqual(@as(usize, 1), pin.core);
    try testing.expect(cm.handleKey(.{ .code = .{ .char = 't' } }));
    try testing.expect(!cm.show_tids);
    try testing.expect(cm.handleMouse(.{ .col = 50, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), cm.selected_row);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    cm.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, cm, "");
    try expectRender(testing.allocator, 1, 1, CoreThreadMatrix{}, "N");
}

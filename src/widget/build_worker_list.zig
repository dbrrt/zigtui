//! `BuildWorkerList`: distributed compile and CI worker pool showing active
//! target, CPU load `%`, OS/arch triple, and pending queue depth.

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

pub const WorkerPoolState = enum {
    compiling,
    idle,
    overloaded,
    offline,
};

pub const BuildWorkerRow = struct {
    worker_id: []const u8,
    os_triple: []const u8,
    active_target: []const u8 = "-",
    cpu_pct: u8 = 0,
    queue_depth: u16 = 0,
    state: WorkerPoolState = .idle,
};

pub const BuildWorkerList = struct {
    pool_name: []const u8 = "CI Build Workers",
    workers: []const BuildWorkerRow = &.{},
    selected: usize = 0,
    drain_requested: ?usize = null,
    show_triples: bool = true,
    show_queues: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No build workers online",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    busy_info_style: Style = Style.default.withFg(.cyan).withBold(),
    idle_success_style: Style = Style.default.withFg(.green),
    hot_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    down_danger_style: Style = Style.default.withFg(.red).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn stateBadge(s: WorkerPoolState) []const u8 {
        return switch (s) {
            .compiling => "[▸BLD] ",
            .idle => "[✓IDL] ",
            .overloaded => "[!HOT] ",
            .offline => "[✕OFF] ",
        };
    }

    pub fn totalQueued(self: BuildWorkerList) u64 {
        var sum: u64 = 0;
        for (self.workers) |w| sum +|= w.queue_depth;
        return sum;
    }

    pub fn takeDrain(self: *BuildWorkerList) ?usize {
        const d = self.drain_requested;
        self.drain_requested = null;
        return d;
    }

    pub fn handleKey(self: *BuildWorkerList, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('t', .{})) {
            self.show_triples = !self.show_triples;
            return true;
        }
        if (key.matches('q', .{})) {
            self.show_queues = !self.show_queues;
            return true;
        }
        const n = self.workers.len;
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
        if (key.is(.enter) or key.matches('d', .{})) {
            self.drain_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *BuildWorkerList, event: MouseEvent, area: Rect) bool {
        const n = self.workers.len;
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
            if (next == cur) self.drain_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: BuildWorkerList, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.workers.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const bsy_st = self.busy_info_style.over(self.style);
        const idl_st = self.idle_success_style.over(self.style);
        const hot_st = self.hot_warning_style.over(self.style);
        const dwn_st = self.down_danger_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} nodes · queued:{d}",
                .{ n, self.totalQueued() },
                bsy_st,
                buf,
            );
            rows.cut(hdr, self.pool_name, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const wk = self.workers[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const s_st = switch (wk.state) {
                .compiling => bsy_st,
                .idle => idl_st,
                .overloaded => hot_st,
                .offline => dwn_st,
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (self.show_queues) {
                rem = rows.rightFmt(rem, 6, " q:{d}", .{wk.queue_depth}, if (wk.queue_depth >= 8) hot_st else meta, buf);
            }
            const cpu: u8 = @min(wk.cpu_pct, 100);
            rem = rows.rightFmt(rem, 6, " {d:>3}%", .{cpu}, s_st, buf);
            if (self.show_triples and wk.os_triple.len > 0) {
                rem = rows.rightFmt(rem, 6, " ({s})", .{wk.os_triple}, meta, buf);
            }

            rem = rows.left(rem, stateBadge(wk.state), s_st, buf);
            var wbuf: [16]u8 = undefined;
            const wtxt = std.fmt.bufPrint(&wbuf, "{s:<7} ", .{wk.worker_id}) catch wk.worker_id;
            rem = rows.left(
                rem,
                wtxt,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
            rows.cut(rem, wk.active_target, meta, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "build worker list sums queued jobs and toggles triple and queue columns" {
    var bw: BuildWorkerList = .{
        .pool_name = "CI Pool: bistro",
        .workers = &.{
            .{ .worker_id = "wk-eu1", .os_triple = "x86_64-lnx", .active_target = "libsauce", .cpu_pct = 84, .queue_depth = 3, .state = .compiling },
            .{ .worker_id = "wk-mac", .os_triple = "arm64-mac", .active_target = "bistro-tui", .cpu_pct = 98, .queue_depth = 11, .state = .overloaded },
        },
    };
    try testing.expectEqual(@as(u64, 14), bw.totalQueued());
    try testing.expect(bw.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), bw.selected);
    try testing.expect(bw.handleKey(.{ .code = .{ .char = 'd' } }));
    try testing.expectEqual(@as(?usize, 1), bw.takeDrain());
    try testing.expect(bw.handleKey(.{ .code = .{ .char = 't' } }));
    try testing.expect(!bw.show_triples);
    try testing.expect(bw.handleKey(.{ .code = .{ .char = 'q' } }));
    try testing.expect(!bw.show_queues);
    try testing.expect(bw.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), bw.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    bw.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, bw, "");
    try expectRender(testing.allocator, 1, 1, BuildWorkerList{}, "N");
}

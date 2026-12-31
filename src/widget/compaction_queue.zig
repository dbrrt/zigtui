//! `CompactionQueue`: background LSM compaction/merge jobs table with input and
//! output megabytes, throughput MB/s, progress `%`, and write-stall alerts.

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

pub const CompactionJobState = enum {
    running,
    queued,
    write_stalled,
};

pub const CompactionJobRow = struct {
    job_label: []const u8,
    span_spec: []const u8 = "L0▸L1",
    input_mb: u32 = 512,
    output_mb: u32 = 380,
    rate_mb_s: u16 = 145,
    progress_pct: u8 = 60,
    state: CompactionJobState = .running,
};

pub const CompactionQueue = struct {
    title: []const u8 = "Compaction Queue",
    jobs: []const CompactionJobRow = &.{},
    selected: usize = 0,
    boost_requested: ?usize = null,
    show_throughput: bool = true,
    show_sizes: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No background compactions active",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    running_success_style: Style = Style.default.withFg(.green),
    queued_warning_style: Style = Style.default.withFg(.yellow),
    stalled_danger_style: Style = Style.default.withFg(.red).withBold(),
    span_info_style: Style = Style.default.withFg(.cyan).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn stalledCount(self: CompactionQueue) usize {
        var count: usize = 0;
        for (self.jobs) |jb| {
            if (jb.state == .write_stalled) count += 1;
        }
        return count;
    }

    pub fn totalRateMbPerSec(self: CompactionQueue) u32 {
        var sum: u32 = 0;
        for (self.jobs) |jb| {
            if (jb.state != .queued) sum +|= jb.rate_mb_s;
        }
        return sum;
    }

    pub fn takeBoost(self: *CompactionQueue) ?usize {
        const b = self.boost_requested;
        self.boost_requested = null;
        return b;
    }

    pub fn handleKey(self: *CompactionQueue, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('t', .{})) {
            self.show_throughput = !self.show_throughput;
            return true;
        }
        if (key.matches('s', .{})) {
            self.show_sizes = !self.show_sizes;
            return true;
        }
        const n = self.jobs.len;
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
        if (key.is(.enter)) {
            self.boost_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *CompactionQueue, event: MouseEvent, area: Rect) bool {
        const n = self.jobs.len;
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
            if (next == cur) self.boost_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: CompactionQueue, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.jobs.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const run_st = self.running_success_style.over(self.style);
        const que_st = self.queued_warning_style.over(self.style);
        const stl_st = self.stalled_danger_style.over(self.style);
        const spn_st = self.span_info_style.over(self.style);
        const stalls = self.stalledCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d}MB/s · {d} stall",
                .{ self.totalRateMbPerSec(), stalls },
                if (stalls > 0) stl_st else run_st,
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
            const jb = self.jobs[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const pct = std.math.clamp(jb.progress_pct, 0, 100);
            const s_st = switch (jb.state) {
                .running => run_st,
                .queued => que_st,
                .write_stalled => stl_st,
            };
            const s_tag = switch (jb.state) {
                .running => "[●RUN]  ",
                .queued => "[~WAIT] ",
                .write_stalled => "[!STAL] ",
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            rem = rows.rightFmt(rem, 6, " {d:>3}%", .{pct}, s_st, buf);
            if (self.show_throughput) {
                rem = rows.rightFmt(rem, 6, " {d}MB/s", .{jb.rate_mb_s}, meta, buf);
            }
            if (self.show_sizes) {
                rem = rows.rightFmt(rem, 6, " {d}▸{d}M", .{ jb.input_mb, jb.output_mb }, meta, buf);
            }

            rem = rows.left(rem, s_tag, s_st, buf);
            var spbuf: [16]u8 = undefined;
            const sptxt = std.fmt.bufPrint(&spbuf, "{s} ", .{jb.span_spec}) catch "";
            rem = rows.left(rem, sptxt, spn_st, buf);
            rows.cut(
                rem,
                jb.job_label,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "compaction queue sums active throughput and counts write stalls" {
    var cq: CompactionQueue = .{
        .jobs = &.{
            .{ .job_label = "cf_orders#84", .span_spec = "L0▸L1", .input_mb = 384, .output_mb = 290, .rate_mb_s = 160, .progress_pct = 74, .state = .write_stalled },
            .{ .job_label = "cf_menus#85", .span_spec = "L2▸L3", .input_mb = 1240, .output_mb = 980, .rate_mb_s = 210, .progress_pct = 38, .state = .running },
        },
    };
    try testing.expectEqual(@as(usize, 1), cq.stalledCount());
    try testing.expectEqual(@as(u32, 370), cq.totalRateMbPerSec());
    try testing.expect(cq.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), cq.selected);
    try testing.expect(cq.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), cq.takeBoost());
    try testing.expect(cq.handleKey(.{ .code = .{ .char = 't' } }));
    try testing.expect(!cq.show_throughput);
    try testing.expect(cq.handleKey(.{ .code = .{ .char = 's' } }));
    try testing.expect(!cq.show_sizes);
    try testing.expect(cq.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), cq.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    cq.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, cq, "");
    try expectRender(testing.allocator, 1, 1, CompactionQueue{}, "N");
}

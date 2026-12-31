//! `WatermarkTimeline`: stream-processing event-time vs processing-time lag
//! table showing watermark skew, late-event drops/s, and window closures.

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

pub const StreamOperatorWatermarkRow = struct {
    operator_name: []const u8,
    event_time_label: []const u8 = "21:04:18",
    watermark_lag_ms: u32 = 420,
    late_drops_per_min: u32 = 0,
    windows_open: u16 = 4,
};

pub const WatermarkTimeline = struct {
    job_title: []const u8 = "Watermarks: flink-kds-tumbling",
    warn_lag_ms: u32 = 5_000,
    operators: []const StreamOperatorWatermarkRow = &.{},
    selected: usize = 0,
    inspect_requested: ?usize = null,
    show_late_drops: bool = true,
    show_windows: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No streaming operators emitting watermarks",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    aligned_success_style: Style = Style.default.withFg(.green),
    skew_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    drop_danger_style: Style = Style.default.withFg(.red).withBold(),
    wm_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn totalLateDropsPerMin(self: WatermarkTimeline) u64 {
        var sum: u64 = 0;
        for (self.operators) |op| sum +|= op.late_drops_per_min;
        return sum;
    }

    pub fn laggingCount(self: WatermarkTimeline) usize {
        var count: usize = 0;
        for (self.operators) |op| {
            if (op.watermark_lag_ms >= self.warn_lag_ms) count += 1;
        }
        return count;
    }

    pub fn takeInspect(self: *WatermarkTimeline) ?usize {
        const i = self.inspect_requested;
        self.inspect_requested = null;
        return i;
    }

    pub fn handleKey(self: *WatermarkTimeline, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('d', .{})) {
            self.show_late_drops = !self.show_late_drops;
            return true;
        }
        if (key.matches('w', .{})) {
            self.show_windows = !self.show_windows;
            return true;
        }
        const n = self.operators.len;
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
            self.inspect_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *WatermarkTimeline, event: MouseEvent, area: Rect) bool {
        const n = self.operators.len;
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

    pub fn render(self: WatermarkTimeline, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.operators.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const ok_st = self.aligned_success_style.over(self.style);
        const skw_st = self.skew_warning_style.over(self.style);
        const drp_st = self.drop_danger_style.over(self.style);
        const wm_st = self.wm_info_style.over(self.style);
        const drops = self.totalLateDropsPerMin();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} lag · {d} drop/m",
                .{ self.laggingCount(), drops },
                if (drops > 0) drp_st else ok_st,
                buf,
            );
            rows.cut(hdr, self.job_title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const op = self.operators[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const is_lag = op.watermark_lag_ms >= self.warn_lag_ms;
            const row_st = if (op.late_drops_per_min > 0)
                drp_st
            else if (is_lag)
                skw_st
            else
                ok_st;

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            rem = rows.rightFmt(rem, 6, " -{d}ms", .{op.watermark_lag_ms}, row_st, buf);
            if (self.show_late_drops) {
                rem = rows.rightFmt(
                    rem,
                    6,
                    " drp:{d}",
                    .{op.late_drops_per_min},
                    if (op.late_drops_per_min > 0) drp_st else meta,
                    buf,
                );
            }
            if (self.show_windows) {
                rem = rows.rightFmt(rem, 6, " {d}win", .{op.windows_open}, meta, buf);
            }

            var wbuf: [20]u8 = undefined;
            const wtxt = std.fmt.bufPrint(&wbuf, "[{s}] ", .{op.event_time_label}) catch "";
            rem = rows.left(rem, wtxt, wm_st, buf);
            rows.cut(
                rem,
                op.operator_name,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "watermark timeline sums late event drops and counts lagging operators" {
    var wt: WatermarkTimeline = .{
        .operators = &.{
            .{ .operator_name = "src_pos_kafka", .event_time_label = "21:04:18", .watermark_lag_ms = 280, .windows_open = 2 },
            .{ .operator_name = "win_5m_revenue", .event_time_label = "21:04:01", .watermark_lag_ms = 17_200, .late_drops_per_min = 42, .windows_open = 6 },
        },
    };
    try testing.expectEqual(@as(usize, 1), wt.laggingCount());
    try testing.expectEqual(@as(u64, 42), wt.totalLateDropsPerMin());
    try testing.expect(wt.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), wt.selected);
    try testing.expect(wt.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), wt.takeInspect());
    try testing.expect(wt.handleKey(.{ .code = .{ .char = 'd' } }));
    try testing.expect(!wt.show_late_drops);
    try testing.expect(wt.handleKey(.{ .code = .{ .char = 'w' } }));
    try testing.expect(!wt.show_windows);
    try testing.expect(wt.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), wt.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    wt.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, wt, "");
    try expectRender(testing.allocator, 1, 1, WatermarkTimeline{}, "N");
}

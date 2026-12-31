//! `IoLatencyGrid`: block and syscall I/O latency heat histogram over rolling
//! time slices (`1us` to `1s`) with p99 tail flags and per-bucket totals.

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

pub const IoBucketRow = struct {
    bucket_label: []const u8,
    counts: [8]u16 = .{ 0, 0, 0, 0, 0, 0, 0, 0 },
    p99_flag: bool = false,
};

pub const IoLatencyGrid = struct {
    device_name: []const u8 = "nvme0n1 (pwrite64)",
    time_window: []const u8 = "t-8s..now",
    buckets: []const IoBucketRow = &.{},
    selected: usize = 0,
    drill_requested: ?usize = null,
    show_totals: bool = true,
    show_p99_markers: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No I/O latency buckets",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    hot_danger_style: Style = Style.default.withFg(.red).withBold(),
    warm_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    cool_info_style: Style = Style.default.withFg(.cyan),
    idle_muted_style: Style = Style.default.withDim(),
    p99_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn bucketSum(b: IoBucketRow) u32 {
        var s: u32 = 0;
        for (b.counts) |c| s +|= c;
        return s;
    }

    pub fn totalOps(self: IoLatencyGrid) u64 {
        var s: u64 = 0;
        for (self.buckets) |b| s +|= bucketSum(b);
        return s;
    }

    fn maxCellCount(self: IoLatencyGrid) u16 {
        var mx: u16 = 1;
        for (self.buckets) |b| {
            for (b.counts) |c| {
                if (c > mx) mx = c;
            }
        }
        return mx;
    }

    pub fn takeDrill(self: *IoLatencyGrid) ?usize {
        const d = self.drill_requested;
        self.drill_requested = null;
        return d;
    }

    pub fn handleKey(self: *IoLatencyGrid, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('t', .{})) {
            self.show_totals = !self.show_totals;
            return true;
        }
        if (key.matches('p', .{})) {
            self.show_p99_markers = !self.show_p99_markers;
            return true;
        }
        const n = self.buckets.len;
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
            self.drill_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *IoLatencyGrid, event: MouseEvent, area: Rect) bool {
        const n = self.buckets.len;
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
            if (next == cur) self.drill_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: IoLatencyGrid, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.buckets.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const hot_st = self.hot_danger_style.over(self.style);
        const wrm_st = self.warm_warning_style.over(self.style);
        const col_st = self.cool_info_style.over(self.style);
        const idl_st = self.idle_muted_style.over(self.style);
        const p99_st = self.p99_accent_style.over(self.style);
        const mx: u32 = self.maxCellCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{s} · {d} ops",
                .{ self.time_window, self.totalOps() },
                col_st,
                buf,
            );
            rows.cut(hdr, self.device_name, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const bk = self.buckets[idx];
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
            if (self.show_totals) {
                rem = rows.rightFmt(rem, 4, " {d:>4}ops", .{bucketSum(bk)}, meta, buf);
            }

            var lbuf: [16]u8 = undefined;
            const ltxt = std.fmt.bufPrint(&lbuf, "{s:<10} ", .{bk.bucket_label}) catch bk.bucket_label;
            rem = rows.left(
                rem,
                ltxt,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );

            if (rem.width >= 18) {
                _ = buf.setCell(rem.x, y, "[", idl_st);
                for (bk.counts, 0..) |cnt, ti| {
                    const cx: u16 = rem.x + 1 + @as(u16, @intCast(ti * 2));
                    const ratio: u32 = (@as(u32, cnt) * 100) / mx;
                    const gl: []const u8 = if (cnt == 0)
                        "·"
                    else if (ratio < 25)
                        "░"
                    else if (ratio < 55)
                        "▒"
                    else if (ratio < 80)
                        "▓"
                    else
                        "█";
                    const cst = if (cnt == 0)
                        idl_st
                    else if (ratio < 40)
                        col_st
                    else if (ratio < 75)
                        wrm_st
                    else
                        hot_st;
                    _ = buf.setCell(cx, y, gl, cst);
                    _ = buf.setCell(cx + 1, y, gl, cst);
                }
                _ = buf.setCell(rem.x + 17, y, "]", idl_st);
                rem = .init(rem.x + 18, y, rem.width - 18, 1);
            }

            if (self.show_p99_markers and bk.p99_flag and !rem.isEmpty()) {
                rows.cut(rem, " [!p99]", p99_st, buf);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "io latency grid sums bucket IOPS and toggles p99 and total markers" {
    var io: IoLatencyGrid = .{
        .device_name = "nvme0n1 (fsync)",
        .buckets = &.{
            .{ .bucket_label = "16-64us", .counts = .{ 40, 52, 48, 60, 55, 50, 44, 49 } },
            .{ .bucket_label = "4-16ms", .counts = .{ 0, 2, 1, 8, 4, 1, 0, 2 }, .p99_flag = true },
        },
    };
    try testing.expectEqual(@as(u64, 416), io.totalOps());
    try testing.expect(io.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), io.selected);
    try testing.expect(io.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), io.takeDrill());
    try testing.expect(io.handleKey(.{ .code = .{ .char = 't' } }));
    try testing.expect(!io.show_totals);
    try testing.expect(io.handleKey(.{ .code = .{ .char = 'p' } }));
    try testing.expect(!io.show_p99_markers);
    try testing.expect(io.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), io.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    io.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, io, "");
    try expectRender(testing.allocator, 1, 1, IoLatencyGrid{}, "N");
}

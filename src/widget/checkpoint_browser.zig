//! `CheckpointBrowser`: training step checkpoints table showing evaluation
//! metric deltas, disk footprint, and promote/prune action requests.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const format = @import("../format.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const CheckpointAction = enum {
    promote,
    prune,
};

pub const CheckpointRequest = struct {
    index: usize,
    action: CheckpointAction,
};

pub const TrainingCheckpoint = struct {
    step: u32,
    eval_score: f64,
    delta_score: f64 = 0.0,
    size_mb: u32 = 0,
    promoted: bool = false,
};

pub const CheckpointBrowser = struct {
    title: []const u8 = "Training Checkpoints",
    checkpoints: []const TrainingCheckpoint = &.{},
    selected: usize = 0,
    requested: ?CheckpointRequest = null,
    show_header: bool = true,
    empty_text: []const u8 = "No training checkpoints",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    promoted_success_style: Style = Style.default.withFg(.green).withBold(),
    gain_info_style: Style = Style.default.withFg(.cyan),
    drop_danger_style: Style = Style.default.withFg(.red),
    size_warning_style: Style = Style.default.withFg(.yellow),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    fn cleanMetric(v: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, -999.0, 999.0) else 0.0;
    }

    pub fn totalDiskMb(self: CheckpointBrowser) u64 {
        var sum: u64 = 0;
        for (self.checkpoints) |cp| sum += cp.size_mb;
        return sum;
    }

    pub fn takeRequest(self: *CheckpointBrowser) ?CheckpointRequest {
        const req = self.requested;
        self.requested = null;
        return req;
    }

    pub fn handleKey(self: *CheckpointBrowser, key: Key) bool {
        const n = self.checkpoints.len;
        if (!self.focused or n == 0) return false;
        const cur: usize = @min(self.selected, n - 1);
        if (key.is(.up) or key.matches('k', .{})) {
            self.selected = cur -| 1;
            return true;
        }
        if (key.is(.down) or key.matches('j', .{})) {
            self.selected = @min(cur + 1, n - 1);
            return true;
        }
        if (key.matches('p', .{}) or key.is(.enter)) {
            self.requested = .{ .index = cur, .action = .promote };
            return true;
        }
        if (key.matches('x', .{}) or key.matches('d', .{})) {
            self.requested = .{ .index = cur, .action = .prune };
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *CheckpointBrowser, event: MouseEvent, area: Rect) bool {
        const n = self.checkpoints.len;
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
            self.selected = @min(top + (event.row - body.y), n - 1);
            return true;
        }
        return false;
    }

    pub fn render(self: CheckpointBrowser, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.checkpoints.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const prm_st = self.promoted_success_style.over(self.style);
        const gain_st = self.gain_info_style.over(self.style);
        const drop_st = self.drop_danger_style.over(self.style);
        const sz_st = self.size_warning_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} ckpt ({d}MB)",
                .{ n, self.totalDiskMb() },
                sz_st,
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
            const cp = self.checkpoints[idx];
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
            rem = rows.rightFmt(rem, 4, " {d:>4}MB", .{cp.size_mb}, sz_st, buf);

            const dl = cleanMetric(cp.delta_score);
            var dbuf: [16]u8 = undefined;
            const dsign: []const u8 = if (dl >= 0.001) "+" else if (dl <= -0.001) "-" else "=";
            rem = rows.rightFmt(
                rem,
                4,
                " ({s}{s})",
                .{ dsign, format.compact(@abs(dl), &dbuf) },
                if (dl > 0.001) gain_st else if (dl < -0.001) drop_st else meta,
                buf,
            );

            var ebuf: [16]u8 = undefined;
            rem = rows.rightFmt(
                rem,
                4,
                " eval:{s}",
                .{format.compact(cleanMetric(cp.eval_score), &ebuf)},
                if (cp.promoted) prm_st else gain_st,
                buf,
            );

            rem = rows.left(
                rem,
                if (cp.promoted) "[✓ BEST] " else "         ",
                if (cp.promoted) prm_st else meta,
                buf,
            );

            var sbuf: [28]u8 = undefined;
            const stxt = std.fmt.bufPrint(&sbuf, "ckpt-step-{d}", .{cp.step}) catch "ckpt";
            rows.cut(
                rem,
                stxt,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "checkpoint browser sums disk footprint and emits promote and prune actions" {
    var cb: CheckpointBrowser = .{
        .title = "Checkpoints",
        .checkpoints = &.{
            .{ .step = 500, .eval_score = 0.84, .delta_score = 0.06, .size_mb = 320 },
            .{ .step = 1000, .eval_score = 0.91, .delta_score = 0.07, .size_mb = 320, .promoted = true },
            .{ .step = 1500, .eval_score = 0.89, .delta_score = -0.02, .size_mb = 320 },
        },
    };
    try testing.expectEqual(@as(u64, 960), cb.totalDiskMb());
    try testing.expect(cb.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), cb.selected);
    try testing.expect(cb.handleKey(.{ .code = .{ .char = 'p' } }));
    try testing.expectEqual(CheckpointAction.promote, cb.takeRequest().?.action);
    try testing.expect(cb.handleKey(.{ .code = .{ .char = 'x' } }));
    try testing.expectEqual(CheckpointAction.prune, cb.takeRequest().?.action);
    try testing.expect(cb.handleMouse(.{ .col = 8, .row = 3, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 2), cb.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    cb.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, cb, "");
    try expectRender(testing.allocator, 1, 1, CheckpointBrowser{}, "N");
}

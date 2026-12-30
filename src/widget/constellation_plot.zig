//! `ConstellationPlot`: digital modulation I/Q scatter (`QPSK`, `16-QAM`) with
//! quadrature decision grid, ideal symbol targets, and RMS EVM readout.

const canvas = @import("canvas.zig");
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

pub const IqSymbol = struct {
    i: f64,
    q: f64,
};

pub const qpsk_targets = [_]IqSymbol{
    .{ .i = 1.0, .q = 1.0 },
    .{ .i = -1.0, .q = 1.0 },
    .{ .i = -1.0, .q = -1.0 },
    .{ .i = 1.0, .q = -1.0 },
};

pub const ConstellationPlot = struct {
    title: []const u8 = "Constellation",
    symbols: []const IqSymbol = &.{},
    /// Ideal constellation centroids (defaults to QPSK `±1 ± j1`).
    targets: []const IqSymbol = &qpsk_targets,
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No symbols",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    symbol_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    target_warning_style: Style = Style.default.withFg(.yellow),
    axis_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    fn clean(v: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, -1e6, 1e6) else 0;
    }

    /// Root-mean-square Error Vector Magnitude (`%`) relative to nearest target.
    pub fn evmPercent(self: ConstellationPlot) f64 {
        if (self.symbols.len == 0 or self.targets.len == 0) return 0;
        var err_sq_sum: f64 = 0;
        var ref_sq_sum: f64 = 0;
        for (self.symbols) |sym| {
            const si = clean(sym.i);
            const sq = clean(sym.q);
            var best_d2: f64 = std.math.inf(f64);
            var best_r2: f64 = 1.0;
            for (self.targets) |tgt| {
                const ti = clean(tgt.i);
                const tq = clean(tgt.q);
                const di = si - ti;
                const dq = sq - tq;
                const d2 = di * di + dq * dq;
                if (d2 < best_d2) {
                    best_d2 = d2;
                    best_r2 = @max(1e-9, ti * ti + tq * tq);
                }
            }
            err_sq_sum += best_d2;
            ref_sq_sum += best_r2;
        }
        return @sqrt(err_sq_sum / @max(1e-9, ref_sq_sum)) * 100.0;
    }

    pub fn handleKey(self: *ConstellationPlot, key: Key) bool {
        const n = self.symbols.len;
        if (!self.focused or n == 0) return false;
        const cur = @min(self.selected, n - 1);
        if (key.is(.left) or key.matches('h', .{})) {
            self.selected = cur -| 1;
            return true;
        }
        if (key.is(.right) or key.matches('l', .{})) {
            self.selected = @min(cur + 1, n - 1);
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *ConstellationPlot, event: MouseEvent, area: Rect) bool {
        const n = self.symbols.len;
        if (n == 0 or area.isEmpty() or !area.contains(event.position())) return false;
        const cur = @min(self.selected, n - 1);
        if (event.action == .scroll_up) {
            self.selected = cur -| 1;
            return true;
        }
        if (event.action == .scroll_down) {
            self.selected = @min(cur + 1, n - 1);
            return true;
        }
        if (event.isLeft(.press)) {
            const rel: usize = event.col - area.x;
            self.selected = @min((rel * n) / @as(usize, area.width), n - 1);
            return true;
        }
        return false;
    }

    pub fn render(self: ConstellationPlot, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        if (self.symbols.len == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        var max_ext: f64 = 1.4;
        for (self.targets) |t| {
            max_ext = @max(max_ext, @max(@abs(clean(t.i)), @abs(clean(t.q))) * 1.25);
        }
        for (self.symbols) |s| {
            max_ext = @max(max_ext, @max(@abs(clean(s.i)), @abs(clean(s.q))) * 1.15);
        }

        const sel = @min(self.selected, self.symbols.len - 1);
        const ss = self.symbols[sel];
        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var ibuf: [20]u8 = undefined;
            var qbuf: [20]u8 = undefined;
            var ebuf: [20]u8 = undefined;
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "I={s} Q={s} EVM={s}%",
                .{
                    format.compact(clean(ss.i), &ibuf),
                    format.compact(clean(ss.q), &qbuf),
                    format.compact(self.evmPercent(), &ebuf),
                },
                meta,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const plot = rows.below(area, @intFromBool(has_hdr));
        if (plot.isEmpty()) return;

        const dw: f64 = @floatFromInt(@as(u32, plot.width) * 2);
        const dh: f64 = @floatFromInt(@as(u32, plot.height) * 4);
        const sz = @max(1.0, @min(dw, dh));
        const x_ext = max_ext * (dw / sz);
        const y_ext = max_ext * (dh / sz);

        var dots = canvas.Canvas.init(buf, plot);
        dots.x_bounds = .{ -x_ext, x_ext };
        dots.y_bounds = .{ -y_ext, y_ext };

        // I/Q decision axes.
        dots.style = self.axis_style.over(self.style);
        dots.line(-x_ext, 0, x_ext, 0);
        dots.line(0, -y_ext, 0, y_ext);

        // Received symbol cloud.
        dots.style = self.symbol_accent_style.over(self.style);
        for (self.symbols) |sym| {
            dots.point(clean(sym.i), clean(sym.q));
        }

        const w_max: f64 = @floatFromInt(plot.width - 1);
        const h_max: f64 = @floatFromInt(plot.height - 1);

        // Ideal constellation targets (`+`).
        for (self.targets) |tgt| {
            const nx = std.math.clamp((clean(tgt.i) + x_ext) / (2.0 * x_ext), 0, 1);
            const ny = std.math.clamp((clean(tgt.q) + y_ext) / (2.0 * y_ext), 0, 1);
            const cx: u16 = @intFromFloat(@round(nx * w_max));
            const cy: u16 = @intFromFloat(@round((1.0 - ny) * h_max));
            _ = buf.setCell(plot.x + cx, plot.y + cy, "+", self.target_warning_style.over(self.style));
        }

        // Selected symbol cursor.
        if (self.focused) {
            const nx = std.math.clamp((clean(ss.i) + x_ext) / (2.0 * x_ext), 0, 1);
            const ny = std.math.clamp((clean(ss.q) + y_ext) / (2.0 * y_ext), 0, 1);
            const cx: u16 = @intFromFloat(@round(nx * w_max));
            const cy: u16 = @intFromFloat(@round((1.0 - ny) * h_max));
            _ = buf.setCell(plot.x + cx, plot.y + cy, "◆", self.selected_style.over(self.style));
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "constellation plot draws I/Q symbols, decision grid and EVM" {
    var cp: ConstellationPlot = .{
        .title = "Pager QPSK",
        .symbols = &.{
            .{ .i = 0.96, .q = 1.04 },
            .{ .i = -1.05, .q = 0.95 },
            .{ .i = -0.94, .q = -1.02 },
            .{ .i = 1.03, .q = -0.97 },
        },
    };
    try testing.expect(cp.evmPercent() < 10.0);
    try testing.expect(cp.handleKey(.{ .code = .right }));
    try testing.expectEqual(@as(usize, 1), cp.selected);
    try testing.expect(cp.handleMouse(.{ .col = 14, .row = 3, .button = .left, .action = .press }, .init(0, 0, 38, 8)));
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 38, 8));
    defer buf.deinit();
    cp.render(.init(0, 0, 38, 8), &buf);
    try expectRender(testing.allocator, 0, 0, cp, "");
    try expectRender(testing.allocator, 1, 1, ConstellationPlot{}, "N");
}

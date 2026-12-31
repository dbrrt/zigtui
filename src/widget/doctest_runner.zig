//! `DoctestRunner`: embedded documentation example runner listing extracted
//! fenced blocks, execution latency, pass/fail status, and stdout diff preview.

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

pub const DoctestStatus = enum {
    passed,
    failed,
    running,
    skipped,
};

pub const DoctestCase = struct {
    symbol: []const u8,
    block_index: u16 = 1,
    status: DoctestStatus = .passed,
    duration_ms: u32 = 0,
    expected_out: []const u8 = "",
    actual_out: []const u8 = "",
};

pub const DoctestRunner = struct {
    title: []const u8 = "Doctest Runner",
    cases: []const DoctestCase = &.{},
    selected: usize = 0,
    rerun_requested: ?usize = null,
    show_output: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No fenced doc examples found",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    pass_success_style: Style = Style.default.withFg(.green).withBold(),
    fail_danger_style: Style = Style.default.withFg(.red).withBold(),
    run_info_style: Style = Style.default.withFg(.cyan).withBold(),
    skip_warning_style: Style = Style.default.withFg(.yellow),
    sym_accent_style: Style = Style.default.withFg(.magenta),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn passedCount(self: DoctestRunner) usize {
        var count: usize = 0;
        for (self.cases) |c| {
            if (c.status == .passed) count += 1;
        }
        return count;
    }

    pub fn failedCount(self: DoctestRunner) usize {
        var count: usize = 0;
        for (self.cases) |c| {
            if (c.status == .failed) count += 1;
        }
        return count;
    }

    pub fn takeRerun(self: *DoctestRunner) ?usize {
        const r = self.rerun_requested;
        self.rerun_requested = null;
        return r;
    }

    pub fn statusBadge(st: DoctestStatus) []const u8 {
        return switch (st) {
            .passed => "✓ PASS",
            .failed => "✕ FAIL",
            .running => "~ RUN ",
            .skipped => "- SKIP",
        };
    }

    pub fn handleKey(self: *DoctestRunner, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('o', .{})) {
            self.show_output = !self.show_output;
            return true;
        }
        const n = self.cases.len;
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
        if (key.is(.enter) or key.matches('r', .{})) {
            self.rerun_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *DoctestRunner, event: MouseEvent, area: Rect) bool {
        const n = self.cases.len;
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
            const after_hdr = rows.below(area, @intFromBool(has_hdr));
            const has_out = self.show_output and after_hdr.height > 1;
            const list_h: u16 = if (has_out) after_hdr.height - 1 else after_hdr.height;
            const body: Rect = .init(after_hdr.x, after_hdr.y, after_hdr.width, list_h);
            if (body.isEmpty() or !body.contains(event.position())) return false;
            const vis: usize = body.height;
            const top: usize = if (cur >= vis) cur - vis + 1 else 0;
            const next = @min(top + (event.row - body.y), n - 1);
            if (next == cur) self.rerun_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: DoctestRunner, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.cases.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const pas_st = self.pass_success_style.over(self.style);
        const fal_st = self.fail_danger_style.over(self.style);
        const run_st = self.run_info_style.over(self.style);
        const skp_st = self.skip_warning_style.over(self.style);
        const sym_st = self.sym_accent_style.over(self.style);

        const fail_n = self.failedCount();
        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} pass · {d} fail",
                .{ self.passedCount(), fail_n },
                if (fail_n > 0) fal_st else pas_st,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const after_hdr = rows.below(area, @intFromBool(has_hdr));
        if (after_hdr.isEmpty()) return;

        const has_out = self.show_output and after_hdr.height > 1;
        const list_h: u16 = if (has_out) after_hdr.height - 1 else after_hdr.height;
        const body: Rect = .init(after_hdr.x, after_hdr.y, after_hdr.width, list_h);

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const cs = self.cases[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const s_st = switch (cs.status) {
                .passed => pas_st,
                .failed => fal_st,
                .running => run_st,
                .skipped => skp_st,
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            rem = rows.rightFmt(rem, 4, " {d:>3}ms", .{cs.duration_ms}, meta, buf);

            var bbuf: [16]u8 = undefined;
            const btxt = std.fmt.bufPrint(&bbuf, "[{s}] ", .{statusBadge(cs.status)}) catch "";
            rem = rows.left(rem, btxt, s_st, buf);

            var sbuf: [64]u8 = undefined;
            const stxt = std.fmt.bufPrint(&sbuf, "{s}#{d}", .{ cs.symbol, cs.block_index }) catch cs.symbol;
            rows.cut(
                rem,
                stxt,
                if (is_sel) self.selected_style.over(self.style) else sym_st,
                buf,
            );
        }

        if (has_out) {
            const cur_cs = self.cases[sel];
            const oy = after_hdr.y + list_h;
            const half: u16 = after_hdr.width / 2;
            if (half > 4) {
                var exp_r: Rect = .init(after_hdr.x, oy, half, 1);
                exp_r = rows.left(exp_r, "exp: ", meta, buf);
                rows.cut(exp_r, cur_cs.expected_out, pas_st, buf);

                const rw: u16 = after_hdr.width - half;
                var got_r: Rect = .init(after_hdr.x + half, oy, rw, 1);
                got_r = rows.left(got_r, " │ got: ", meta, buf);
                rows.cut(
                    got_r,
                    cur_cs.actual_out,
                    if (cur_cs.status == .failed) fal_st else pas_st,
                    buf,
                );
            } else {
                rows.cut(.init(after_hdr.x, oy, after_hdr.width, 1), cur_cs.actual_out, meta, buf);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "doctest runner summarizes pass/fail counts and previews stdout mismatch" {
    var dr: DoctestRunner = .{
        .cases = &.{
            .{ .symbol = "sauce.whiskEmulsion", .block_index = 1, .status = .passed, .duration_ms = 14, .expected_out = "61.5C", .actual_out = "61.5C" },
            .{ .symbol = "stock.reduceRatio", .block_index = 2, .status = .failed, .duration_ms = 22, .expected_out = "0.50", .actual_out = "0.48" },
            .{ .symbol = "pastry.foldLayers", .block_index = 1, .status = .skipped, .duration_ms = 0, .expected_out = "27", .actual_out = "-" },
        },
    };
    try testing.expectEqual(@as(usize, 1), dr.passedCount());
    try testing.expectEqual(@as(usize, 1), dr.failedCount());
    try testing.expect(dr.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), dr.selected);
    try testing.expect(dr.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), dr.takeRerun());
    try testing.expect(dr.handleKey(.{ .code = .{ .char = 'o' } }));
    try testing.expect(!dr.show_output);
    try testing.expect(dr.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 6)));
    try testing.expectEqual(@as(usize, 0), dr.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 6));
    defer buf.deinit();
    dr.render(.init(0, 0, 56, 6), &buf);
    try expectRender(testing.allocator, 0, 0, dr, "");
    try expectRender(testing.allocator, 1, 1, DoctestRunner{}, "N");
}

//! `DatasetViewer`: paginated prompt, model output, reference answer, and
//! evaluation score table for LLM eval suites and fine-tuning datasets.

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

pub const DatasetRow = struct {
    id: []const u8,
    prompt: []const u8,
    output: []const u8,
    reference: []const u8 = "",
    score: f64 = 0,
};

pub const DatasetViewer = struct {
    title: []const u8 = "Eval Dataset",
    entries: []const DatasetRow = &.{},
    page_size: usize = 3,
    selected: usize = 0,
    pass_threshold: f64 = 0.8,
    show_header: bool = true,
    empty_text: []const u8 = "No dataset rows",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    pass_success_style: Style = Style.default.withFg(.green).withBold(),
    warn_warning_style: Style = Style.default.withFg(.yellow),
    fail_danger_style: Style = Style.default.withFg(.red).withBold(),
    prompt_info_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    fn cleanScore(v: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, 0, 1) else 0;
    }

    pub fn effectivePageSize(self: DatasetViewer) usize {
        return @max(@as(usize, 1), @min(self.page_size, 64));
    }

    pub fn pageCount(self: DatasetViewer) usize {
        if (self.entries.len == 0) return 0;
        const ps = self.effectivePageSize();
        return (self.entries.len + ps - 1) / ps;
    }

    pub fn currentPage(self: DatasetViewer) usize {
        if (self.entries.len == 0) return 0;
        const sel: usize = @min(self.selected, self.entries.len - 1);
        return sel / self.effectivePageSize();
    }

    pub fn meanScore(self: DatasetViewer) f64 {
        if (self.entries.len == 0) return 0;
        var sum: f64 = 0;
        for (self.entries) |e| sum += cleanScore(e.score);
        return sum / @as(f64, @floatFromInt(self.entries.len));
    }

    fn scoreStyle(self: DatasetViewer, sc: f64) Style {
        const thresh = if (std.math.isFinite(self.pass_threshold)) std.math.clamp(self.pass_threshold, 0.05, 0.99) else 0.8;
        if (sc >= thresh) return self.pass_success_style.over(self.style);
        if (sc >= thresh * 0.65) return self.warn_warning_style.over(self.style);
        return self.fail_danger_style.over(self.style);
    }

    pub fn handleKey(self: *DatasetViewer, key: Key) bool {
        const n = self.entries.len;
        if (!self.focused or n == 0) return false;
        const cur: usize = @min(self.selected, n - 1);
        const ps = self.effectivePageSize();
        if (key.is(.up) or key.matches('k', .{})) {
            self.selected = cur -| 1;
            return true;
        }
        if (key.is(.down) or key.matches('j', .{})) {
            self.selected = @min(cur + 1, n - 1);
            return true;
        }
        if (key.is(.left) or key.is(.page_up) or key.matches('[', .{})) {
            self.selected = cur -| ps;
            return true;
        }
        if (key.is(.right) or key.is(.page_down) or key.matches(']', .{})) {
            self.selected = @min(cur + ps, n - 1);
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *DatasetViewer, event: MouseEvent, area: Rect) bool {
        const n = self.entries.len;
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
            const ps = self.effectivePageSize();
            const pg_start = (cur / ps) * ps;
            const clicked_off: usize = event.row - body.y;
            if (clicked_off < ps and pg_start + clicked_off < n) {
                self.selected = pg_start + clicked_off;
                return true;
            }
        }
        return false;
    }

    pub fn render(self: DatasetViewer, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.entries.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const ps = self.effectivePageSize();
        const pg = self.currentPage();
        const pg_total = self.pageCount();
        const avg = self.meanScore();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var abuf: [16]u8 = undefined;
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "avg:{s} pg {d}/{d}",
                .{ format.compact(avg, &abuf), pg + 1, pg_total },
                self.scoreStyle(avg),
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const pg_start = pg * ps;
        const pg_end = @min(n, pg_start + ps);
        const detail_avail = body.height > (pg_end - pg_start) and body.height >= 3;
        const list_h: u16 = if (detail_avail) body.height - 1 else body.height;

        var r: u16 = 0;
        while (r < list_h and pg_start + r < pg_end) : (r += 1) {
            const idx = pg_start + r;
            const e = self.entries[idx];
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
            const sc = cleanScore(e.score);
            const sc_st = self.scoreStyle(sc);
            const thresh = if (std.math.isFinite(self.pass_threshold)) std.math.clamp(self.pass_threshold, 0.05, 0.99) else 0.8;
            var sbuf: [16]u8 = undefined;
            rem = rows.rightFmt(
                rem,
                4,
                "{s}{s}",
                .{ if (sc >= thresh) "✓" else "✕", format.compact(sc, &sbuf) },
                sc_st,
                buf,
            );

            var id_buf: [20]u8 = undefined;
            const id_txt = std.fmt.bufPrint(&id_buf, "{s} ", .{e.id}) catch e.id;
            rem = rows.left(
                rem,
                id_txt,
                if (is_sel) self.selected_style.over(self.style) else meta,
                buf,
            );

            const half_w: u16 = rem.width / 2;
            if (half_w >= 6) {
                rows.cut(.init(rem.x, y, half_w - 1, 1), e.prompt, self.prompt_info_style.over(self.style), buf);
                rows.cut(
                    .init(rem.x + half_w, y, rem.width - half_w, 1),
                    e.output,
                    if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                    buf,
                );
            } else {
                rows.cut(rem, e.prompt, self.prompt_info_style.over(self.style), buf);
            }
        }

        if (detail_avail) {
            const se = self.entries[sel];
            const dy = body.y + body.height - 1;
            var dbuf: [96]u8 = undefined;
            const dtxt = std.fmt.bufPrint(
                &dbuf,
                "  Ref: {s} | Out: {s}",
                .{ if (se.reference.len > 0) se.reference else "-", se.output },
            ) catch se.reference;
            rows.cut(.init(body.x, dy, body.width, 1), dtxt, meta, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "dataset viewer paginates prompt output reference rows and computes mean score" {
    var dv: DatasetViewer = .{
        .title = "Recipe QA Eval",
        .page_size = 2,
        .entries = &.{
            .{ .id = "#01", .prompt = "Temp for medium-rare steak?", .output = "54C internal", .reference = "54C (130F)", .score = 0.96 },
            .{ .id = "#02", .prompt = "Baker's % for 70% hydration?", .output = "700g water/1kg", .reference = "700g per 1000g flour", .score = 0.94 },
            .{ .id = "#03", .prompt = "Sub for buttermilk?", .output = "heavy cream", .reference = "milk + lemon juice", .score = 0.35 },
        },
    };
    try testing.expectEqual(@as(usize, 2), dv.pageCount());
    try testing.expect(dv.meanScore() > 0.7);
    try testing.expect(dv.handleKey(.{ .code = .right }));
    try testing.expectEqual(@as(usize, 1), dv.currentPage());
    try testing.expect(dv.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 48, 6)));
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 48, 6));
    defer buf.deinit();
    dv.render(.init(0, 0, 48, 6), &buf);
    try expectRender(testing.allocator, 0, 0, dv, "");
    try expectRender(testing.allocator, 1, 1, DatasetViewer{}, "N");
}

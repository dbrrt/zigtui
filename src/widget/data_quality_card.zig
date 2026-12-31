//! `DataQualityCard`: table assertions scorecard (`not_null`, `unique`,
//! `freshness`, `row_count_drift`) with failing-row count and sample query hint.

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

pub const DqAssertionOutcome = enum {
    passed,
    warned,
    failed,
};

pub const DqAssertionRow = struct {
    rule_name: []const u8,
    target_column: []const u8 = "id",
    bad_rows: u32 = 0,
    outcome: DqAssertionOutcome = .passed,
};

pub const DataQualityCard = struct {
    dataset_title: []const u8 = "DQ Scorecard: mart.daily_revenue",
    assertions: []const DqAssertionRow = &.{},
    selected: usize = 0,
    query_requested: ?usize = null,
    show_columns: bool = true,
    show_bad_rows: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No data-quality assertions configured",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    pass_success_style: Style = Style.default.withFg(.green),
    warn_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    fail_danger_style: Style = Style.default.withFg(.red).withBold(),
    col_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn failedCount(self: DataQualityCard) usize {
        var count: usize = 0;
        for (self.assertions) |as| {
            if (as.outcome == .failed) count += 1;
        }
        return count;
    }

    pub fn passScorePct(self: DataQualityCard) u8 {
        if (self.assertions.len == 0) return 100;
        var passed: usize = 0;
        for (self.assertions) |as| {
            if (as.outcome == .passed) passed += 1;
        }
        return @intCast(@min((passed * 100) / self.assertions.len, 100));
    }

    pub fn takeQuery(self: *DataQualityCard) ?usize {
        const q = self.query_requested;
        self.query_requested = null;
        return q;
    }

    pub fn handleKey(self: *DataQualityCard, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('c', .{})) {
            self.show_columns = !self.show_columns;
            return true;
        }
        if (key.matches('b', .{})) {
            self.show_bad_rows = !self.show_bad_rows;
            return true;
        }
        const n = self.assertions.len;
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
            self.query_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *DataQualityCard, event: MouseEvent, area: Rect) bool {
        const n = self.assertions.len;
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
            if (next == cur) self.query_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: DataQualityCard, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.assertions.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const ok_st = self.pass_success_style.over(self.style);
        const wrn_st = self.warn_warning_style.over(self.style);
        const err_st = self.fail_danger_style.over(self.style);
        const col_st = self.col_info_style.over(self.style);
        const fails = self.failedCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d}% pass · {d} fail",
                .{ self.passScorePct(), fails },
                if (fails > 0) err_st else ok_st,
                buf,
            );
            rows.cut(hdr, self.dataset_title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const as = self.assertions[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const o_st = switch (as.outcome) {
                .passed => ok_st,
                .warned => wrn_st,
                .failed => err_st,
            };
            const o_tag = switch (as.outcome) {
                .passed => "[✓PASS] ",
                .warned => "[▲WARN] ",
                .failed => "[✕FAIL] ",
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (self.show_bad_rows) {
                rem = rows.rightFmt(
                    rem,
                    6,
                    " {d} bad",
                    .{as.bad_rows},
                    if (as.bad_rows > 0) o_st else meta,
                    buf,
                );
            }
            if (self.show_columns) {
                rem = rows.rightFmt(rem, 6, " ({s})", .{as.target_column}, col_st, buf);
            }

            rem = rows.left(rem, o_tag, o_st, buf);
            rows.cut(
                rem,
                as.rule_name,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "data quality card computes pass score and requests sample query" {
    var dq: DataQualityCard = .{
        .assertions = &.{
            .{ .rule_name = "not_null", .target_column = "order_id", .bad_rows = 0, .outcome = .passed },
            .{ .rule_name = "positive_total", .target_column = "gross_eur", .bad_rows = 14, .outcome = .failed },
        },
    };
    try testing.expectEqual(@as(usize, 1), dq.failedCount());
    try testing.expectEqual(@as(u8, 50), dq.passScorePct());
    try testing.expect(dq.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), dq.selected);
    try testing.expect(dq.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), dq.takeQuery());
    try testing.expect(dq.handleKey(.{ .code = .{ .char = 'c' } }));
    try testing.expect(!dq.show_columns);
    try testing.expect(dq.handleKey(.{ .code = .{ .char = 'b' } }));
    try testing.expect(!dq.show_bad_rows);
    try testing.expect(dq.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), dq.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    dq.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, dq, "");
    try expectRender(testing.allocator, 1, 1, DataQualityCard{}, "N");
}

//! `ResultDiffView`: query-result comparison grid keying rows by primary key
//! to highlight value deltas between two runs or environments.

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

pub const ResultRowDiffKind = enum {
    unchanged,
    modified,
    inserted,
    deleted,
};

pub const ResultDiffRow = struct {
    pk_key: []const u8,
    column_name: []const u8 = "*",
    left_value: []const u8 = "",
    right_value: []const u8 = "",
    diff_kind: ResultRowDiffKind = .modified,
};

pub const ResultDiffView = struct {
    title: []const u8 = "Result Diff (staging vs prod)",
    rows_diff: []const ResultDiffRow = &.{},
    selected: usize = 0,
    inspect_requested: ?usize = null,
    show_unchanged: bool = true,
    show_column: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No query result deltas",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    added_success_style: Style = Style.default.withFg(.green).withBold(),
    changed_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    deleted_danger_style: Style = Style.default.withFg(.red).withBold(),
    pk_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn deltaCount(self: ResultDiffView) usize {
        var count: usize = 0;
        for (self.rows_diff) |rd| {
            if (rd.diff_kind != .unchanged) count += 1;
        }
        return count;
    }

    pub fn visibleCount(self: ResultDiffView) usize {
        if (self.show_unchanged) return self.rows_diff.len;
        return self.deltaCount();
    }

    fn visibleIndexToRaw(self: ResultDiffView, vis_idx: usize) ?usize {
        if (self.show_unchanged) {
            return if (vis_idx < self.rows_diff.len) vis_idx else null;
        }
        var seen: usize = 0;
        for (self.rows_diff, 0..) |rd, raw_i| {
            if (rd.diff_kind == .unchanged) continue;
            if (seen == vis_idx) return raw_i;
            seen += 1;
        }
        return null;
    }

    pub fn kindBadge(k: ResultRowDiffKind) []const u8 {
        return switch (k) {
            .unchanged => "[=]",
            .modified => "[~]",
            .inserted => "[+]",
            .deleted => "[-]",
        };
    }

    pub fn takeInspect(self: *ResultDiffView) ?usize {
        const req = self.inspect_requested;
        self.inspect_requested = null;
        return req;
    }

    pub fn handleKey(self: *ResultDiffView, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('u', .{})) {
            self.show_unchanged = !self.show_unchanged;
            return true;
        }
        if (key.matches('c', .{})) {
            self.show_column = !self.show_column;
            return true;
        }
        const n = self.visibleCount();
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
            self.inspect_requested = self.visibleIndexToRaw(cur);
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *ResultDiffView, event: MouseEvent, area: Rect) bool {
        const n = self.visibleCount();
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
            if (next == cur) self.inspect_requested = self.visibleIndexToRaw(cur);
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: ResultDiffView, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.visibleCount();
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const add_st = self.added_success_style.over(self.style);
        const chg_st = self.changed_warning_style.over(self.style);
        const del_st = self.deleted_danger_style.over(self.style);
        const pk_st = self.pk_info_style.over(self.style);
        const deltas = self.deltaCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} deltas / {d} shown",
                .{ deltas, n },
                if (deltas > 0) chg_st else add_st,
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
            const vis_idx = top + r;
            const raw_idx = self.visibleIndexToRaw(vis_idx) orelse break;
            const rd = self.rows_diff[raw_idx];
            const is_sel = (vis_idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const k_st = switch (rd.diff_kind) {
                .unchanged => meta,
                .modified => chg_st,
                .inserted => add_st,
                .deleted => del_st,
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            switch (rd.diff_kind) {
                .unchanged => {
                    rem = rows.rightFmt(rem, 8, " {s}", .{rd.right_value}, meta, buf);
                },
                .modified => {
                    rem = rows.rightFmt(rem, 8, " {s}->{s}", .{ rd.left_value, rd.right_value }, chg_st, buf);
                },
                .inserted => {
                    rem = rows.rightFmt(rem, 8, " +{s}", .{rd.right_value}, add_st, buf);
                },
                .deleted => {
                    rem = rows.rightFmt(rem, 8, " -{s}", .{rd.left_value}, del_st, buf);
                },
            }

            rem = rows.left(rem, kindBadge(rd.diff_kind), k_st, buf);
            rem = rows.left(rem, " ", self.style, buf);

            if (self.show_column) {
                rem = rows.rightFmt(rem, 6, " .{s}", .{rd.column_name}, pk_st, buf);
            }

            rows.cut(
                rem,
                rd.pk_key,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "result diff view filters unchanged rows and inspects primary key delta" {
    var rdv: ResultDiffView = .{
        .rows_diff = &.{
            .{ .pk_key = "dish_id=104", .column_name = "price_eur", .left_value = "28.00", .right_value = "31.50", .diff_kind = .modified },
            .{ .pk_key = "dish_id=108", .column_name = "price_eur", .left_value = "19.00", .right_value = "19.00", .diff_kind = .unchanged },
            .{ .pk_key = "dish_id=112", .column_name = "row", .right_value = "tarte_tatin", .diff_kind = .inserted },
        },
    };
    try testing.expectEqual(@as(usize, 2), rdv.deltaCount());
    try testing.expectEqual(@as(usize, 3), rdv.visibleCount());
    try testing.expect(rdv.handleKey(.{ .code = .{ .char = 'u' } }));
    try testing.expect(!rdv.show_unchanged);
    try testing.expectEqual(@as(usize, 2), rdv.visibleCount());
    try testing.expect(rdv.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), rdv.selected);
    try testing.expect(rdv.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 2), rdv.takeInspect());
    try testing.expect(rdv.handleKey(.{ .code = .{ .char = 'c' } }));
    try testing.expect(!rdv.show_column);
    try testing.expect(rdv.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), rdv.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    rdv.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, rdv, "");
    try expectRender(testing.allocator, 1, 1, ResultDiffView{}, "N");
}

//! `JoinBuilder`: visual SQL table-join list pairing left/right keys, join type
//! (`INNER`/`LEFT`/`RIGHT`/`FULL`/`CROSS`), and cardinality/fan-out hint.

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

pub const SqlJoinKind = enum {
    inner,
    left_outer,
    right_outer,
    full_outer,
    cross,
};

pub const JoinClauseRow = struct {
    target_table: []const u8,
    on_predicate: []const u8,
    join_kind: SqlJoinKind = .inner,
    cardinality_hint: []const u8 = "N:1",
    fanout_risk: bool = false,
};

pub const JoinBuilder = struct {
    base_table: []const u8 = "FROM orders o",
    joins: []const JoinClauseRow = &.{},
    selected: usize = 0,
    edit_requested: ?usize = null,
    show_cardinality: bool = true,
    show_predicates: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No SQL join clauses configured",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    safe_success_style: Style = Style.default.withFg(.green),
    fanout_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    join_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    key_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn joinKeyword(k: SqlJoinKind) []const u8 {
        return switch (k) {
            .inner => "INNER",
            .left_outer => "LEFT ",
            .right_outer => "RIGHT",
            .full_outer => "FULL ",
            .cross => "CROSS",
        };
    }

    pub fn fanoutRiskCount(self: JoinBuilder) usize {
        var count: usize = 0;
        for (self.joins) |jc| {
            if (jc.fanout_risk or jc.join_kind == .cross) count += 1;
        }
        return count;
    }

    pub fn takeEdit(self: *JoinBuilder) ?usize {
        const req = self.edit_requested;
        self.edit_requested = null;
        return req;
    }

    pub fn handleKey(self: *JoinBuilder, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('c', .{})) {
            self.show_cardinality = !self.show_cardinality;
            return true;
        }
        if (key.matches('p', .{})) {
            self.show_predicates = !self.show_predicates;
            return true;
        }
        const n = self.joins.len;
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
            self.edit_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *JoinBuilder, event: MouseEvent, area: Rect) bool {
        const n = self.joins.len;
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
            if (next == cur) self.edit_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: JoinBuilder, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.joins.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const ok_st = self.safe_success_style.over(self.style);
        const warn_st = self.fanout_warning_style.over(self.style);
        const jn_st = self.join_accent_style.over(self.style);
        const key_st = self.key_info_style.over(self.style);
        const risks = self.fanoutRiskCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} joins | {d} fanout",
                .{ n, risks },
                if (risks > 0) warn_st else ok_st,
                buf,
            );
            rows.cut(hdr, self.base_table, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const jc = self.joins[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const risky = jc.fanout_risk or jc.join_kind == .cross;
            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);

            if (self.show_cardinality) {
                rem = rows.rightFmt(
                    rem,
                    6,
                    " [{s}{s}]",
                    .{ jc.cardinality_hint, if (risky) "!" else "" },
                    if (risky) warn_st else ok_st,
                    buf,
                );
            }
            if (self.show_predicates and jc.on_predicate.len > 0) {
                rem = rows.rightFmt(rem, 8, " ON {s}", .{jc.on_predicate}, key_st, buf);
            }

            rem = rows.left(rem, joinKeyword(jc.join_kind), jn_st, buf);
            rem = rows.left(rem, " ", self.style, buf);

            rows.cut(
                rem,
                jc.target_table,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "join builder counts fanout risks and toggles cardinality and predicates" {
    var jb: JoinBuilder = .{
        .joins = &.{
            .{ .target_table = "tables t", .on_predicate = "o.table_id=t.id", .join_kind = .inner, .cardinality_hint = "N:1" },
            .{ .target_table = "order_lines l", .on_predicate = "o.id=l.order_id", .join_kind = .left_outer, .cardinality_hint = "1:N", .fanout_risk = true },
        },
    };
    try testing.expectEqual(@as(usize, 1), jb.fanoutRiskCount());
    try testing.expect(jb.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), jb.selected);
    try testing.expect(jb.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), jb.takeEdit());
    try testing.expect(jb.handleKey(.{ .code = .{ .char = 'c' } }));
    try testing.expect(!jb.show_cardinality);
    try testing.expect(jb.handleKey(.{ .code = .{ .char = 'p' } }));
    try testing.expect(!jb.show_predicates);
    try testing.expect(jb.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), jb.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    jb.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, jb, "");
    try expectRender(testing.allocator, 1, 1, JoinBuilder{}, "N");
}

//! `ConstraintList`: primary, foreign, unique, and `CHECK` constraints table
//! with `VALID`/`NOT VALID` state, referenced target, and `ON DELETE` action.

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

pub const DbConstraintKind = enum {
    primary_key,
    foreign_key,
    unique_key,
    check_expr,
};

pub const TableConstraintRow = struct {
    constraint_name: []const u8,
    kind: DbConstraintKind = .foreign_key,
    definition_summary: []const u8,
    on_delete_rule: []const u8 = "",
    validated: bool = true,
};

pub const ConstraintList = struct {
    table_title: []const u8 = "Constraints: public.order_lines",
    constraints: []const TableConstraintRow = &.{},
    selected: usize = 0,
    validate_requested: ?usize = null,
    show_on_delete: bool = true,
    show_validation: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No table constraints defined",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    valid_success_style: Style = Style.default.withFg(.green),
    not_valid_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    kind_info_style: Style = Style.default.withFg(.cyan).withBold(),
    cascade_danger_style: Style = Style.default.withFg(.red),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn kindTag(k: DbConstraintKind) []const u8 {
        return switch (k) {
            .primary_key => "[PK]  ",
            .foreign_key => "[FK]  ",
            .unique_key => "[UQ]  ",
            .check_expr => "[CHK] ",
        };
    }

    pub fn unvalidatedCount(self: ConstraintList) usize {
        var count: usize = 0;
        for (self.constraints) |cn| {
            if (!cn.validated) count += 1;
        }
        return count;
    }

    pub fn takeValidate(self: *ConstraintList) ?usize {
        const v = self.validate_requested;
        self.validate_requested = null;
        return v;
    }

    pub fn handleKey(self: *ConstraintList, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('d', .{})) {
            self.show_on_delete = !self.show_on_delete;
            return true;
        }
        if (key.matches('v', .{})) {
            self.show_validation = !self.show_validation;
            return true;
        }
        const n = self.constraints.len;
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
            self.validate_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *ConstraintList, event: MouseEvent, area: Rect) bool {
        const n = self.constraints.len;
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
            if (next == cur) self.validate_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: ConstraintList, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.constraints.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const val_st = self.valid_success_style.over(self.style);
        const nvl_st = self.not_valid_warning_style.over(self.style);
        const knd_st = self.kind_info_style.over(self.style);
        const cas_st = self.cascade_danger_style.over(self.style);
        const unval = self.unvalidatedCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} total · {d} not-valid",
                .{ n, unval },
                if (unval > 0) nvl_st else val_st,
                buf,
            );
            rows.cut(hdr, self.table_title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const cn = self.constraints[idx];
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
            if (self.show_validation) {
                rem = rows.right(
                    rem,
                    if (cn.validated) " [✓VAL]" else " [!NVAL]",
                    6,
                    if (cn.validated) val_st else nvl_st,
                    buf,
                );
            }
            if (self.show_on_delete and cn.on_delete_rule.len > 0) {
                const is_cas = std.mem.eql(u8, cn.on_delete_rule, "CASCADE");
                rem = rows.rightFmt(rem, 6, " del:{s}", .{cn.on_delete_rule}, if (is_cas) cas_st else meta, buf);
            }

            rem = rows.left(rem, kindTag(cn.kind), knd_st, buf);
            var cbuf: [56]u8 = undefined;
            const ctxt = std.fmt.bufPrint(&cbuf, "{s} ({s})", .{ cn.constraint_name, cn.definition_summary }) catch cn.constraint_name;
            rows.cut(
                rem,
                ctxt,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "constraint list counts unvalidated constraints and requests validate" {
    var cl: ConstraintList = .{
        .constraints = &.{
            .{ .constraint_name = "order_lines_pkey", .kind = .primary_key, .definition_summary = "id", .validated = true },
            .{ .constraint_name = "fk_menu_dish", .kind = .foreign_key, .definition_summary = "dish_id▸dishes", .on_delete_rule = "RESTRICT", .validated = false },
        },
    };
    try testing.expectEqual(@as(usize, 1), cl.unvalidatedCount());
    try testing.expect(cl.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), cl.selected);
    try testing.expect(cl.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), cl.takeValidate());
    try testing.expect(cl.handleKey(.{ .code = .{ .char = 'd' } }));
    try testing.expect(!cl.show_on_delete);
    try testing.expect(cl.handleKey(.{ .code = .{ .char = 'v' } }));
    try testing.expect(!cl.show_validation);
    try testing.expect(cl.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), cl.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    cl.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, cl, "");
    try expectRender(testing.allocator, 1, 1, ConstraintList{}, "N");
}

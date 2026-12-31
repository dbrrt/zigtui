//! `QueryParamsBar`: typed SQL bind-parameter editor (`$1`, `:start_date`,
//! `:tenant_id`) with active profile selector, type tags, and `NULL` toggle.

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

pub const SqlParamType = enum {
    text,
    integer,
    date_time,
    uuid,
    boolean,
};

pub const SqlBindParamRow = struct {
    placeholder: []const u8,
    param_type: SqlParamType = .text,
    value_repr: []const u8,
    is_null: bool = false,
};

pub const QueryParamsBar = struct {
    profile_name: []const u8 = "Bind Params [profile: dinner-rush]",
    params: []const SqlBindParamRow = &.{},
    selected: usize = 0,
    edit_requested: ?usize = null,
    show_types: bool = true,
    show_quotes: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No SQL bind parameters in query",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    bound_success_style: Style = Style.default.withFg(.green),
    null_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    type_info_style: Style = Style.default.withFg(.cyan),
    key_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn typeTag(t: SqlParamType) []const u8 {
        return switch (t) {
            .text => "::text",
            .integer => "::int8",
            .date_time => "::timestamptz",
            .uuid => "::uuid",
            .boolean => "::bool",
        };
    }

    pub fn nullParamCount(self: QueryParamsBar) usize {
        var count: usize = 0;
        for (self.params) |pm| {
            if (pm.is_null) count += 1;
        }
        return count;
    }

    pub fn takeEdit(self: *QueryParamsBar) ?usize {
        const e = self.edit_requested;
        self.edit_requested = null;
        return e;
    }

    pub fn handleKey(self: *QueryParamsBar, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('t', .{})) {
            self.show_types = !self.show_types;
            return true;
        }
        if (key.matches('q', .{})) {
            self.show_quotes = !self.show_quotes;
            return true;
        }
        const n = self.params.len;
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

    pub fn handleMouse(self: *QueryParamsBar, event: MouseEvent, area: Rect) bool {
        const n = self.params.len;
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

    pub fn render(self: QueryParamsBar, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.params.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const bnd_st = self.bound_success_style.over(self.style);
        const nul_st = self.null_warning_style.over(self.style);
        const typ_st = self.type_info_style.over(self.style);
        const key_st = self.key_accent_style.over(self.style);
        const nulls = self.nullParamCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} bound · {d} NULL",
                .{ n, nulls },
                if (nulls > 0) nul_st else bnd_st,
                buf,
            );
            rows.cut(hdr, self.profile_name, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const pm = self.params[idx];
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
            if (self.show_types) {
                rem = rows.rightFmt(rem, 6, " {s}", .{typeTag(pm.param_type)}, typ_st, buf);
            }

            var kbuf: [32]u8 = undefined;
            const ktxt = std.fmt.bufPrint(&kbuf, "{s} = ", .{pm.placeholder}) catch pm.placeholder;
            rem = rows.left(rem, ktxt, key_st, buf);

            var vbuf: [56]u8 = undefined;
            const vtxt = if (pm.is_null)
                "NULL"
            else if (self.show_quotes)
                std.fmt.bufPrint(&vbuf, "'{s}'", .{pm.value_repr}) catch pm.value_repr
            else
                pm.value_repr;

            rows.cut(
                rem,
                vtxt,
                if (is_sel)
                    self.selected_style.over(self.style)
                else if (pm.is_null)
                    nul_st
                else
                    self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "query params bar counts null parameters and toggles types and quotes" {
    var qp: QueryParamsBar = .{
        .params = &.{
            .{ .placeholder = ":service_date", .param_type = .date_time, .value_repr = "2026-04-20T19:00Z" },
            .{ .placeholder = ":coupon_code", .param_type = .text, .value_repr = "", .is_null = true },
        },
    };
    try testing.expectEqual(@as(usize, 1), qp.nullParamCount());
    try testing.expect(qp.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), qp.selected);
    try testing.expect(qp.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), qp.takeEdit());
    try testing.expect(qp.handleKey(.{ .code = .{ .char = 't' } }));
    try testing.expect(!qp.show_types);
    try testing.expect(qp.handleKey(.{ .code = .{ .char = 'q' } }));
    try testing.expect(!qp.show_quotes);
    try testing.expect(qp.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), qp.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    qp.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, qp, "");
    try expectRender(testing.allocator, 1, 1, QueryParamsBar{}, "N");
}

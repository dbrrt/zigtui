//! `OpenapiExplorer`: OpenAPI 3.1 path-and-operation browser showing HTTP verb,
//! route template, parameter schema summary, OAuth scope, and try-it trigger.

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

pub const HttpVerbKind = enum {
    get,
    post,
    patch,
    delete,
};

pub const OpenapiEndpointRow = struct {
    verb: HttpVerbKind = .get,
    route_path: []const u8,
    params_summary: []const u8 = "",
    auth_scope: []const u8 = "public",
    deprecated: bool = false,
};

pub const OpenapiExplorer = struct {
    spec_title: []const u8 = "OpenAPI 3.1: Bistro POS v2.4",
    endpoints: []const OpenapiEndpointRow = &.{},
    selected: usize = 0,
    try_requested: ?usize = null,
    show_scopes: bool = true,
    show_params: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No OpenAPI operations loaded",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    get_info_style: Style = Style.default.withFg(.cyan).withBold(),
    post_success_style: Style = Style.default.withFg(.green).withBold(),
    patch_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    delete_danger_style: Style = Style.default.withFg(.red).withBold(),
    scope_accent_style: Style = Style.default.withFg(.magenta),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn verbTag(v: HttpVerbKind) []const u8 {
        return switch (v) {
            .get => "GET   ",
            .post => "POST  ",
            .patch => "PATCH ",
            .delete => "DELETE",
        };
    }

    pub fn deprecatedCount(self: OpenapiExplorer) usize {
        var count: usize = 0;
        for (self.endpoints) |ep| {
            if (ep.deprecated) count += 1;
        }
        return count;
    }

    pub fn takeTryRequest(self: *OpenapiExplorer) ?usize {
        const req = self.try_requested;
        self.try_requested = null;
        return req;
    }

    pub fn handleKey(self: *OpenapiExplorer, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('a', .{})) {
            self.show_scopes = !self.show_scopes;
            return true;
        }
        if (key.matches('p', .{})) {
            self.show_params = !self.show_params;
            return true;
        }
        const n = self.endpoints.len;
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
        if (key.is(.enter) or key.matches('t', .{})) {
            self.try_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *OpenapiExplorer, event: MouseEvent, area: Rect) bool {
        const n = self.endpoints.len;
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
            if (next == cur) self.try_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: OpenapiExplorer, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.endpoints.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const get_st = self.get_info_style.over(self.style);
        const pst_st = self.post_success_style.over(self.style);
        const pch_st = self.patch_warning_style.over(self.style);
        const del_st = self.delete_danger_style.over(self.style);
        const scp_st = self.scope_accent_style.over(self.style);
        const dep_cnt = self.deprecatedCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} ops | {d} depr",
                .{ n, dep_cnt },
                if (dep_cnt > 0) pch_st else pst_st,
                buf,
            );
            rows.cut(hdr, self.spec_title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const ep = self.endpoints[idx];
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
            if (self.show_scopes and ep.auth_scope.len > 0) {
                rem = rows.rightFmt(rem, 6, " [{s}]", .{ep.auth_scope}, scp_st, buf);
            }
            if (self.show_params and ep.params_summary.len > 0) {
                rem = rows.rightFmt(rem, 6, " ({s})", .{ep.params_summary}, meta, buf);
            }

            const v_st = switch (ep.verb) {
                .get => get_st,
                .post => pst_st,
                .patch => pch_st,
                .delete => del_st,
            };
            rem = rows.left(rem, verbTag(ep.verb), v_st, buf);
            rem = rows.left(rem, if (ep.deprecated) " ~" else " ", if (ep.deprecated) pch_st else self.style, buf);

            rows.cut(
                rem,
                ep.route_path,
                if (is_sel)
                    self.selected_style.over(self.style)
                else if (ep.deprecated)
                    meta
                else
                    self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "openapi explorer counts deprecated operations and toggles scopes and params" {
    var oa: OpenapiExplorer = .{
        .endpoints = &.{
            .{ .verb = .get, .route_path = "/v2/menus/{date}", .params_summary = "date,locale", .auth_scope = "menu:read" },
            .{ .verb = .delete, .route_path = "/v1/tabs/{id}", .params_summary = "id", .auth_scope = "pos:void", .deprecated = true },
        },
    };
    try testing.expectEqual(@as(usize, 1), oa.deprecatedCount());
    try testing.expect(oa.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), oa.selected);
    try testing.expect(oa.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), oa.takeTryRequest());
    try testing.expect(oa.handleKey(.{ .code = .{ .char = 'a' } }));
    try testing.expect(!oa.show_scopes);
    try testing.expect(oa.handleKey(.{ .code = .{ .char = 'p' } }));
    try testing.expect(!oa.show_params);
    try testing.expect(oa.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), oa.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    oa.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, oa, "");
    try expectRender(testing.allocator, 1, 1, OpenapiExplorer{}, "N");
}

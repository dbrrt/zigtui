//! `DriftReportList`: out-of-band cloud resource mutations table diffing
//! declared IaC attributes against live provider state.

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

pub const DriftKind = enum {
    modified,
    deleted_live,
    unmanaged,
};

pub const ResourceDriftRow = struct {
    resource_addr: []const u8,
    attribute_name: []const u8,
    declared_val: []const u8,
    live_val: []const u8,
    kind: DriftKind = .modified,
};

pub const DriftReportList = struct {
    report_title: []const u8 = "IaC Drift Report",
    drifts: []const ResourceDriftRow = &.{},
    selected: usize = 0,
    reconcile_requested: ?usize = null,
    show_attributes: bool = true,
    show_deltas: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No cloud state drift detected",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    clean_success_style: Style = Style.default.withFg(.green),
    mod_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    deleted_danger_style: Style = Style.default.withFg(.red).withBold(),
    addr_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn destructiveDriftCount(self: DriftReportList) usize {
        var count: usize = 0;
        for (self.drifts) |dr| {
            if (dr.kind == .deleted_live) count += 1;
        }
        return count;
    }

    pub fn takeReconcile(self: *DriftReportList) ?usize {
        const r = self.reconcile_requested;
        self.reconcile_requested = null;
        return r;
    }

    pub fn handleKey(self: *DriftReportList, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('a', .{})) {
            self.show_attributes = !self.show_attributes;
            return true;
        }
        if (key.matches('d', .{})) {
            self.show_deltas = !self.show_deltas;
            return true;
        }
        const n = self.drifts.len;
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
            self.reconcile_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *DriftReportList, event: MouseEvent, area: Rect) bool {
        const n = self.drifts.len;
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
            if (next == cur) self.reconcile_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: DriftReportList, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.drifts.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const mod_st = self.mod_warning_style.over(self.style);
        const del_st = self.deleted_danger_style.over(self.style);
        const adr_st = self.addr_info_style.over(self.style);
        const missing = self.destructiveDriftCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} drifted · {d} missing",
                .{ n, missing },
                if (missing > 0) del_st else mod_st,
                buf,
            );
            rows.cut(hdr, self.report_title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const dr = self.drifts[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const k_st = switch (dr.kind) {
                .modified => mod_st,
                .deleted_live => del_st,
                .unmanaged => adr_st,
            };
            const k_tag = switch (dr.kind) {
                .modified => "[~MOD] ",
                .deleted_live => "[✕DEL] ",
                .unmanaged => "[+NEW] ",
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (self.show_deltas) {
                rem = rows.rightFmt(rem, 6, " {s}▸{s}", .{ dr.declared_val, dr.live_val }, k_st, buf);
            }
            if (self.show_attributes) {
                rem = rows.rightFmt(rem, 6, " .{s}", .{dr.attribute_name}, meta, buf);
            }

            rem = rows.left(rem, k_tag, k_st, buf);
            rows.cut(
                rem,
                dr.resource_addr,
                if (is_sel) self.selected_style.over(self.style) else adr_st,
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "drift report list counts missing live resources and requests reconcile" {
    var dr: DriftReportList = .{
        .drifts = &.{
            .{ .resource_addr = "aws_sg.kitchen_ingress", .attribute_name = "cidr", .declared_val = "10.0/16", .live_val = "0.0/0", .kind = .modified },
            .{ .resource_addr = "aws_s3.recipe_backups", .attribute_name = "bucket", .declared_val = "present", .live_val = "absent", .kind = .deleted_live },
        },
    };
    try testing.expectEqual(@as(usize, 1), dr.destructiveDriftCount());
    try testing.expect(dr.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), dr.selected);
    try testing.expect(dr.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), dr.takeReconcile());
    try testing.expect(dr.handleKey(.{ .code = .{ .char = 'a' } }));
    try testing.expect(!dr.show_attributes);
    try testing.expect(dr.handleKey(.{ .code = .{ .char = 'd' } }));
    try testing.expect(!dr.show_deltas);
    try testing.expect(dr.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), dr.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    dr.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, dr, "");
    try expectRender(testing.allocator, 1, 1, DriftReportList{}, "N");
}

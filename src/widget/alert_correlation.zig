//! `AlertCorrelation`: grouped alert-storm cluster linking downstream symptom
//! alerts to a shared upstream deploy or infrastructure root cause.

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

pub const CorrelatedAlertRole = enum {
    root_cause,
    symptom,
    suppressed,
};

pub const CorrelatedAlertRow = struct {
    alert_name: []const u8,
    service: []const u8,
    confidence_pct: u8 = 90,
    firing_count: u16 = 1,
    role: CorrelatedAlertRole = .symptom,
};

pub const AlertCorrelation = struct {
    storm_title: []const u8 = "Alert Storm Cluster",
    upstream_cause: []const u8 = "deploy/order-api@v2.9",
    alerts: []const CorrelatedAlertRow = &.{},
    selected: usize = 0,
    inspect_requested: ?usize = null,
    show_confidence: bool = true,
    show_upstream_cause: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No correlated alerts",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    suppressed_success_style: Style = Style.default.withFg(.green),
    symptom_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    root_danger_style: Style = Style.default.withFg(.red).withBold(),
    cause_info_style: Style = Style.default.withFg(.cyan),
    gutter_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn rolePrefix(r: CorrelatedAlertRole) []const u8 {
        return switch (r) {
            .root_cause => "[★ROOT] ",
            .symptom => "└─[SYM] ",
            .suppressed => "└─[~MT] ",
        };
    }

    pub fn totalFirings(self: AlertCorrelation) u64 {
        var sum: u64 = 0;
        for (self.alerts) |al| sum +|= al.firing_count;
        return sum;
    }

    pub fn takeInspect(self: *AlertCorrelation) ?usize {
        const i = self.inspect_requested;
        self.inspect_requested = null;
        return i;
    }

    pub fn handleKey(self: *AlertCorrelation, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('c', .{})) {
            self.show_confidence = !self.show_confidence;
            return true;
        }
        if (key.matches('u', .{})) {
            self.show_upstream_cause = !self.show_upstream_cause;
            return true;
        }
        const n = self.alerts.len;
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
            self.inspect_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *AlertCorrelation, event: MouseEvent, area: Rect) bool {
        const n = self.alerts.len;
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
            if (next == cur) self.inspect_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: AlertCorrelation, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.alerts.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const sup_st = self.suppressed_success_style.over(self.style);
        const sym_st = self.symptom_warning_style.over(self.style);
        const rot_st = self.root_danger_style.over(self.style);
        const cau_st = self.cause_info_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(hdr, 6, " {d}x->{d}", .{ self.totalFirings(), n }, rot_st, buf);
            if (self.show_upstream_cause and self.upstream_cause.len > 0) {
                hdr = rows.rightFmt(hdr, 6, " [{s}]", .{self.upstream_cause}, cau_st, buf);
            }
            rows.cut(hdr, self.storm_title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const al = self.alerts[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const r_st = switch (al.role) {
                .root_cause => rot_st,
                .symptom => sym_st,
                .suppressed => sup_st,
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (self.show_confidence) {
                rem = rows.rightFmt(rem, 6, " {d:>2}%", .{@min(al.confidence_pct, 100)}, cau_st, buf);
            }
            rem = rows.rightFmt(rem, 6, " x{d}", .{al.firing_count}, r_st, buf);
            rem = rows.rightFmt(rem, 6, " ({s})", .{al.service}, meta, buf);

            rem = rows.left(rem, rolePrefix(al.role), r_st, buf);
            rows.cut(
                rem,
                al.alert_name,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "alert correlation sums firing storm alerts and toggles confidence and cause" {
    var ac: AlertCorrelation = .{
        .storm_title = "Storm #41",
        .upstream_cause = "pg-pantry:conn_max",
        .alerts = &.{
            .{ .alert_name = "PgPoolExhausted", .service = "pg-pantry", .confidence_pct = 98, .firing_count = 4, .role = .root_cause },
            .{ .alert_name = "Checkout5xxHigh", .service = "order-api", .confidence_pct = 91, .firing_count = 19, .role = .symptom },
        },
    };
    try testing.expectEqual(@as(u64, 23), ac.totalFirings());
    try testing.expect(ac.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), ac.selected);
    try testing.expect(ac.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), ac.takeInspect());
    try testing.expect(ac.handleKey(.{ .code = .{ .char = 'c' } }));
    try testing.expect(!ac.show_confidence);
    try testing.expect(ac.handleKey(.{ .code = .{ .char = 'u' } }));
    try testing.expect(!ac.show_upstream_cause);
    try testing.expect(ac.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), ac.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    ac.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, ac, "");
    try expectRender(testing.allocator, 1, 1, AlertCorrelation{}, "N");
}

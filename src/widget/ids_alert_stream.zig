//! `IdsAlertStream`: Suricata/Zeek-style network intrusion alerts showing
//! severity tier, 5-tuple flow summary, signature category, and PCAP jump action.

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

pub const IdsSeverity = enum {
    critical_p1,
    medium_p2,
    notice_p3,
};

pub const IdsAlertRow = struct {
    severity: IdsSeverity = .medium_p2,
    signature_title: []const u8,
    flow_tuple: []const u8,
    category_tag: []const u8 = "ET-EXPLOIT",
    pcap_offset_kb: u32 = 0,
};

pub const IdsAlertStream = struct {
    sensor_title: []const u8 = "IDS Sensor: tap0 (Suricata 7)",
    alerts: []const IdsAlertRow = &.{},
    selected: usize = 0,
    pcap_jump_requested: ?usize = null,
    show_flows: bool = true,
    show_categories: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No IDS signature alerts",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    p1_danger_style: Style = Style.default.withFg(.red).withBold(),
    p2_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    p3_info_style: Style = Style.default.withFg(.cyan),
    quiet_success_style: Style = Style.default.withFg(.green),
    cat_accent_style: Style = Style.default.withFg(.magenta),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn severityBadge(sev: IdsSeverity) []const u8 {
        return switch (sev) {
            .critical_p1 => "✕P1 ",
            .medium_p2 => "~P2 ",
            .notice_p3 => "•P3 ",
        };
    }

    pub fn criticalCount(self: IdsAlertStream) usize {
        var count: usize = 0;
        for (self.alerts) |al| {
            if (al.severity == .critical_p1) count += 1;
        }
        return count;
    }

    pub fn takePcapJump(self: *IdsAlertStream) ?usize {
        const req = self.pcap_jump_requested;
        self.pcap_jump_requested = null;
        return req;
    }

    pub fn handleKey(self: *IdsAlertStream, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('f', .{})) {
            self.show_flows = !self.show_flows;
            return true;
        }
        if (key.matches('c', .{})) {
            self.show_categories = !self.show_categories;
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
        if (key.is(.enter) or key.matches('p', .{})) {
            self.pcap_jump_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *IdsAlertStream, event: MouseEvent, area: Rect) bool {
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
            if (next == cur) self.pcap_jump_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: IdsAlertStream, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.alerts.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const p1_st = self.p1_danger_style.over(self.style);
        const p2_st = self.p2_warning_style.over(self.style);
        const p3_st = self.p3_info_style.over(self.style);
        const ok_st = self.quiet_success_style.over(self.style);
        const cat_st = self.cat_accent_style.over(self.style);
        const crits = self.criticalCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} alerts | {d} P1",
                .{ n, crits },
                if (crits > 0) p1_st else ok_st,
                buf,
            );
            rows.cut(hdr, self.sensor_title, self.header_style.over(self.style), buf);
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

            const sev_st = switch (al.severity) {
                .critical_p1 => p1_st,
                .medium_p2 => p2_st,
                .notice_p3 => p3_st,
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (self.show_flows and al.flow_tuple.len > 0) {
                rem = rows.rightFmt(rem, 6, " {s}", .{al.flow_tuple}, meta, buf);
            }
            if (self.show_categories and al.category_tag.len > 0) {
                rem = rows.rightFmt(rem, 6, " [{s}]", .{al.category_tag}, cat_st, buf);
            }

            rem = rows.left(rem, severityBadge(al.severity), sev_st, buf);
            rows.cut(
                rem,
                al.signature_title,
                if (is_sel)
                    self.selected_style.over(self.style)
                else if (al.severity == .critical_p1)
                    p1_st
                else
                    self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "ids alert stream counts p1 alerts and toggles flows and categories" {
    var ids: IdsAlertStream = .{
        .alerts = &.{
            .{ .severity = .critical_p1, .signature_title = "SSH Brute Burst", .flow_tuple = "185.220.101.4->:22", .category_tag = "AUTH", .pcap_offset_kb = 128 },
            .{ .severity = .notice_p3, .signature_title = "TLS 1.1 ClientHello", .flow_tuple = "10.44.2.9->:443", .category_tag = "POLICY", .pcap_offset_kb = 256 },
        },
    };
    try testing.expectEqual(@as(usize, 1), ids.criticalCount());
    try testing.expect(ids.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), ids.selected);
    try testing.expect(ids.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), ids.takePcapJump());
    try testing.expect(ids.handleKey(.{ .code = .{ .char = 'f' } }));
    try testing.expect(!ids.show_flows);
    try testing.expect(ids.handleKey(.{ .code = .{ .char = 'c' } }));
    try testing.expect(!ids.show_categories);
    try testing.expect(ids.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), ids.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    ids.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, ids, "");
    try expectRender(testing.allocator, 1, 1, IdsAlertStream{}, "N");
}

//! `TriggerList`: table triggers and stored routines table displaying timing
//! (`BEFORE` / `AFTER` / `INSTEAD OF`), firing events, enabled state, and body.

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

pub const TriggerTiming = enum {
    before,
    after,
    instead_of,
};

pub const TableTriggerRow = struct {
    trigger_name: []const u8,
    timing: TriggerTiming = .before,
    events_spec: []const u8 = "INS|UPD",
    function_call: []const u8,
    enabled: bool = true,
};

pub const TriggerList = struct {
    table_title: []const u8 = "Triggers: public.orders",
    triggers: []const TableTriggerRow = &.{},
    selected: usize = 0,
    toggle_requested: ?usize = null,
    show_events: bool = true,
    show_bodies: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No triggers attached to table",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    enabled_success_style: Style = Style.default.withFg(.green),
    disabled_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    timing_info_style: Style = Style.default.withFg(.cyan).withBold(),
    event_accent_style: Style = Style.default.withFg(.magenta),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn timingTag(t: TriggerTiming) []const u8 {
        return switch (t) {
            .before => "BEFORE ",
            .after => "AFTER  ",
            .instead_of => "INSTOF ",
        };
    }

    pub fn disabledCount(self: TriggerList) usize {
        var count: usize = 0;
        for (self.triggers) |tr| {
            if (!tr.enabled) count += 1;
        }
        return count;
    }

    pub fn takeToggle(self: *TriggerList) ?usize {
        const t = self.toggle_requested;
        self.toggle_requested = null;
        return t;
    }

    pub fn handleKey(self: *TriggerList, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('e', .{})) {
            self.show_events = !self.show_events;
            return true;
        }
        if (key.matches('f', .{})) {
            self.show_bodies = !self.show_bodies;
            return true;
        }
        const n = self.triggers.len;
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
        if (key.is(.enter) or key.matches(' ', .{})) {
            self.toggle_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *TriggerList, event: MouseEvent, area: Rect) bool {
        const n = self.triggers.len;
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
            if (next == cur) self.toggle_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: TriggerList, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.triggers.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const ena_st = self.enabled_success_style.over(self.style);
        const dis_st = self.disabled_warning_style.over(self.style);
        const tim_st = self.timing_info_style.over(self.style);
        const evt_st = self.event_accent_style.over(self.style);
        const dis_cnt = self.disabledCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} triggers · {d} off",
                .{ n, dis_cnt },
                if (dis_cnt > 0) dis_st else ena_st,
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
            const tr = self.triggers[idx];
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
            if (self.show_bodies) {
                rem = rows.rightFmt(rem, 6, " ▸{s}", .{tr.function_call}, meta, buf);
            }
            if (self.show_events) {
                rem = rows.rightFmt(rem, 6, " [{s}]", .{tr.events_spec}, evt_st, buf);
            }

            rem = rows.left(
                rem,
                if (tr.enabled) "[✓ON]  " else "[~OFF] ",
                if (tr.enabled) ena_st else dis_st,
                buf,
            );
            rem = rows.left(rem, timingTag(tr.timing), tim_st, buf);
            rows.cut(
                rem,
                tr.trigger_name,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "trigger list counts disabled triggers and requests toggle" {
    var tl: TriggerList = .{
        .triggers = &.{
            .{ .trigger_name = "trg_touch_updated_at", .timing = .before, .events_spec = "UPD", .function_call = "set_updated_at()", .enabled = true },
            .{ .trigger_name = "trg_emit_kds_event", .timing = .after, .events_spec = "INS", .function_call = "notify_kds()", .enabled = false },
        },
    };
    try testing.expectEqual(@as(usize, 1), tl.disabledCount());
    try testing.expect(tl.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), tl.selected);
    try testing.expect(tl.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), tl.takeToggle());
    try testing.expect(tl.handleKey(.{ .code = .{ .char = 'e' } }));
    try testing.expect(!tl.show_events);
    try testing.expect(tl.handleKey(.{ .code = .{ .char = 'f' } }));
    try testing.expect(!tl.show_bodies);
    try testing.expect(tl.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), tl.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    tl.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, tl, "");
    try expectRender(testing.allocator, 1, 1, TriggerList{}, "N");
}

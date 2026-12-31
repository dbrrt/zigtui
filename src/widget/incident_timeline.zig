//! `IncidentTimeline`: multi-source war-room timeline interleaving alerts,
//! deployments, chat pins, public status updates, and mitigations.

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

pub const WarRoomEventSource = enum {
    alert,
    deploy,
    chat_pin,
    status_page,
    mitigation,
};

pub const WarRoomEventRow = struct {
    timestamp: []const u8,
    source: WarRoomEventSource = .alert,
    actor: []const u8 = "pager",
    summary: []const u8,
};

pub const IncidentTimeline = struct {
    incident_title: []const u8 = "INC-402 War-Room Timeline",
    events: []const WarRoomEventRow = &.{},
    selected: usize = 0,
    pin_requested: ?usize = null,
    show_timestamps: bool = true,
    show_actors: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No incident events recorded",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    mitigation_success_style: Style = Style.default.withFg(.green).withBold(),
    deploy_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    alert_danger_style: Style = Style.default.withFg(.red).withBold(),
    comms_info_style: Style = Style.default.withFg(.cyan),
    gutter_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn sourceBadge(s: WarRoomEventSource) []const u8 {
        return switch (s) {
            .alert => "[!ALRT] ",
            .deploy => "[▲DPLY] ",
            .chat_pin => "[★CHAT] ",
            .status_page => "[~STAT] ",
            .mitigation => "[✓MITG] ",
        };
    }

    pub fn mitigationCount(self: IncidentTimeline) usize {
        var count: usize = 0;
        for (self.events) |ev| {
            if (ev.source == .mitigation) count += 1;
        }
        return count;
    }

    pub fn takePin(self: *IncidentTimeline) ?usize {
        const p = self.pin_requested;
        self.pin_requested = null;
        return p;
    }

    pub fn handleKey(self: *IncidentTimeline, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('t', .{})) {
            self.show_timestamps = !self.show_timestamps;
            return true;
        }
        if (key.matches('a', .{})) {
            self.show_actors = !self.show_actors;
            return true;
        }
        const n = self.events.len;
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
            self.pin_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *IncidentTimeline, event: MouseEvent, area: Rect) bool {
        const n = self.events.len;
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
            if (next == cur) self.pin_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: IncidentTimeline, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.events.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const mit_st = self.mitigation_success_style.over(self.style);
        const dep_st = self.deploy_warning_style.over(self.style);
        const alr_st = self.alert_danger_style.over(self.style);
        const com_st = self.comms_info_style.over(self.style);
        const gut_st = self.gutter_style.over(self.style);
        const mits = self.mitigationCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} ev · {d} mitg",
                .{ n, mits },
                if (mits > 0) mit_st else alr_st,
                buf,
            );
            rows.cut(hdr, self.incident_title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const ev = self.events[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const s_st = switch (ev.source) {
                .alert => alr_st,
                .deploy => dep_st,
                .chat_pin, .status_page => com_st,
                .mitigation => mit_st,
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (self.show_actors and ev.actor.len > 0) {
                rem = rows.rightFmt(rem, 6, " @{s}", .{ev.actor}, meta, buf);
            }
            if (self.show_timestamps) {
                rem = rows.left(rem, ev.timestamp, gut_st, buf);
                rem = rows.left(rem, " │ ", gut_st, buf);
            }
            rem = rows.left(rem, sourceBadge(ev.source), s_st, buf);
            rows.cut(
                rem,
                ev.summary,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "incident timeline counts mitigations and toggles timestamps and actors" {
    var it: IncidentTimeline = .{
        .incident_title = "INC-88 Dinner Rush",
        .events = &.{
            .{ .timestamp = "19:02", .source = .deploy, .actor = "ci", .summary = "order-api v2.9.0" },
            .{ .timestamp = "19:04", .source = .alert, .actor = "pager", .summary = "5xx > 12% checkout" },
            .{ .timestamp = "19:11", .source = .mitigation, .actor = "chef", .summary = "rolled back v2.8.4" },
        },
    };
    try testing.expectEqual(@as(usize, 1), it.mitigationCount());
    try testing.expect(it.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), it.selected);
    try testing.expect(it.handleKey(.{ .code = .{ .char = 'p' } }));
    try testing.expectEqual(@as(?usize, 1), it.takePin());
    try testing.expect(it.handleKey(.{ .code = .{ .char = 't' } }));
    try testing.expect(!it.show_timestamps);
    try testing.expect(it.handleKey(.{ .code = .{ .char = 'a' } }));
    try testing.expect(!it.show_actors);
    try testing.expect(it.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), it.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    it.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, it, "");
    try expectRender(testing.allocator, 1, 1, IncidentTimeline{}, "N");
}

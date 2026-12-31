//! `ClusterEventStream`: deduplicated orchestrator warning/normal events table
//! with occurrence count, first/last seen window, and object reference.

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

pub const ClusterEventSeverity = enum {
    normal,
    warning,
};

pub const ClusterEventRow = struct {
    reason: []const u8,
    object_ref: []const u8,
    message: []const u8 = "",
    occurrences: u32 = 1,
    first_seen: []const u8 = "10m",
    last_seen: []const u8 = "12s",
    severity: ClusterEventSeverity = .normal,
};

pub const ClusterEventStream = struct {
    stream_title: []const u8 = "Cluster Events",
    burst_threshold: u32 = 10,
    events: []const ClusterEventRow = &.{},
    selected: usize = 0,
    inspect_requested: ?usize = null,
    show_counts: bool = true,
    show_timestamps: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No cluster events recorded",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    normal_success_style: Style = Style.default.withFg(.green),
    warn_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    burst_danger_style: Style = Style.default.withFg(.red).withBold(),
    obj_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn warningCount(self: ClusterEventStream) usize {
        var count: usize = 0;
        for (self.events) |ev| {
            if (ev.severity == .warning) count += 1;
        }
        return count;
    }

    pub fn takeInspect(self: *ClusterEventStream) ?usize {
        const i = self.inspect_requested;
        self.inspect_requested = null;
        return i;
    }

    pub fn handleKey(self: *ClusterEventStream, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('c', .{})) {
            self.show_counts = !self.show_counts;
            return true;
        }
        if (key.matches('t', .{})) {
            self.show_timestamps = !self.show_timestamps;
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
        if (key.is(.enter)) {
            self.inspect_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *ClusterEventStream, event: MouseEvent, area: Rect) bool {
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
            if (next == cur) self.inspect_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: ClusterEventStream, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.events.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const nrm_st = self.normal_success_style.over(self.style);
        const wrn_st = self.warn_warning_style.over(self.style);
        const brs_st = self.burst_danger_style.over(self.style);
        const obj_st = self.obj_info_style.over(self.style);
        const warns = self.warningCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} warn / {d} ev",
                .{ warns, n },
                if (warns > 0) wrn_st else nrm_st,
                buf,
            );
            rows.cut(hdr, self.stream_title, self.header_style.over(self.style), buf);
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

            const is_burst = ev.severity == .warning and ev.occurrences >= self.burst_threshold;
            const s_st = if (is_burst) brs_st else if (ev.severity == .warning) wrn_st else nrm_st;

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (self.show_timestamps) {
                rem = rows.rightFmt(rem, 6, " {s}..{s}", .{ ev.first_seen, ev.last_seen }, meta, buf);
            }
            if (self.show_counts) {
                rem = rows.rightFmt(rem, 6, " x{d}", .{@min(ev.occurrences, 999)}, s_st, buf);
            }

            const badge = if (ev.severity == .warning) "[!WRN] " else "[✓NRM] ";
            rem = rows.left(rem, badge, s_st, buf);
            rem = rows.left(
                rem,
                ev.reason,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
            rem = rows.left(rem, " ", self.style, buf);
            rem = rows.left(rem, ev.object_ref, obj_st, buf);
            if (ev.message.len > 0) {
                rem = rows.left(rem, " ", self.style, buf);
                rows.cut(rem, ev.message, meta, buf);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "cluster event stream counts warnings and toggles dedup counts and timestamps" {
    var ce: ClusterEventStream = .{
        .stream_title = "Events: bistro-prod",
        .events = &.{
            .{ .reason = "BackOff", .object_ref = "pod/oven-7b", .message = "restarting", .occurrences = 14, .first_seen = "8m", .last_seen = "4s", .severity = .warning },
            .{ .reason = "Pulled", .object_ref = "pod/menu-2a", .message = "cached", .occurrences = 1, .first_seen = "2m", .last_seen = "2m", .severity = .normal },
        },
    };
    try testing.expectEqual(@as(usize, 1), ce.warningCount());
    try testing.expect(ce.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), ce.selected);
    try testing.expect(ce.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), ce.takeInspect());
    try testing.expect(ce.handleKey(.{ .code = .{ .char = 'c' } }));
    try testing.expect(!ce.show_counts);
    try testing.expect(ce.handleKey(.{ .code = .{ .char = 't' } }));
    try testing.expect(!ce.show_timestamps);
    try testing.expect(ce.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), ce.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    ce.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, ce, "");
    try expectRender(testing.allocator, 1, 1, ClusterEventStream{}, "N");
}

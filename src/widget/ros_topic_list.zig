//! `RosTopicList`: ROS2 / DDS robotics pub/sub topics table displaying message
//! schema, publish frequency `Hz`, bandwidth, QoS profile, and echo preview.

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

pub const RosQosProfile = enum {
    reliable,
    best_effort,
    transient_local,
};

pub const RosTopicRow = struct {
    topic_name: []const u8,
    msg_type: []const u8,
    pub_hz: u16 = 0,
    bw_kbs: u16 = 0,
    qos: RosQosProfile = .reliable,
    echo_sample: []const u8 = "",
    stale: bool = false,
};

pub const RosTopicList = struct {
    domain_title: []const u8 = "ROS2 Topics (DDS domain #4)",
    topics: []const RosTopicRow = &.{},
    selected: usize = 0,
    echo_topic_requested: ?usize = null,
    show_qos_bw: bool = true,
    show_echo: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No ROS2 pub/sub topics discovered",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    live_success_style: Style = Style.default.withFg(.green).withBold(),
    stale_danger_style: Style = Style.default.withFg(.red).withBold(),
    qos_info_style: Style = Style.default.withFg(.cyan),
    echo_accent_style: Style = Style.default.withFg(.yellow),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn qosTag(q: RosQosProfile) []const u8 {
        return switch (q) {
            .reliable => "REL",
            .best_effort => "BEF",
            .transient_local => "TRL",
        };
    }

    pub fn staleCount(self: RosTopicList) usize {
        var count: usize = 0;
        for (self.topics) |t| {
            if (t.stale or t.pub_hz == 0) count += 1;
        }
        return count;
    }

    pub fn takeEchoTopic(self: *RosTopicList) ?usize {
        const req = self.echo_topic_requested;
        self.echo_topic_requested = null;
        return req;
    }

    pub fn handleKey(self: *RosTopicList, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('q', .{})) {
            self.show_qos_bw = !self.show_qos_bw;
            return true;
        }
        if (key.matches('e', .{})) {
            self.show_echo = !self.show_echo;
            return true;
        }
        const n = self.topics.len;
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
            self.echo_topic_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *RosTopicList, event: MouseEvent, area: Rect) bool {
        const n = self.topics.len;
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
            if (next == cur) self.echo_topic_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: RosTopicList, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.topics.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const liv_st = self.live_success_style.over(self.style);
        const stl_st = self.stale_danger_style.over(self.style);
        const qos_st = self.qos_info_style.over(self.style);
        const ech_st = self.echo_accent_style.over(self.style);
        const stales = self.staleCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d}/{d} active",
                .{ n -| stales, n },
                if (stales > 0) stl_st else liv_st,
                buf,
            );
            rows.cut(hdr, self.domain_title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const t = self.topics[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const is_stale = (t.stale or t.pub_hz == 0);
            const hz_st = if (is_stale) stl_st else liv_st;

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);

            if (self.show_echo and t.echo_sample.len > 0) {
                rem = rows.rightFmt(rem, 6, " [{s}]", .{t.echo_sample}, ech_st, buf);
            }

            if (self.show_qos_bw) {
                rem = rows.rightFmt(rem, 6, " {s}/{d}K", .{ qosTag(t.qos), t.bw_kbs }, qos_st, buf);
            }

            rem = rows.rightFmt(
                rem,
                6,
                " {d}Hz{s}",
                .{ t.pub_hz, if (is_stale) "!" else "" },
                hz_st,
                buf,
            );

            rem = rows.left(rem, if (is_stale) "✕ " else "● ", hz_st, buf);
            rem = rows.rightFmt(rem, 6, " ({s})", .{t.msg_type}, meta, buf);

            rows.cut(
                rem,
                t.topic_name,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "ros topic list flags stale topics and toggles qos and echo sample" {
    var rtl: RosTopicList = .{
        .topics = &.{
            .{ .topic_name = "/runner/odom", .msg_type = "Odometry", .pub_hz = 50, .bw_kbs = 24, .echo_sample = "v=0.8" },
            .{ .topic_name = "/lidar/scan", .msg_type = "LaserScan", .pub_hz = 0, .bw_kbs = 0, .qos = .best_effort, .echo_sample = "STALE", .stale = true },
        },
    };
    try testing.expectEqual(@as(usize, 1), rtl.staleCount());
    try testing.expect(rtl.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), rtl.selected);
    try testing.expect(rtl.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), rtl.takeEchoTopic());
    try testing.expect(rtl.handleKey(.{ .code = .{ .char = 'q' } }));
    try testing.expect(!rtl.show_qos_bw);
    try testing.expect(rtl.handleKey(.{ .code = .{ .char = 'e' } }));
    try testing.expect(!rtl.show_echo);
    try testing.expect(rtl.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), rtl.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    rtl.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, rtl, "");
    try expectRender(testing.allocator, 1, 1, RosTopicList{}, "N");
}

//! `QosQueues`: traffic-control (`tc`/`HTB`/`fq_codel`/`CAKE`) class tree
//! displaying rate/ceil limits, backlog packets, packet drops, and ECN marks.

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

pub const QdiscSchedulerKind = enum {
    htb_class,
    fq_codel,
    cake,
    prio,
};

pub const QosClassRow = struct {
    class_handle: []const u8,
    qdisc: QdiscSchedulerKind = .fq_codel,
    rate_ceil_label: []const u8 = "50/200M",
    backlog_pkts: u16 = 0,
    drops: u32 = 0,
    ecn_marks: u32 = 0,
    depth: u8 = 0,
};

pub const QosQueues = struct {
    dev_title: []const u8 = "tc QoS Classes (wan0 HTB)",
    classes: []const QosClassRow = &.{},
    selected: usize = 0,
    inspect_requested: ?usize = null,
    show_ecn: bool = true,
    show_rates: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No tc QoS qdisc classes",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    clean_success_style: Style = Style.default.withFg(.green),
    ecn_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    drop_danger_style: Style = Style.default.withFg(.red).withBold(),
    rate_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn qdiscTag(q: QdiscSchedulerKind) []const u8 {
        return switch (q) {
            .htb_class => "HTB  ",
            .fq_codel => "CODEL",
            .cake => "CAKE ",
            .prio => "PRIO ",
        };
    }

    pub fn totalDrops(self: QosQueues) u64 {
        var sum: u64 = 0;
        for (self.classes) |cl| {
            sum +|= cl.drops;
        }
        return sum;
    }

    pub fn takeInspect(self: *QosQueues) ?usize {
        const req = self.inspect_requested;
        self.inspect_requested = null;
        return req;
    }

    pub fn handleKey(self: *QosQueues, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('e', .{})) {
            self.show_ecn = !self.show_ecn;
            return true;
        }
        if (key.matches('r', .{})) {
            self.show_rates = !self.show_rates;
            return true;
        }
        const n = self.classes.len;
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

    pub fn handleMouse(self: *QosQueues, event: MouseEvent, area: Rect) bool {
        const n = self.classes.len;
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

    pub fn render(self: QosQueues, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.classes.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const ok_st = self.clean_success_style.over(self.style);
        const ecn_st = self.ecn_warning_style.over(self.style);
        const drp_st = self.drop_danger_style.over(self.style);
        const rte_st = self.rate_info_style.over(self.style);
        const drops = self.totalDrops();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} cls | {d} drop",
                .{ n, drops },
                if (drops > 0) drp_st else ok_st,
                buf,
            );
            rows.cut(hdr, self.dev_title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const cl = self.classes[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const stat_st = if (cl.drops > 0) drp_st else if (cl.ecn_marks > 0) ecn_st else ok_st;
            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);

            rem = rows.rightFmt(rem, 6, " q:{d} d:{d}", .{ cl.backlog_pkts, cl.drops }, stat_st, buf);
            if (self.show_ecn) {
                rem = rows.rightFmt(rem, 6, " ecn:{d}", .{cl.ecn_marks}, if (cl.ecn_marks > 0) ecn_st else meta, buf);
            }
            if (self.show_rates) {
                rem = rows.rightFmt(rem, 6, " {s}", .{cl.rate_ceil_label}, rte_st, buf);
            }

            const d_clamped: u8 = @min(cl.depth, 3);
            if (d_clamped > 0) {
                var di: u8 = 0;
                while (di < d_clamped) : (di += 1) {
                    rem = rows.left(rem, "└", meta, buf);
                }
            }
            rem = rows.left(rem, qdiscTag(cl.qdisc), meta, buf);
            rem = rows.left(rem, " ", self.style, buf);

            rows.cut(
                rem,
                cl.class_handle,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "qos queues sums packet drops and toggles ECN and rate columns" {
    var qq: QosQueues = .{
        .classes = &.{
            .{ .class_handle = "1:10(pos-rt)", .qdisc = .fq_codel, .rate_ceil_label = "80/200M", .backlog_pkts = 2, .ecn_marks = 5 },
            .{ .class_handle = "1:30(backup)", .qdisc = .cake, .rate_ceil_label = "20/100M", .backlog_pkts = 41, .drops = 18, .depth = 1 },
        },
    };
    try testing.expectEqual(@as(u64, 18), qq.totalDrops());
    try testing.expect(qq.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), qq.selected);
    try testing.expect(qq.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), qq.takeInspect());
    try testing.expect(qq.handleKey(.{ .code = .{ .char = 'e' } }));
    try testing.expect(!qq.show_ecn);
    try testing.expect(qq.handleKey(.{ .code = .{ .char = 'r' } }));
    try testing.expect(!qq.show_rates);
    try testing.expect(qq.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), qq.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    qq.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, qq, "");
    try expectRender(testing.allocator, 1, 1, QosQueues{}, "N");
}

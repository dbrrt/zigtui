//! `ProbeHealthList`: liveness, readiness, and startup probe table showing
//! HTTP/exec endpoint, check interval, failure threshold, and last status code.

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

pub const ProbeKind = enum {
    liveness,
    readiness,
    startup,
};

pub const ProbeSpecRow = struct {
    workload: []const u8,
    kind: ProbeKind = .readiness,
    endpoint: []const u8 = "/healthz",
    interval_secs: u16 = 10,
    consecutive_failures: u8 = 0,
    failure_threshold: u8 = 3,
    last_code: u16 = 200,
};

pub const ProbeHealthList = struct {
    title: []const u8 = "Workload Health Probes",
    probes: []const ProbeSpecRow = &.{},
    selected: usize = 0,
    recheck_requested: ?usize = null,
    show_intervals: bool = true,
    show_endpoints: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No health probes configured",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    pass_success_style: Style = Style.default.withFg(.green).withBold(),
    warn_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    fail_danger_style: Style = Style.default.withFg(.red).withBold(),
    kind_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn kindBadge(k: ProbeKind) []const u8 {
        return switch (k) {
            .liveness => "[LIVE] ",
            .readiness => "[RDY]  ",
            .startup => "[STRT] ",
        };
    }

    pub fn failingCount(self: ProbeHealthList) usize {
        var count: usize = 0;
        for (self.probes) |pr| {
            if (pr.consecutive_failures > 0 or pr.last_code >= 400) count += 1;
        }
        return count;
    }

    pub fn takeRecheck(self: *ProbeHealthList) ?usize {
        const r = self.recheck_requested;
        self.recheck_requested = null;
        return r;
    }

    pub fn handleKey(self: *ProbeHealthList, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('i', .{})) {
            self.show_intervals = !self.show_intervals;
            return true;
        }
        if (key.matches('e', .{})) {
            self.show_endpoints = !self.show_endpoints;
            return true;
        }
        const n = self.probes.len;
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
        if (key.is(.enter) or key.matches('r', .{})) {
            self.recheck_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *ProbeHealthList, event: MouseEvent, area: Rect) bool {
        const n = self.probes.len;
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
            if (next == cur) self.recheck_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: ProbeHealthList, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.probes.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const ok_st = self.pass_success_style.over(self.style);
        const wrn_st = self.warn_warning_style.over(self.style);
        const fal_st = self.fail_danger_style.over(self.style);
        const knd_st = self.kind_info_style.over(self.style);
        const bad = self.failingCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} probes · {d} degraded",
                .{ n, bad },
                if (bad > 0) fal_st else ok_st,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const pr = self.probes[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const thresh = @max(pr.failure_threshold, 1);
            const tripped = pr.consecutive_failures >= thresh or pr.last_code >= 500;
            const row_st = if (tripped)
                fal_st
            else if (pr.consecutive_failures > 0 or pr.last_code >= 400)
                wrn_st
            else
                ok_st;

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            rem = rows.rightFmt(rem, 6, " [{d}]", .{pr.last_code}, row_st, buf);
            rem = rows.rightFmt(rem, 6, " {d}/{d}f", .{ pr.consecutive_failures, thresh }, row_st, buf);
            if (self.show_intervals) {
                rem = rows.rightFmt(rem, 6, " @{d}s", .{pr.interval_secs}, meta, buf);
            }
            if (self.show_endpoints) {
                rem = rows.rightFmt(rem, 6, " {s}", .{pr.endpoint}, meta, buf);
            }

            rem = rows.left(rem, kindBadge(pr.kind), knd_st, buf);
            rows.cut(
                rem,
                pr.workload,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "probe health list flags degraded probes and toggles intervals and endpoints" {
    var ph: ProbeHealthList = .{
        .title = "Probes: bistro-prod",
        .probes = &.{
            .{ .workload = "order-api", .kind = .readiness, .endpoint = "/readyz", .interval_secs = 5, .consecutive_failures = 0, .failure_threshold = 3, .last_code = 200 },
            .{ .workload = "oven-bridge", .kind = .liveness, .endpoint = "/livez", .interval_secs = 10, .consecutive_failures = 3, .failure_threshold = 3, .last_code = 503 },
        },
    };
    try testing.expectEqual(@as(usize, 1), ph.failingCount());
    try testing.expect(ph.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), ph.selected);
    try testing.expect(ph.handleKey(.{ .code = .{ .char = 'r' } }));
    try testing.expectEqual(@as(?usize, 1), ph.takeRecheck());
    try testing.expect(ph.handleKey(.{ .code = .{ .char = 'i' } }));
    try testing.expect(!ph.show_intervals);
    try testing.expect(ph.handleKey(.{ .code = .{ .char = 'e' } }));
    try testing.expect(!ph.show_endpoints);
    try testing.expect(ph.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), ph.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    ph.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, ph, "");
    try expectRender(testing.allocator, 1, 1, ProbeHealthList{}, "N");
}

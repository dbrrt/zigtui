//! `CdcConnectors`: change-data-capture connectors table tracking source LSN,
//! initial snapshot progress, streaming events/s, and task health status.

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

pub const CdcConnectorState = enum {
    streaming,
    snapshotting,
    paused,
    failed,
};

pub const CdcConnectorRow = struct {
    connector_name: []const u8,
    source_lsn: []const u8 = "0/B420F0",
    events_per_sec: u32 = 1_420,
    snapshot_pct: u8 = 100,
    state: CdcConnectorState = .streaming,
};

pub const CdcConnectors = struct {
    cluster_title: []const u8 = "CDC Connectors: debezium-eu",
    connectors: []const CdcConnectorRow = &.{},
    selected: usize = 0,
    restart_requested: ?usize = null,
    show_lsn: bool = true,
    show_rates: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No CDC connectors deployed",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    stream_success_style: Style = Style.default.withFg(.green),
    snap_info_style: Style = Style.default.withFg(.cyan).withBold(),
    paused_warning_style: Style = Style.default.withFg(.yellow),
    failed_danger_style: Style = Style.default.withFg(.red).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn failedCount(self: CdcConnectors) usize {
        var count: usize = 0;
        for (self.connectors) |cn| {
            if (cn.state == .failed) count += 1;
        }
        return count;
    }

    pub fn totalEventsPerSec(self: CdcConnectors) u64 {
        var sum: u64 = 0;
        for (self.connectors) |cn| {
            if (cn.state == .streaming or cn.state == .snapshotting) sum +|= cn.events_per_sec;
        }
        return sum;
    }

    pub fn takeRestart(self: *CdcConnectors) ?usize {
        const r = self.restart_requested;
        self.restart_requested = null;
        return r;
    }

    pub fn handleKey(self: *CdcConnectors, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('l', .{})) {
            self.show_lsn = !self.show_lsn;
            return true;
        }
        if (key.matches('r', .{})) {
            self.show_rates = !self.show_rates;
            return true;
        }
        const n = self.connectors.len;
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
            self.restart_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *CdcConnectors, event: MouseEvent, area: Rect) bool {
        const n = self.connectors.len;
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
            if (next == cur) self.restart_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: CdcConnectors, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.connectors.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const ok_st = self.stream_success_style.over(self.style);
        const snp_st = self.snap_info_style.over(self.style);
        const pau_st = self.paused_warning_style.over(self.style);
        const err_st = self.failed_danger_style.over(self.style);
        const fails = self.failedCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d}/s · {d} failed",
                .{ self.totalEventsPerSec(), fails },
                if (fails > 0) err_st else ok_st,
                buf,
            );
            rows.cut(hdr, self.cluster_title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const cn = self.connectors[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const s_st = switch (cn.state) {
                .streaming => ok_st,
                .snapshotting => snp_st,
                .paused => pau_st,
                .failed => err_st,
            };
            const s_tag = switch (cn.state) {
                .streaming => "[●LIVE] ",
                .snapshotting => "[~SNAP] ",
                .paused => "[•PAUS] ",
                .failed => "[✕FAIL] ",
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (cn.state == .snapshotting) {
                const spct = std.math.clamp(cn.snapshot_pct, 0, 100);
                rem = rows.rightFmt(rem, 6, " snap:{d}%", .{spct}, snp_st, buf);
            }
            if (self.show_rates) {
                rem = rows.rightFmt(rem, 6, " {d}/s", .{cn.events_per_sec}, s_st, buf);
            }
            if (self.show_lsn) {
                rem = rows.rightFmt(rem, 6, " @{s}", .{cn.source_lsn}, meta, buf);
            }

            rem = rows.left(rem, s_tag, s_st, buf);
            rows.cut(
                rem,
                cn.connector_name,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "cdc connectors sums streaming events and counts failed tasks" {
    var cc: CdcConnectors = .{
        .connectors = &.{
            .{ .connector_name = "pg-orders-cdc", .source_lsn = "0/B420F0", .events_per_sec = 2_410, .state = .streaming },
            .{ .connector_name = "pg-pantry-init", .source_lsn = "0/A18000", .events_per_sec = 9_800, .snapshot_pct = 64, .state = .snapshotting },
            .{ .connector_name = "mysql-legacy-pos", .source_lsn = "bin.041", .events_per_sec = 0, .state = .failed },
        },
    };
    try testing.expectEqual(@as(usize, 1), cc.failedCount());
    try testing.expectEqual(@as(u64, 12_210), cc.totalEventsPerSec());
    try testing.expect(cc.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), cc.selected);
    try testing.expect(cc.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), cc.takeRestart());
    try testing.expect(cc.handleKey(.{ .code = .{ .char = 'l' } }));
    try testing.expect(!cc.show_lsn);
    try testing.expect(cc.handleKey(.{ .code = .{ .char = 'r' } }));
    try testing.expect(!cc.show_rates);
    try testing.expect(cc.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), cc.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    cc.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, cc, "");
    try expectRender(testing.allocator, 1, 1, CdcConnectors{}, "N");
}

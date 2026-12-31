//! `DisplayTopology`: connected monitor outputs (`DRM`/`KMS`/compositor)
//! showing resolution, refresh Hz, HiDPI scale, rotation, and primary badge.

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

pub const DisplayRotation = enum {
    normal_0,
    right_90,
    inverted_180,
    left_270,
};

pub const DisplayOutputRow = struct {
    connector: []const u8,
    resolution: []const u8,
    refresh_hz: u16 = 60,
    scale_pct: u16 = 100,
    rotation: DisplayRotation = .normal_0,
    primary: bool = false,
    enabled: bool = true,
};

pub const DisplayTopology = struct {
    title: []const u8 = "Display Outputs (DRM/KMS)",
    outputs: []const DisplayOutputRow = &.{},
    selected: usize = 0,
    make_primary_requested: ?usize = null,
    show_scale_rot: bool = true,
    show_refresh: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No display outputs connected",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    primary_accent_style: Style = Style.default.withFg(.yellow).withBold(),
    active_success_style: Style = Style.default.withFg(.green).withBold(),
    disabled_muted_style: Style = Style.default.withDim(),
    scale_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn rotationTag(r: DisplayRotation) []const u8 {
        return switch (r) {
            .normal_0 => "0d",
            .right_90 => "90d",
            .inverted_180 => "180d",
            .left_270 => "270d",
        };
    }

    pub fn activeCount(self: DisplayTopology) usize {
        var count: usize = 0;
        for (self.outputs) |o| {
            if (o.enabled) count += 1;
        }
        return count;
    }

    pub fn takeMakePrimary(self: *DisplayTopology) ?usize {
        const req = self.make_primary_requested;
        self.make_primary_requested = null;
        return req;
    }

    pub fn handleKey(self: *DisplayTopology, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('s', .{})) {
            self.show_scale_rot = !self.show_scale_rot;
            return true;
        }
        if (key.matches('h', .{})) {
            self.show_refresh = !self.show_refresh;
            return true;
        }
        const n = self.outputs.len;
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
            self.make_primary_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *DisplayTopology, event: MouseEvent, area: Rect) bool {
        const n = self.outputs.len;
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
            if (next == cur) self.make_primary_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: DisplayTopology, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.outputs.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const pri_st = self.primary_accent_style.over(self.style);
        const act_st = self.active_success_style.over(self.style);
        const off_st = self.disabled_muted_style.over(self.style);
        const scl_st = self.scale_info_style.over(self.style);
        const active = self.activeCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d}/{d} active",
                .{ active, n },
                if (active > 0) act_st else off_st,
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
            const o = self.outputs[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const badge: []const u8 = if (!o.enabled) "OFF" else if (o.primary) "PRI" else "EXT";
            const b_st = if (!o.enabled) off_st else if (o.primary) pri_st else act_st;

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            rem = rows.rightFmt(rem, 6, " [{s}]", .{badge}, b_st, buf);

            if (self.show_scale_rot) {
                rem = rows.rightFmt(rem, 6, " {d}%/{s}", .{ o.scale_pct, rotationTag(o.rotation) }, scl_st, buf);
            }

            if (self.show_refresh) {
                rem = rows.rightFmt(rem, 6, " {s}@{d}Hz", .{ o.resolution, o.refresh_hz }, if (o.enabled) act_st else off_st, buf);
            } else {
                rem = rows.rightFmt(rem, 6, " {s}", .{o.resolution}, if (o.enabled) act_st else off_st, buf);
            }

            rem = rows.left(rem, if (o.primary) "★ " else "▪ ", b_st, buf);

            rows.cut(
                rem,
                o.connector,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "display topology tracks active outputs and toggles scale and refresh" {
    var dt: DisplayTopology = .{
        .outputs = &.{
            .{ .connector = "DP-1", .resolution = "3840x2160", .refresh_hz = 144, .scale_pct = 200, .primary = true },
            .{ .connector = "HDMI-A-1", .resolution = "1920x1080", .refresh_hz = 60, .rotation = .right_90 },
        },
    };
    try testing.expectEqual(@as(usize, 2), dt.activeCount());
    try testing.expect(dt.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), dt.selected);
    try testing.expect(dt.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), dt.takeMakePrimary());
    try testing.expect(dt.handleKey(.{ .code = .{ .char = 's' } }));
    try testing.expect(!dt.show_scale_rot);
    try testing.expect(dt.handleKey(.{ .code = .{ .char = 'h' } }));
    try testing.expect(!dt.show_refresh);
    try testing.expect(dt.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), dt.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    dt.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, dt, "");
    try expectRender(testing.allocator, 1, 1, DisplayTopology{}, "N");
}

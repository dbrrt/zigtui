//! `RegionMap`: multi-region health and latency matrix across cloud zones with
//! traffic share bars, primary/failover markers, and failover trigger (`f`).

const bars = @import("../bars.zig");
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

pub const RegionHealth = enum { healthy, degraded, down };

pub const RegionZone = struct {
    code: []const u8,
    label: []const u8 = "",
    health: RegionHealth = .healthy,
    latency_ms: u32 = 0,
    traffic_pct: f32 = 0,
    primary: bool = false,
    failover: bool = false,
};

pub const RegionMap = struct {
    title: []const u8 = "regions",
    zones: []const RegionZone = &.{},
    show_header: bool = true,
    selected: usize = 0,
    offset: usize = 0,
    failover_target: ?usize = null,
    empty_text: []const u8 = "No cloud regions",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    primary_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    ok_success_style: Style = Style.default.withFg(.green),
    warn_warning_style: Style = Style.default.withFg(.yellow),
    err_danger_style: Style = Style.default.withFg(.red).withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Zone index requested as failover target via `f`/Enter or double-click, once.
    pub fn takeFailoverRequest(self: *RegionMap) ?usize {
        return rows.take(&self.failover_target);
    }

    fn cleanPct(pct: f32) u32 {
        if (!std.math.isFinite(pct) or pct <= 0) return 0;
        return @intFromFloat(@round(@min(pct, 100.0)));
    }

    fn bodyArea(self: RegionMap, area: Rect) Rect {
        return rows.below(area, @intFromBool(self.show_header and area.height > 1));
    }

    pub fn handleKey(self: *RegionMap, key: Key, area: Rect) bool {
        const n = self.zones.len;
        if (!self.focused or n == 0) return false;
        if (key.matches('f', .{}) or key.is(.enter)) {
            self.failover_target = @min(self.selected, n - 1);
            return true;
        }
        return rows.handleKey(self, key, n, self.bodyArea(area).height);
    }

    pub fn handleMouse(self: *RegionMap, event: MouseEvent, area: Rect) bool {
        const hit = rows.handleMouse(self, event, self.bodyArea(area), self.zones.len);
        if (hit == .row and event.clicks == 2) {
            self.failover_target = hit.row;
        }
        return hit != .none;
    }

    pub fn render(self: RegionMap, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        var ok_count: usize = 0;
        for (self.zones) |z| {
            if (z.health == .healthy) ok_count += 1;
        }

        if (self.show_header and area.height > 1) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(hdr, 8, "{d}/{d} healthy", .{ ok_count, self.zones.len }, meta, buf);
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = self.bodyArea(area);
        if (body.isEmpty()) return;
        if (self.zones.len == 0) {
            rows.cut(rows.rowRect(body, 0), self.empty_text, meta, buf);
            return;
        }

        const sel = @min(self.selected, self.zones.len - 1);
        var it = rows.visible(self, self.zones.len, body);
        while (it.next()) |row| {
            const z = self.zones[row.index];
            const current = row.index == sel;
            const base = rows.start(self, row.rect, current, buf);
            const row_meta = self.meta_style.over(base);
            const ok_st = self.ok_success_style.over(base);
            const warn_st = self.warn_warning_style.over(base);
            const err_st = self.err_danger_style.over(base);

            const h_sym: []const u8 = switch (z.health) {
                .healthy => "● ",
                .degraded => "◐ ",
                .down => "✗ ",
            };
            const h_st = switch (z.health) {
                .healthy => ok_st,
                .degraded => warn_st,
                .down => err_st,
            };

            const role_sym: []const u8 = if (z.primary) "★ " else if (z.failover) "⇄ " else "  ";
            const role_st = if (z.primary) self.primary_accent_style.over(base) else if (z.failover) warn_st else row_meta;

            var rest = rows.left(row.rect, h_sym, h_st, buf);
            rest = rows.left(rest, role_sym, role_st, buf);

            const lat = @min(z.latency_ms, 99_999);
            const lat_st = if (z.health == .down) err_st else if (lat >= 150) warn_st else row_meta;
            rest = rows.rightFmt(rest, 8, "{d}ms", .{lat}, lat_st, buf);

            const pct = cleanPct(z.traffic_pct);
            rest = rows.rightFmt(rest, 8, "{d:>3}%", .{pct}, base, buf);

            if (rest.width >= 16) {
                const bar_w: u16 = 4;
                const lane: Rect = .init(rest.right() - bar_w, rest.y, bar_w, 1);
                const eighths = bars.scale(pct, 100, @as(u32, bar_w) * 8);
                bars.draw(buf, lane, .right, 0, eighths, self.primary_accent_style.over(base));
                rest = rows.first(rest, rest.width - bar_w - 1);
            }

            rest = rows.left(rest, z.code, self.header_style.over(base), buf);
            if (z.label.len > 0 and rest.width > 2) {
                rest = rows.left(rest, " ", row_meta, buf);
                rows.cut(rest, z.label, row_meta, buf);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "region map renders health, primary/failover markers, traffic bars and latency" {
    var rm: RegionMap = .{
        .title = "cloud regions",
        .zones = &.{
            .{ .code = "ap-ne-1", .label = "tokyo", .health = .healthy, .latency_ms = 14, .traffic_pct = 75, .primary = true },
            .{ .code = "us-w-2", .label = "oregon", .health = .degraded, .latency_ms = 180, .traffic_pct = 25, .failover = true },
            .{ .code = "eu-c-1", .label = "frankfurt", .health = .down, .latency_ms = 0, .traffic_pct = 0 },
        },
    };
    try expectRender(
        testing.allocator,
        48,
        4,
        rm,
        \\cloud regions                        1/3 healthy
        \\● ★ ap-ne-1 tokyo                 ███   75% 14ms
        \\◐ ⇄ us-w-2 oregon                █     25% 180ms
        \\✗   eu-c-1 frankfurt                      0% 0ms
        ,
    );
    const area: Rect = .init(0, 0, 48, 4);
    try testing.expect(rm.handleKey(.{ .code = .down }, area));
    try testing.expect(rm.handleKey(.{ .code = .{ .char = 'f' } }, area));
    try testing.expectEqual(@as(usize, 1), rm.takeFailoverRequest().?);
    try expectRender(testing.allocator, 0, 0, rm, "");
    try expectRender(testing.allocator, 1, 1, RegionMap{}, "N");
}

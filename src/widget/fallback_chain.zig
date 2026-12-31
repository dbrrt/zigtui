//! `FallbackChain`: ordered provider failover pipeline (`primary -> backup -> local`)
//! displaying circuit-breaker state, active traffic routing, and latency.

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

pub const CircuitState = enum {
    closed,
    half_open,
    open,
};

pub const FallbackProvider = struct {
    name: []const u8,
    model: []const u8 = "",
    circuit: CircuitState = .closed,
    latency_ms: u32 = 0,
    active: bool = false,
};

pub const FallbackChain = struct {
    title: []const u8 = "Failover Chain",
    providers: []const FallbackProvider = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No failover providers",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    closed_success_style: Style = Style.default.withFg(.green).withBold(),
    half_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    open_danger_style: Style = Style.default.withFg(.red).withBold(),
    active_info_style: Style = Style.default.withFg(.cyan).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn healthyCount(self: FallbackChain) usize {
        var count: usize = 0;
        for (self.providers) |p| {
            if (p.circuit == .closed) count += 1;
        }
        return count;
    }

    pub fn activeIndex(self: FallbackChain) ?usize {
        for (self.providers, 0..) |p, idx| {
            if (p.active) return idx;
        }
        return null;
    }

    pub fn circuitBadge(c: CircuitState) []const u8 {
        return switch (c) {
            .closed => "[✓ CLOSED]",
            .half_open => "[~ HALF  ]",
            .open => "[✕ OPEN  ]",
        };
    }

    pub fn handleKey(self: *FallbackChain, key: Key) bool {
        const n = self.providers.len;
        if (!self.focused or n == 0) return false;
        const cur: usize = @min(self.selected, n - 1);
        if (key.is(.up) or key.matches('k', .{})) {
            self.selected = cur -| 1;
            return true;
        }
        if (key.is(.down) or key.matches('j', .{})) {
            self.selected = @min(cur + 1, n - 1);
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *FallbackChain, event: MouseEvent, area: Rect) bool {
        const n = self.providers.len;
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
            self.selected = @min(top + (event.row - body.y), n - 1);
            return true;
        }
        return false;
    }

    pub fn render(self: FallbackChain, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.providers.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const ok_st = self.closed_success_style.over(self.style);
        const warn_st = self.half_warning_style.over(self.style);
        const bad_st = self.open_danger_style.over(self.style);
        const act_st = self.active_info_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            const healthy = self.healthyCount();
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d}/{d} healthy",
                .{ healthy, n },
                if (healthy == n) ok_st else if (healthy > 0) warn_st else bad_st,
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
            const pr = self.providers[idx];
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
            rem = rows.rightFmt(rem, 4, " {d:>4}ms", .{pr.latency_ms}, meta, buf);
            rem = rows.rightFmt(
                rem,
                4,
                " {s}",
                .{circuitBadge(pr.circuit)},
                switch (pr.circuit) {
                    .closed => ok_st,
                    .half_open => warn_st,
                    .open => bad_st,
                },
                buf,
            );

            var tbuf: [16]u8 = undefined;
            const ttxt = if (idx == 0)
                std.fmt.bufPrint(&tbuf, "#{d} ", .{idx + 1}) catch "#1 "
            else
                std.fmt.bufPrint(&tbuf, "▸#{d} ", .{idx + 1}) catch "▸ ";
            rem = rows.left(rem, ttxt, meta, buf);

            rem = rows.left(
                rem,
                if (pr.active) "●LIVE " else "·STBY ",
                if (pr.active) act_st else meta,
                buf,
            );

            var nbuf: [48]u8 = undefined;
            const ntxt = if (pr.model.len > 0)
                std.fmt.bufPrint(&nbuf, "{s} ({s})", .{ pr.name, pr.model }) catch pr.name
            else
                pr.name;
            rows.cut(
                rem,
                ntxt,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "fallback chain locates active failover tier and counts closed circuits" {
    var fc: FallbackChain = .{
        .title = "Failover Pipeline",
        .providers = &.{
            .{ .name = "Anthropic", .model = "sonnet-4-5", .circuit = .open, .latency_ms = 2400, .active = false },
            .{ .name = "Bedrock", .model = "sonnet-4-5", .circuit = .closed, .latency_ms = 430, .active = true },
            .{ .name = "Local vLLM", .model = "qwen2-14b", .circuit = .closed, .latency_ms = 190, .active = false },
        },
    };
    try testing.expectEqual(@as(usize, 2), fc.healthyCount());
    try testing.expectEqual(@as(?usize, 1), fc.activeIndex());
    try testing.expect(fc.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), fc.selected);
    try testing.expect(fc.handleMouse(.{ .col = 8, .row = 3, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 2), fc.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    fc.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, fc, "");
    try expectRender(testing.allocator, 1, 1, FallbackChain{}, "N");
}

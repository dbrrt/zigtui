//! `SloMatrix`: service-level objectives table showing target and current
//! attainment percentages, short/long error-budget burn rates, and alert state.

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

pub const SloState = enum { ok, warning, burning };

pub const SloEntry = struct {
    name: []const u8,
    window: []const u8 = "30d",
    target_pct: f64 = 99.9,
    current_pct: f64 = 99.95,
    burn_1h: f64 = 0.5,
    burn_6h: f64 = 0.5,
};

pub const SloMatrix = struct {
    items: []const SloEntry = &.{},
    show_window: bool = true,
    selected: usize = 0,
    offset: usize = 0,
    picked: ?usize = null,
    empty_text: []const u8 = "No SLOs defined",
    focused: bool = true,
    style: Style = .{},
    success_style: Style = Style.default.withFg(.green),
    warning_style: Style = Style.default.withFg(.yellow),
    danger_style: Style = Style.default.withFg(.red).withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// SLO index chosen with Enter or double-click, once.
    pub fn takePicked(self: *SloMatrix) ?usize {
        return rows.take(&self.picked);
    }

    fn cleanPct(v: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, 0, 100) else 0;
    }

    fn cleanBurn(v: f64) f64 {
        return if (std.math.isFinite(v) and v > 0) @min(v, 999.9) else 0;
    }

    /// Evaluates whether an entry is `.ok`, `.warning`, or `.burning`.
    pub fn stateOf(item: SloEntry) SloState {
        const cur = cleanPct(item.current_pct);
        const tgt = cleanPct(item.target_pct);
        const b1 = cleanBurn(item.burn_1h);
        const b6 = cleanBurn(item.burn_6h);
        if (cur < tgt or b1 >= 6.0 or b6 >= 3.0) return .burning;
        if (b1 >= 1.5 or b6 >= 1.2) return .warning;
        return .ok;
    }

    pub fn handleKey(self: *SloMatrix, key: Key, area: Rect) bool {
        return rows.pickKey(self, key, "picked", self.items.len, area.height);
    }

    pub fn handleMouse(self: *SloMatrix, event: MouseEvent, area: Rect) bool {
        return rows.pickMouse(self, event, "picked", area, self.items.len);
    }

    pub fn render(self: SloMatrix, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        if (self.items.len == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, self.meta_style.over(self.style), buf);
            return;
        }

        var it = rows.visible(self, self.items.len, area);
        while (it.next()) |row| {
            const item = self.items[row.index];
            const current = row.index == @min(self.selected, self.items.len - 1);
            const base = rows.start(self, row.rect, current, buf);
            const meta = self.meta_style.over(base);

            const st = stateOf(item);
            const tag, const tag_st = switch (st) {
                .ok => .{ "✓ ok  ", self.success_style.over(base) },
                .warning => .{ "! warn", self.warning_style.over(base) },
                .burning => .{ "✗ burn", self.danger_style.over(base) },
            };

            var rest = rows.column(row.rect, tag, 6, tag_st, buf);
            const b1 = cleanBurn(item.burn_1h);
            const b6 = cleanBurn(item.burn_6h);
            rest = rows.rightFmt(rest, 8, "{d:.1}×/{d:.1}×", .{ b1, b6 }, if (st == .ok) meta else tag_st, buf);
            rest = rows.rightFmt(
                rest,
                8,
                "{d:.2}%/{d:.1}%",
                .{ cleanPct(item.current_pct), cleanPct(item.target_pct) },
                base,
                buf,
            );
            if (self.show_window and item.window.len > 0) {
                rest = rows.right(rest, item.window, 6, meta, buf);
            }
            rows.cut(rest, item.name, base, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "slo matrix evaluates attainment, burn rates and alert badges" {
    var slo: SloMatrix = .{
        .items = &.{
            .{ .name = "checkout", .window = "30d", .target_pct = 99.9, .current_pct = 99.96, .burn_1h = 0.4, .burn_6h = 0.5 },
            .{ .name = "printer", .window = "7d", .target_pct = 99.5, .current_pct = 99.10, .burn_1h = 8.2, .burn_6h = 4.1 },
        },
    };
    try expectRender(testing.allocator, 52, 2, slo,
        \\✓ ok   checkout           30d 99.96%/99.9% 0.4×/0.5×
        \\✗ burn printer             7d 99.10%/99.5% 8.2×/4.1×
    );
    const area: Rect = .init(0, 0, 52, 2);
    try testing.expect(slo.handleKey(.{ .code = .enter }, area));
    try testing.expectEqual(@as(usize, 0), slo.takePicked().?);
    try expectRender(testing.allocator, 0, 0, slo, "");
    try expectRender(testing.allocator, 1, 1, SloMatrix{}, "N");
}

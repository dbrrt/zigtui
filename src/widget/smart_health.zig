//! `SmartHealth`: drive S.M.A.R.T. health list with status badge, wear life
//! bar, temperature, power-on hours, and reallocated sector warnings.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const format = @import("../format.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const SmartStatus = enum { passed, warning, failing };

pub const SmartDrive = struct {
    device: []const u8,
    model: []const u8 = "",
    status: SmartStatus = .passed,
    /// Remaining drive life percentage from `0` to `100`.
    life_pct: u8 = 100,
    temp_c: u16 = 0,
    power_on_hours: u32 = 0,
    bad_sectors: u32 = 0,
};

pub const SmartHealth = struct {
    drives: []const SmartDrive = &.{},
    show_hours: bool = true,
    selected: usize = 0,
    offset: usize = 0,
    picked: ?usize = null,
    empty_text: []const u8 = "No SMART drives",
    focused: bool = true,
    style: Style = .{},
    success_style: Style = Style.default.withFg(.green),
    warning_style: Style = Style.default.withFg(.yellow),
    danger_style: Style = Style.default.withFg(.red).withBold(),
    unfilled_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Drive index chosen with Enter or double-click, once.
    pub fn takePicked(self: *SmartHealth) ?usize {
        return rows.take(&self.picked);
    }

    pub fn handleKey(self: *SmartHealth, key: Key, area: Rect) bool {
        return rows.pickKey(self, key, "picked", self.drives.len, area.height);
    }

    pub fn handleMouse(self: *SmartHealth, event: MouseEvent, area: Rect) bool {
        return rows.pickMouse(self, event, "picked", area, self.drives.len);
    }

    pub fn render(self: SmartHealth, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        if (self.drives.len == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, self.meta_style.over(self.style), buf);
            return;
        }

        const dev_w = rows.widest(self.drives, "device", area.width / 4);
        var it = rows.visible(self, self.drives.len, area);
        while (it.next()) |row| {
            const d = self.drives[row.index];
            const current = row.index == @min(self.selected, self.drives.len - 1);
            const base = rows.start(self, row.rect, current, buf);
            const meta = self.meta_style.over(base);

            const tag, const status_st = switch (d.status) {
                .passed => .{ "✓ PASS", self.success_style.over(base) },
                .warning => .{ "! WARN", self.warning_style.over(base) },
                .failing => .{ "✗ FAIL", self.danger_style.over(base) },
            };

            const life = @min(d.life_pct, 100);
            const life_st = if (life <= 10 or d.status == .failing)
                self.danger_style.over(base)
            else if (life <= 25 or d.status == .warning)
                self.warning_style.over(base)
            else
                self.success_style.over(base);

            var rest = rows.column(row.rect, tag, 6, status_st, buf);
            rest = rows.column(rest, d.device, dev_w, base, buf);

            if (d.bad_sectors > 0) {
                rest = rows.rightFmt(rest, 6, "!{d}sec", .{d.bad_sectors}, self.danger_style.over(base), buf);
            }
            if (self.show_hours and d.power_on_hours > 0) {
                var h_buf: [32]u8 = undefined;
                rest = rows.rightFmt(rest, 6, "{s}h", .{format.compact(@floatFromInt(d.power_on_hours), &h_buf)}, meta, buf);
            }
            if (d.temp_c > 0) {
                const temp_st = if (d.temp_c >= 70)
                    self.danger_style.over(base)
                else if (d.temp_c >= 55)
                    self.warning_style.over(base)
                else
                    meta;
                rest = rows.rightFmt(rest, 6, "{d}°C", .{d.temp_c}, temp_st, buf);
            }

            if (rest.width >= 14) {
                const bar_w: u16 = 6;
                const bar_rect: Rect = .init(rest.right() - bar_w, rest.y, bar_w, 1);
                rows.bar(bar_rect, @as(f64, @floatFromInt(life)) / 100.0, life_st, self.unfilled_style.over(base), buf);
                rest = rows.first(rest, rest.width - bar_w - 1);
            }
            rest = rows.rightFmt(rest, 4, "{d}%", .{life}, life_st, buf);
            rows.cut(rest, d.model, meta, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "smart health displays status, wear bar, temperature and bad sectors" {
    var smart: SmartHealth = .{
        .drives = &.{
            .{ .device = "nvme0n1", .model = "Samsung 990", .status = .passed, .life_pct = 98, .temp_c = 41, .power_on_hours = 4_200 },
            .{ .device = "sda", .model = "WD Red 4T", .status = .warning, .life_pct = 20, .temp_c = 58, .power_on_hours = 31_000, .bad_sectors = 4 },
        },
    };
    try expectRender(testing.allocator, 58, 2, smart,
        \\✓ PASS nvme0n1 Samsung 990           98% ━━━━━━ 41°C 4.2kh
        \\! WARN sda     WD Red 4T        20% ━───── 58°C 31kh !4sec
    );
    const area: Rect = .init(0, 0, 58, 2);
    try testing.expect(smart.handleKey(.{ .code = .enter }, area));
    try testing.expectEqual(@as(usize, 0), smart.takePicked().?);
    try expectRender(testing.allocator, 0, 0, smart, "");
    try expectRender(testing.allocator, 1, 1, SmartHealth{}, "N");
}

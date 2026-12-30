//! `ChipList`: wrapping filter pills that can be selected, toggled, and
//! removed by keyboard or mouse.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");
const text = @import("../text.zig");

const Buffer = buffer_mod.Buffer;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const Chip = struct {
    label: []const u8,
    active: bool = false,
    removable: bool = false,
};

pub const ChipList = struct {
    chips: []const Chip = &.{},
    selected: usize = 0,
    gap: u16 = 1,
    show_check: bool = true,
    request: ?Request = null,
    empty_text: []const u8 = "No filters",
    focused: bool = true,
    style: Style = .{},
    active_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = union(enum) {
        toggle: usize,
        remove: usize,
    };

    /// Pending toggle or remove request, once.
    pub fn takeRequest(self: *ChipList) ?Request {
        return rows.take(&self.request);
    }

    fn chipWidth(self: ChipList, chip: Chip, max_w: u16) u16 {
        const check_w: u16 = if (chip.active and self.show_check) 2 else 0;
        const close_w: u16 = if (chip.removable) 2 else 0;
        const w = 2 +| check_w +| text.width(chip.label) +| close_w;
        return @min(w, max_w);
    }

    /// Left/Right moves between chips; Space/Enter toggles; Delete/`x` removes.
    pub fn handleKey(self: *ChipList, key: Key) bool {
        const n = self.chips.len;
        if (!self.focused or n == 0) return false;
        const cur = @min(self.selected, n - 1);
        self.selected = cur;

        if (key.is(.left) or key.matches('h', .{})) {
            if (self.selected > 0) self.selected -= 1;
            return true;
        }
        if (key.is(.right) or key.matches('l', .{}) or key.is(.tab)) {
            if (self.selected + 1 < n) self.selected += 1;
            return true;
        }
        if (key.is(.home)) {
            self.selected = 0;
            return true;
        }
        if (key.is(.end)) {
            self.selected = n - 1;
            return true;
        }
        if (key.is(.enter) or key.matches(' ', .{})) {
            self.request = .{ .toggle = cur };
            return true;
        }
        if (key.is(.delete) or key.is(.backspace) or key.matches('x', .{})) {
            if (self.chips[cur].removable) {
                self.request = .{ .remove = cur };
                return true;
            }
        }
        return false;
    }

    /// Clicking a chip selects and toggles it; clicking its `×` removes it.
    pub fn handleMouse(self: *ChipList, event: MouseEvent, area: Rect) bool {
        if (self.chips.len == 0 or area.isEmpty() or !area.contains(.{ .x = event.col, .y = event.row })) return false;
        if (event.action != .press or event.button != .left) return false;

        var x = area.x;
        var y = area.y;
        const step_gap = @min(self.gap, area.width);
        for (self.chips, 0..) |chip, i| {
            const w = self.chipWidth(chip, area.width);
            if (x > area.x and x +| w > area.right()) {
                y +|= 1;
                x = area.x;
            }
            if (y >= area.bottom()) break;
            if (event.row == y and event.col >= x and event.col < x +| w) {
                self.selected = i;
                if (chip.removable and w >= 4 and event.col >= (x +| w) -| 2) {
                    self.request = .{ .remove = i };
                } else {
                    self.request = .{ .toggle = i };
                }
                return true;
            }
            x = x +| w +| step_gap;
        }
        return false;
    }

    pub fn render(self: ChipList, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        if (self.chips.len == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, self.meta_style.over(self.style), buf);
            return;
        }

        const cur = @min(self.selected, self.chips.len - 1);
        const step_gap = @min(self.gap, area.width);
        var x = area.x;
        var y = area.y;

        for (self.chips, 0..) |chip, i| {
            const w = self.chipWidth(chip, area.width);
            if (x > area.x and x +| w > area.right()) {
                y +|= 1;
                x = area.x;
            }
            if (y >= area.bottom()) break;

            const pill: Rect = .init(x, y, w, 1);
            const base = if (self.focused and i == cur)
                self.selected_style.over(self.style)
            else if (chip.active)
                self.active_accent_style.over(self.style)
            else
                self.style;
            const bracket_st = if (self.focused and i == cur) base else self.meta_style.over(base);

            buf.fill(pill, " ", base);
            var r = rows.left(pill, "[", bracket_st, buf);
            if (w >= 2) {
                _ = buf.setString(pill.right() - 1, y, "]", 1, bracket_st);
                r = .init(r.x, y, r.width -| 1, 1);
            }
            if (chip.removable and r.width >= 2) {
                _ = buf.setString(r.right() - 2, y, " ×", 2, bracket_st);
                r = .init(r.x, y, r.width - 2, 1);
            }
            if (chip.active and self.show_check and r.width >= 2) {
                r = rows.left(r, "✓ ", base, buf);
            }
            rows.cut(r, chip.label, base, buf);

            x = x +| w +| step_gap;
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "chip list wraps pills, toggles and removes" {
    var chips: ChipList = .{
        .chips = &.{
            .{ .label = "spicy", .active = true, .removable = true },
            .{ .label = "vegan", .active = false },
            .{ .label = "broth", .active = true },
        },
    };
    try expectRender(
        testing.allocator,
        24,
        2,
        chips,
        \\[✓ spicy ×] [vegan]
        \\[✓ broth]
        ,
    );
    try testing.expect(chips.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(usize, 0), chips.takeRequest().?.toggle);
    try testing.expect(chips.handleKey(.{ .code = .delete }));
    try testing.expectEqual(@as(usize, 0), chips.takeRequest().?.remove);
    try expectRender(testing.allocator, 0, 0, chips, "");
    try expectRender(testing.allocator, 1, 1, ChipList{}, "N");
}

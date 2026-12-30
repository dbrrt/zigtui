//! `DurationInput`: segmented days, hours, minutes, and seconds editor driven
//! by arrow steps, digits, or mouse clicks.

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

pub const DurationField = enum {
    days,
    hours,
    minutes,
    seconds,

    pub fn unitSeconds(self: DurationField) u64 {
        return switch (self) {
            .days => 86_400,
            .hours => 3_600,
            .minutes => 60,
            .seconds => 1,
        };
    }

    pub fn suffix(self: DurationField) u8 {
        return switch (self) {
            .days => 'd',
            .hours => 'h',
            .minutes => 'm',
            .seconds => 's',
        };
    }
};

pub const DurationInput = struct {
    total_seconds: u64 = 0,
    max_seconds: u64 = 365 * 86_400,
    active: DurationField = .minutes,
    show_days: bool = true,
    show_seconds: bool = true,
    changed: bool = false,
    focused: bool = true,
    style: Style = .{},
    accent_style: Style = Style.default.withFg(.cyan).withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Whether the duration changed since the last check, once.
    pub fn takeChanged(self: *DurationInput) bool {
        defer self.changed = false;
        return self.changed;
    }

    fn visibleFields(self: DurationInput, out: *[4]DurationField) []const DurationField {
        var n: usize = 0;
        if (self.show_days) {
            out[n] = .days;
            n += 1;
        }
        out[n] = .hours;
        n += 1;
        out[n] = .minutes;
        n += 1;
        if (self.show_seconds) {
            out[n] = .seconds;
            n += 1;
        }
        return out[0..n];
    }

    fn effectiveActive(self: DurationInput) DurationField {
        if (self.active == .days and !self.show_days) return .hours;
        if (self.active == .seconds and !self.show_seconds) return .minutes;
        return self.active;
    }

    fn clampedTotal(self: DurationInput) u64 {
        const cap = if (self.max_seconds == 0) 1 else self.max_seconds;
        return @min(self.total_seconds, cap);
    }

    fn fieldValue(self: DurationInput, f: DurationField) u64 {
        const t = self.clampedTotal();
        return switch (f) {
            .days => t / 86_400,
            .hours => if (self.show_days) (t % 86_400) / 3_600 else @min(t / 3_600, 99),
            .minutes => (t % 3_600) / 60,
            .seconds => t % 60,
        };
    }

    fn setFieldValue(self: *DurationInput, f: DurationField, next_val: u64) void {
        const cap = if (self.max_seconds == 0) 1 else self.max_seconds;
        const cur = self.fieldValue(f);
        const unit = f.unitSeconds();
        const max_field: u64 = switch (f) {
            .days => 99,
            .hours => if (self.show_days) 23 else 99,
            .minutes, .seconds => 59,
        };
        const target = @min(next_val, max_field);
        const base = self.clampedTotal() -| (cur *| unit);
        self.total_seconds = @min(base +| (target *| unit), cap);
        self.changed = true;
    }

    /// Left/Right switches segment, Up/Down adjusts, and `0`-`9` types digits.
    pub fn handleKey(self: *DurationInput, key: Key) bool {
        if (!self.focused) return false;
        var list_buf: [4]DurationField = undefined;
        const fields = self.visibleFields(&list_buf);
        const cur_field = self.effectiveActive();
        var idx: usize = 0;
        for (fields, 0..) |f, i| {
            if (f == cur_field) idx = i;
        }

        if (key.is(.left) or key.matches('h', .{})) {
            if (idx > 0) self.active = fields[idx - 1];
            return true;
        }
        if (key.is(.right) or key.matches('l', .{}) or key.is(.tab)) {
            if (idx + 1 < fields.len) self.active = fields[idx + 1];
            return true;
        }
        if (key.is(.up) or key.matches('k', .{})) {
            const unit = cur_field.unitSeconds();
            const cap = if (self.max_seconds == 0) 1 else self.max_seconds;
            self.total_seconds = @min(self.clampedTotal() +| unit, cap);
            self.changed = true;
            return true;
        }
        if (key.is(.down) or key.matches('j', .{})) {
            self.total_seconds = self.clampedTotal() -| cur_field.unitSeconds();
            self.changed = true;
            return true;
        }
        if (key.is(.backspace) or key.is(.delete)) {
            self.setFieldValue(cur_field, 0);
            return true;
        }
        switch (key.code) {
            .char => |cp| if (cp >= '0' and cp <= '9' and key.mods == (Key.Mods{})) {
                const digit: u64 = cp - '0';
                const shifted = (self.fieldValue(cur_field) % 10) * 10 + digit;
                self.setFieldValue(cur_field, shifted);
                return true;
            },
            else => {},
        }
        return false;
    }

    /// Clicking a segment focuses it; scroll wheel steps its value.
    pub fn handleMouse(self: *DurationInput, event: MouseEvent, area: Rect) bool {
        if (area.isEmpty() or !area.contains(.{ .x = event.col, .y = event.row }) or event.row != area.y) return false;
        var list_buf: [4]DurationField = undefined;
        const fields = self.visibleFields(&list_buf);

        if (event.action == .scroll_up) {
            const cur = self.effectiveActive();
            const cap = if (self.max_seconds == 0) 1 else self.max_seconds;
            self.total_seconds = @min(self.clampedTotal() +| cur.unitSeconds(), cap);
            self.changed = true;
            return true;
        }
        if (event.action == .scroll_down) {
            const cur = self.effectiveActive();
            self.total_seconds = self.clampedTotal() -| cur.unitSeconds();
            self.changed = true;
            return true;
        }
        if (event.action != .press or event.button != .left) return false;

        var x = area.x;
        for (fields) |f| {
            // Each segment renders as `[00u]` when active or ` 00u ` (5 cells) + 1 gap.
            if (event.col >= x and event.col < x +| 5) {
                self.active = f;
                return true;
            }
            x +|= 6;
        }
        return false;
    }

    pub fn render(self: DurationInput, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);

        var list_buf: [4]DurationField = undefined;
        const fields = self.visibleFields(&list_buf);
        const cur = self.effectiveActive();
        var rest = rows.rowRect(area, 0);

        for (fields, 0..) |f, i| {
            if (rest.isEmpty()) break;
            const is_active = self.focused and f == cur;
            const val = @min(self.fieldValue(f), 99);
            const seg_st = if (is_active)
                self.selected_style.over(self.style)
            else
                self.accent_style.over(self.style);
            const unit_st = if (is_active) seg_st else self.meta_style.over(self.style);

            var num_buf: [8]u8 = undefined;
            const num = std.fmt.bufPrint(&num_buf, "{d:0>2}", .{val}) catch "00";
            const open_ch: []const u8 = if (is_active) "[" else " ";
            const close_ch: []const u8 = if (is_active) "]" else " ";

            rest = rows.left(rest, open_ch, unit_st, buf);
            rest = rows.left(rest, num, seg_st, buf);
            rest = rows.left(rest, &.{f.suffix()}, unit_st, buf);
            rest = rows.left(rest, close_ch, unit_st, buf);
            if (i + 1 < fields.len) rest = rows.left(rest, ":", self.meta_style.over(self.style), buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "duration input formats segments and handles arrow and digit edits" {
    var input: DurationInput = .{
        .total_seconds = 5_430,
        .show_days = false,
        .active = .minutes,
    };
    try expectRender(testing.allocator, 20, 1, input, " 01h :[30m]: 30s ");
    try testing.expect(input.handleKey(.{ .code = .up }));
    try testing.expect(input.takeChanged());
    try testing.expectEqual(@as(u64, 5_490), input.total_seconds);
    try expectRender(testing.allocator, 20, 1, input, " 01h :[31m]: 30s ");
    try expectRender(testing.allocator, 0, 0, input, "");
    try expectRender(testing.allocator, 1, 1, input, " ");
}

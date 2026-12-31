//! `ExceptionCard`: unhandled panic/exception banner displaying type, message,
//! unwind depth, and catchpoint toggle.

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

pub const ExceptionSeverity = enum {
    panic,
    signal_trap,
    thrown,
};

pub const ExceptionCard = struct {
    exc_type: []const u8 = "IntegerOverflow",
    severity: ExceptionSeverity = .panic,
    message: []const u8 = "attempt to add with overflow",
    location: []const u8 = "src/main.zig:42:17",
    unwind_depth: u16 = 6,
    catch_on_throw: bool = true,
    jump_requested: bool = false,
    show_location: bool = true,
    show_header: bool = true,
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    panic_danger_style: Style = Style.default.withFg(.red).withBold(),
    trap_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    catch_success_style: Style = Style.default.withFg(.green).withBold(),
    loc_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn severityBadge(s: ExceptionSeverity) []const u8 {
        return switch (s) {
            .panic => "[! PANIC] ",
            .signal_trap => "[! TRAP]  ",
            .thrown => "[! THROW] ",
        };
    }

    pub fn takeJump(self: *ExceptionCard) bool {
        const j = self.jump_requested;
        self.jump_requested = false;
        return j;
    }

    pub fn handleKey(self: *ExceptionCard, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('c', .{})) {
            self.catch_on_throw = !self.catch_on_throw;
            return true;
        }
        if (key.matches('l', .{})) {
            self.show_location = !self.show_location;
            return true;
        }
        if (key.is(.enter) or key.matches('g', .{})) {
            self.jump_requested = true;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *ExceptionCard, event: MouseEvent, area: Rect) bool {
        if (area.isEmpty() or !area.contains(event.position())) return false;
        if (event.isLeft(.press)) {
            self.jump_requested = true;
            return true;
        }
        return false;
    }

    pub fn render(self: ExceptionCard, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);
        const sev_st = switch (self.severity) {
            .panic => self.panic_danger_style.over(self.style),
            .signal_trap, .thrown => self.trap_warning_style.over(self.style),
        };
        const cat_st = if (self.catch_on_throw) self.catch_success_style.over(self.style) else meta;
        const loc_st = self.loc_info_style.over(self.style);

        var cur_y: u16 = 0;
        if (self.show_header and cur_y < area.height) {
            var hdr = rows.rowRect(area, cur_y);
            _ = buf.setCell(
                hdr.x,
                hdr.y,
                if (self.focused) "◆" else " ",
                if (self.focused) self.selected_style.over(self.style) else self.style,
            );
            if (hdr.width > 2) {
                hdr = .init(hdr.x + 2, hdr.y, hdr.width - 2, 1);
                hdr = rows.rightFmt(hdr, 6, "unwind:{d}f", .{self.unwind_depth}, meta, buf);
                hdr = rows.left(hdr, severityBadge(self.severity), sev_st, buf);
                rows.cut(hdr, self.exc_type, self.header_style.over(self.style), buf);
            }
            cur_y += 1;
        }

        if (cur_y < area.height) {
            var mr = rows.rowRect(area, cur_y);
            mr = rows.right(
                mr,
                if (self.catch_on_throw) " [catch:✓]" else " [catch:·]",
                6,
                cat_st,
                buf,
            );
            mr = rows.left(mr, "  Msg: ", meta, buf);
            rows.cut(mr, self.message, self.label_style.over(self.style), buf);
            cur_y += 1;
        }

        if (self.show_location and self.location.len > 0 and cur_y < area.height) {
            var lr = rows.rowRect(area, cur_y);
            lr = rows.left(lr, "  At:  ", meta, buf);
            rows.cut(lr, self.location, loc_st, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "exception card toggles catchpoint and triggers jump to fault site" {
    var ec: ExceptionCard = .{
        .exc_type = "IntegerOverflow",
        .message = "salinity ppm overflowed u16",
        .location = "src/brine.zig:88:14",
        .unwind_depth = 7,
    };
    try testing.expect(ec.handleKey(.{ .code = .{ .char = 'c' } }));
    try testing.expect(!ec.catch_on_throw);
    try testing.expect(ec.handleKey(.{ .code = .{ .char = 'g' } }));
    try testing.expect(ec.takeJump());
    try testing.expect(ec.handleKey(.{ .code = .{ .char = 'l' } }));
    try testing.expect(!ec.show_location);
    try testing.expect(ec.handleMouse(.{ .col = 4, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 3)));
    try testing.expect(ec.takeJump());
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 3));
    defer buf.deinit();
    ec.render(.init(0, 0, 56, 3), &buf);
    try expectRender(testing.allocator, 0, 0, ec, "");
    try expectRender(testing.allocator, 1, 1, ExceptionCard{}, "◆");
}

//! `InputDevicesList`: keyboards, pointers, gamepads, and touchscreens
//! (`evdev`/HID) displaying polling rate, repeat settings, and live key state.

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

pub const HidDeviceKind = enum {
    keyboard,
    pointer,
    gamepad,
    touchscreen,
};

pub const HidInputRow = struct {
    event_node: []const u8,
    device_name: []const u8,
    kind: HidDeviceKind = .keyboard,
    poll_hz: u16 = 1000,
    live_keys: []const u8 = "",
    grabbed: bool = false,
};

pub const InputDevicesList = struct {
    title: []const u8 = "Input Devices (evdev/HID)",
    devices: []const HidInputRow = &.{},
    selected: usize = 0,
    test_grab_requested: ?usize = null,
    show_poll_hz: bool = true,
    show_live_state: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No evdev/HID input nodes attached",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    active_success_style: Style = Style.default.withFg(.green).withBold(),
    grabbed_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    kind_info_style: Style = Style.default.withFg(.cyan),
    live_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn kindTag(k: HidDeviceKind) []const u8 {
        return switch (k) {
            .keyboard => "KBD",
            .pointer => "PTR",
            .gamepad => "PAD",
            .touchscreen => "TCH",
        };
    }

    pub fn grabbedCount(self: InputDevicesList) usize {
        var count: usize = 0;
        for (self.devices) |d| {
            if (d.grabbed) count += 1;
        }
        return count;
    }

    pub fn takeTestGrab(self: *InputDevicesList) ?usize {
        const req = self.test_grab_requested;
        self.test_grab_requested = null;
        return req;
    }

    pub fn handleKey(self: *InputDevicesList, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('p', .{})) {
            self.show_poll_hz = !self.show_poll_hz;
            return true;
        }
        if (key.matches('l', .{})) {
            self.show_live_state = !self.show_live_state;
            return true;
        }
        const n = self.devices.len;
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
        if (key.is(.enter) or key.matches('g', .{})) {
            self.test_grab_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *InputDevicesList, event: MouseEvent, area: Rect) bool {
        const n = self.devices.len;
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
            if (next == cur) self.test_grab_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: InputDevicesList, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.devices.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const act_st = self.active_success_style.over(self.style);
        const grb_st = self.grabbed_warning_style.over(self.style);
        const knd_st = self.kind_info_style.over(self.style);
        const liv_st = self.live_accent_style.over(self.style);
        const grabs = self.grabbedCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} nodes ({d} grab)",
                .{ n, grabs },
                if (grabs > 0) grb_st else act_st,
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
            const d = self.devices[idx];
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

            if (self.show_live_state and d.live_keys.len > 0) {
                rem = rows.rightFmt(rem, 6, " [{s}]", .{d.live_keys}, liv_st, buf);
            }

            if (self.show_poll_hz) {
                rem = rows.rightFmt(
                    rem,
                    6,
                    " {d}Hz{s}",
                    .{ d.poll_hz, if (d.grabbed) "!" else "" },
                    if (d.grabbed) grb_st else act_st,
                    buf,
                );
            }

            rem = rows.left(rem, kindTag(d.kind), knd_st, buf);
            rem = rows.left(rem, " ", meta, buf);
            rem = rows.left(rem, d.event_node, meta, buf);
            rem = rows.left(rem, " ", meta, buf);

            rows.cut(
                rem,
                d.device_name,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "input devices list reports grabbed nodes and toggles poll hz and live state" {
    var idl: InputDevicesList = .{
        .devices = &.{
            .{ .event_node = "ev0", .device_name = "Bump-Bar", .kind = .keyboard, .poll_hz = 1000, .live_keys = "F4", .grabbed = true },
            .{ .event_node = "ev2", .device_name = "POS-Touch", .kind = .touchscreen, .poll_hz = 240, .live_keys = "TAP" },
        },
    };
    try testing.expectEqual(@as(usize, 1), idl.grabbedCount());
    try testing.expect(idl.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), idl.selected);
    try testing.expect(idl.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), idl.takeTestGrab());
    try testing.expect(idl.handleKey(.{ .code = .{ .char = 'p' } }));
    try testing.expect(!idl.show_poll_hz);
    try testing.expect(idl.handleKey(.{ .code = .{ .char = 'l' } }));
    try testing.expect(!idl.show_live_state);
    try testing.expect(idl.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), idl.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    idl.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, idl, "");
    try expectRender(testing.allocator, 1, 1, InputDevicesList{}, "N");
}

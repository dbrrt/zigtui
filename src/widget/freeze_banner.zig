//! `FreezeBanner`: deploy-window lock strip displaying active change-freeze
//! policy, exception approvers, and emergency break-glass override key.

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

pub const FreezeBanner = struct {
    policy_name: []const u8 = "Dinner-Rush Deploy Freeze",
    window_label: []const u8 = "Fri 18:00-23:00 UTC",
    reason: []const u8 = "Peak table-ordering SLA guard",
    approvers: []const []const u8 = &.{ "@sre-lead", "@vp-eng" },
    locked: bool = true,
    override_requested: bool = false,
    show_window: bool = true,
    show_reason: bool = true,
    show_approvers: bool = true,
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    open_success_style: Style = Style.default.withFg(.green).withBold(),
    freeze_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    override_danger_style: Style = Style.default.withFg(.red).withBold(),
    approver_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn takeOverride(self: *FreezeBanner) bool {
        const o = self.override_requested;
        self.override_requested = false;
        return o;
    }

    pub fn handleKey(self: *FreezeBanner, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('o', .{}) or key.is(.enter)) {
            self.override_requested = true;
            return true;
        }
        if (key.matches('l', .{})) {
            self.locked = !self.locked;
            return true;
        }
        if (key.matches('w', .{})) {
            self.show_window = !self.show_window;
            return true;
        }
        if (key.matches('r', .{})) {
            self.show_reason = !self.show_reason;
            return true;
        }
        if (key.matches('a', .{})) {
            self.show_approvers = !self.show_approvers;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *FreezeBanner, event: MouseEvent, area: Rect) bool {
        if (area.isEmpty() or !area.contains(event.position())) return false;
        if (event.isLeft(.press)) {
            self.override_requested = true;
            return true;
        }
        return false;
    }

    pub fn render(self: FreezeBanner, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);

        const opn_st = self.open_success_style.over(self.style);
        const frz_st = self.freeze_warning_style.over(self.style);
        const ovr_st = self.override_danger_style.over(self.style);
        const app_st = self.approver_info_style.over(self.style);
        const meta = self.meta_style.over(self.style);

        var r0 = rows.rowRect(area, 0);
        if (self.locked) {
            r0 = rows.right(r0, " [o:OVERRIDE]", 6, ovr_st, buf);
        } else {
            r0 = rows.right(r0, " [DEPLOY OK]", 6, opn_st, buf);
        }
        if (self.show_window) {
            r0 = rows.rightFmt(r0, 6, " {s}", .{self.window_label}, meta, buf);
        }
        r0 = rows.left(
            r0,
            if (self.focused) "◆ " else "  ",
            if (self.focused) self.selected_style.over(self.style) else meta,
            buf,
        );
        r0 = rows.left(
            r0,
            if (self.locked) "[■FREEZE] " else "[✓OPEN]   ",
            if (self.locked) frz_st else opn_st,
            buf,
        );
        rows.cut(r0, self.policy_name, self.header_style.over(self.style), buf);

        var next_row: u16 = 1;
        if (next_row < area.height and self.show_reason) {
            var r1 = rows.rowRect(area, next_row);
            next_row += 1;
            r1 = rows.left(r1, "  Policy: ", meta, buf);
            rows.cut(r1, self.reason, self.label_style.over(self.style), buf);
        }

        if (next_row < area.height and self.show_approvers) {
            var r2 = rows.rowRect(area, next_row);
            r2 = rows.left(r2, "  Exception approvers: ", meta, buf);
            for (self.approvers, 0..) |ap, idx| {
                if (idx > 0) r2 = rows.left(r2, " · ", meta, buf);
                r2 = rows.left(r2, ap, app_st, buf);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "freeze banner triggers break glass override and toggles policy sections" {
    var fb: FreezeBanner = .{};
    try testing.expect(fb.handleKey(.{ .code = .{ .char = 'o' } }));
    try testing.expect(fb.takeOverride());
    try testing.expect(fb.handleKey(.{ .code = .{ .char = 'l' } }));
    try testing.expect(!fb.locked);
    try testing.expect(fb.handleKey(.{ .code = .{ .char = 'w' } }));
    try testing.expect(!fb.show_window);
    try testing.expect(fb.handleKey(.{ .code = .{ .char = 'r' } }));
    try testing.expect(!fb.show_reason);
    try testing.expect(fb.handleKey(.{ .code = .{ .char = 'a' } }));
    try testing.expect(!fb.show_approvers);
    try testing.expect(fb.handleMouse(.{ .col = 4, .row = 0, .button = .left, .action = .press }, .init(0, 0, 56, 3)));
    try testing.expect(fb.takeOverride());
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 3));
    defer buf.deinit();
    fb.render(.init(0, 0, 56, 3), &buf);
    try expectRender(testing.allocator, 0, 0, fb, "");
    try expectRender(testing.allocator, 1, 1, FreezeBanner{}, "◆");
}

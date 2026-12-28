//! `Wizard`: a task in steps, each checked before the next.
//!
//! ```zig
//! fn check(self: *Model, step: usize) ?[]const u8 {
//!     return if (step == 0 and self.name.text().len == 0) "Enter a name" else null;
//! }
//! if (self.wizard.handleKey(key, self, Model.check)) return .none;
//! if (self.wizard.takeFinished()) try self.save();
//! ```
//!
//! Draw the inputs of step `current` in `bodyArea`.

const stepper = @import("stepper.zig");
const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const geometry = @import("../geometry.zig");
const rich = @import("../rich.zig");
const style_mod = @import("../style.zig");
const text = @import("../text.zig");

const Buffer = buffer_mod.Buffer;
const Content = rich.Content;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const Wizard = struct {
    steps: []const stepper.Step,
    current: usize = 0,
    /// What is wrong with this step.
    error_message: []const u8 = "",
    finished: bool = false,
    /// Whether the buttons have the focus.
    focused: bool = false,
    on_back: bool = false,
    back_label: []const u8 = "Back",
    next_label: []const u8 = "Next",
    finish_label: []const u8 = "Finish",
    /// How the steps look. Its own steps are not used.
    stepper: stepper.Stepper = .{ .steps = &.{} },
    button_style: Style = .{},
    selected_style: Style = Style.default.withReverse(),
    disabled_style: Style = Style.default.withDim(),
    error_style: Style = Style.default.withFg(.red),

    pub fn isLast(self: *const Wizard) bool {
        return self.current +| 1 >= self.steps.len;
    }

    /// Whether all steps were done, once.
    pub fn takeFinished(self: *Wizard) bool {
        defer self.finished = false;
        return self.finished;
    }

    /// Goes on if `check(context, step)` finds nothing wrong. Otherwise
    /// keeps the message that it returned.
    pub fn next(self: *Wizard, context: anytype, comptime check: fn (@TypeOf(context), usize) ?[]const u8) void {
        self.error_message = check(context, self.current) orelse "";
        if (self.error_message.len > 0) return;
        if (self.isLast()) self.finished = true else self.current += 1;
    }

    pub fn back(self: *Wizard) void {
        self.error_message = "";
        self.current -|= 1;
        if (self.current == 0) self.on_back = false;
    }

    /// PageDown and PageUp go to the next step and back. While the buttons
    /// have the focus, Left and Right choose one and Enter presses it.
    /// Returns whether the key was consumed. Offer it to the inputs first.
    pub fn handleKey(self: *Wizard, key: Key, context: anytype, comptime check: fn (@TypeOf(context), usize) ?[]const u8) bool {
        if (key.mods.ctrl or key.mods.alt) return false;
        switch (key.code) {
            .page_down => self.next(context, check),
            .page_up => self.back(),
            .left => {
                if (!self.focused or self.current == 0) return false;
                self.on_back = true;
            },
            .right => {
                if (!self.focused) return false;
                self.on_back = false;
            },
            .enter => {
                if (!self.focused) return false;
                if (self.on_back) self.back() else self.next(context, check);
            },
            else => return false,
        }
        return true;
    }

    /// A left press on a button presses it. Returns whether the event was
    /// consumed.
    pub fn handleMouse(self: *Wizard, event: MouseEvent, area: Rect, context: anytype, comptime check: fn (@TypeOf(context), usize) ?[]const u8) bool {
        if (!event.isLeft(.press)) return false;
        const at = self.buttons(area);
        if (at[1].contains(event.position())) {
            self.next(context, check);
        } else if (at[0].contains(event.position()) and self.current > 0) {
            self.back();
        } else return false;
        return true;
    }

    fn head(self: *const Wizard) stepper.Stepper {
        var out = self.stepper;
        out.steps = self.steps;
        out.current = self.current;
        return out;
    }

    /// For the inputs of the current step.
    pub fn bodyArea(self: *const Wizard, area: Rect) Rect {
        const top = self.head().height() + 1;
        // A blank row, the message and the buttons.
        const height = area.height -| (top + 3);
        return .init(area.x, area.y + @min(top, area.height), area.width, height);
    }

    fn nextLabel(self: *const Wizard) []const u8 {
        return if (self.isLast()) self.finish_label else self.next_label;
    }

    fn buttons(self: *const Wizard, area: Rect) [2]Rect {
        const wide = [2]u16{ text.width(self.back_label) + 4, text.width(self.nextLabel()) + 4 };
        if (area.height == 0) return .{ .{}, .{} };
        const y = area.bottom() - 1;
        const x1 = area.right() -| wide[1];
        return .{
            area.intersection(.init(x1 -| (wide[0] + 1), y, wide[0], 1)),
            area.intersection(.init(x1, y, wide[1], 1)),
        };
    }

    /// Draws all but the inputs.
    pub fn render(self: Wizard, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        const at = self.buttons(area);
        const top = self.head();
        if (area.height > top.height()) top.render(.init(area.x, area.y, area.width, top.height()), buf);
        if (area.height > top.height() + 2) (Content{ .text = self.error_message }).draw(.init(area.x, area.bottom() - 2, area.width, 1), buf, self.error_style, .right, "…");
        for (at, [_][]const u8{ self.back_label, self.nextLabel() }, [_]bool{ true, false }) |box, label, is_back| {
            const st = if (is_back and self.current == 0) self.disabled_style else if (self.focused and self.on_back == is_back) self.selected_style else self.button_style;
            var x = box.x;
            for ([_][]const u8{ "[ ", label, " ]" }) |part| x = buf.setString(x, box.y, part, box.right() -| x, st);
        }
    }
};

test "a step has to be right before the next" {
    const testing = std.testing;
    const Model = struct {
        name: []const u8 = "",

        fn check(self: *const @This(), step: usize) ?[]const u8 {
            return if (step == 0 and self.name.len == 0) "Enter a name" else null;
        }
    };
    var model: Model = .{};
    var wizard: Wizard = .{ .steps = &.{ .{ .label = "Name" }, .{ .label = "Pay" } }, .focused = true };
    const context: *const Model = &model;
    try testing.expect(wizard.handleKey(.{ .code = .enter }, context, Model.check));
    try testing.expectEqual(0, wizard.current);
    const area: Rect = .init(0, 0, 30, 7);
    var buf = try Buffer.init(testing.allocator, area);
    defer buf.deinit();
    wizard.render(area, &buf);
    try testing.expectEqualStrings("E", buf.getCell(18, 5).bytes());
    try testing.expectEqualStrings("[", buf.getCell(22, 6).bytes());
    try testing.expect(wizard.bodyArea(area).bottom() <= 5);
    model.name = "Kim";
    try testing.expect(wizard.handleMouse(.{ .col = 24, .row = 6, .button = .left, .action = .press }, area, context, Model.check));
    try testing.expectEqual(1, wizard.current);
    _ = wizard.handleKey(.{ .code = .left }, context, Model.check);
    _ = wizard.handleKey(.{ .code = .enter }, context, Model.check);
    try testing.expectEqual(0, wizard.current);
    for (0..2) |_| _ = wizard.handleKey(.{ .code = .page_down }, context, Model.check);
    try testing.expect(wizard.takeFinished());
    try testing.expect(!wizard.takeFinished());
    for (0..14) |w| for (0..7) |h| {
        var small = try Buffer.init(testing.allocator, .init(0, 0, @intCast(w), @intCast(h)));
        defer small.deinit();
        wizard.render(small.area, &small);
    };
}

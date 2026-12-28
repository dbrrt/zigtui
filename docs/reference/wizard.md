# Wizard

`Wizard`: a task in steps, each checked before the next.

```zig
fn check(self: *Model, step: usize) ?[]const u8 {
    return if (step == 0 and self.name.text().len == 0) "Enter a name" else null;
}
if (self.wizard.handleKey(key, self, Model.check)) return .none;
if (self.wizard.takeFinished()) try self.save();
```

Draw the inputs of step `current` in `bodyArea`.

![Wizard](../screenshots/wizard.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawWizard(s: *Stage) !void {
    const wizard = try s.keep(@as(zui.Wizard, .{ .steps = &.{ .{ .label = "Table" }, .{ .label = "Guests" }, .{ .label = "Confirm" } }, .current = 1, .focused = true, .error_message = "At least one guest" }));
    try s.show(wizard, s.area);
    _ = try s.on(wizard.bodyArea(s.area), zui.Paragraph{ .content = "How many guests?\n0" });
}
```

## Reference

From [`src/widget/wizard.zig`](../../src/widget/wizard.zig).

```zig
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

    pub fn isLast(self: *const Wizard) bool;

    /// Whether all steps were done, once.
    pub fn takeFinished(self: *Wizard) bool;

    /// Goes on if `check(context, step)` finds nothing wrong. Otherwise
    /// keeps the message that it returned.
    pub fn next(self: *Wizard, context: anytype, comptime check: fn (@TypeOf(context), usize) ?[]const u8) void;

    pub fn back(self: *Wizard) void;

    /// PageDown and PageUp go to the next step and back. While the buttons
    /// have the focus, Left and Right choose one and Enter presses it.
    /// Returns whether the key was consumed. Offer it to the inputs first.
    pub fn handleKey(self: *Wizard, key: Key, context: anytype, comptime check: fn (@TypeOf(context), usize) ?[]const u8) bool;

    /// A left press on a button presses it. Returns whether the event was
    /// consumed.
    pub fn handleMouse(self: *Wizard, event: MouseEvent, area: Rect, context: anytype, comptime check: fn (@TypeOf(context), usize) ?[]const u8) bool;

    /// For the inputs of the current step.
    pub fn bodyArea(self: *const Wizard, area: Rect) Rect;

    /// Draws all but the inputs.
    pub fn render(self: Wizard, area: Rect, buf: *Buffer) void;
};
```

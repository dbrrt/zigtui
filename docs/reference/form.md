# Form

`FormOf`: labels, focus, validation and submitting for a set of inputs.

```zig
const Order = zui.FormOf(enum { name, email, send });
form: Order = .{ .fields = .init(.{
    .name = .{ .label = "Name", .required = true },
    .email = .{ .label = "Email" },
    .send = .{},
}) },
name: zui.TextInput, email: zui.TextInput, send: zui.Button,

const rules = [_]Order.Rule(Model){
    .{ .field = .name, .message = "Enter a name", .ok = nameIsSet },
    .{ .field = .email, .message = "Not an address", .ok = emailIsValid },
};
```

In `update`, call `handleKey` for Tab, then pass the key on to the input
of `form.focus.current`, then `check`. `submit` says whether all is well,
and else goes to the first field that is not. In `view`, call `place` and
`render`, and draw each input in `inputArea`.

A rule can take time, such as asking a server whether a name is taken.
Give it a `value` in place of `ok`, and run the check in a task:

```zig
.{ .field = .name, .message = "That name is taken", .value = nameText },
...
_ = self.form.check(self, &rules);
if (self.form.takeCheck()) |_| {
    self.asked.set(self.name.text()); // a copy, because the user types on
    return .start(&self.asked, askServer);
}
...
.message => |is_free| {
    self.form.finishCheck(.name, is_free);
    if (self.form.waiting and self.form.submit(self, &rules)) self.send();
},
```

![Form](../screenshots/form.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawForm(s: *Stage) !void {
    const Order = zui.FormOf(enum { name, email, send });
    const form = try s.keep(@as(Order, .{ .fields = .init(.{
        .name = .{ .label = "Name", .required = true },
        .email = .{ .label = "Email", .error_message = "Not an address" },
        .send = .{},
    }) }));
    if (s.first) {
        form.gap = 0;
        form.focus.set(.email);
        form.place(s.area);
    }
    try s.show(form, s.area);
    const line = Style.default.withUnderline();
    for ([_]Rect{ form.inputArea(.name, s.area), form.inputArea(.email, s.area) }, [_][]const u8{ "Kim", "kim@home" }) |area, value| {
        s.buf.fill(area, " ", line);
        _ = s.buf.setString(area.x, area.y, value, area.width, line);
    }
    _ = try s.on(form.inputArea(.send, s.area), zui.Button{ .label = "Send" });
}
```

## Reference

From [`src/widget/form.zig`](../../src/widget/form.zig).

```zig
pub fn FormOf(comptime Name: type) type {
    return struct {
        /// Label, help and size of each field. `check` sets the messages.
        fields: std.EnumArray(Name, Field) = .initFill(.{}),
        focus: FocusOf(Name) = .{},
        /// Blank rows between fields.
        gap: u16 = 1,
        /// First visible row, when the form is higher than its area.
        scroll: u16 = 0,
        /// Fields that were left, and so may show that something is wrong.
        touched: std.EnumSet(Name) = .initEmpty(),
        invalid: std.EnumSet(Name) = .initEmpty(),
        /// Fields whose value still has to go through a check that takes time.
        unsettled: std.EnumSet(Name) = .initEmpty(),
        slow: std.EnumArray(Name, Slow) = .initFill(.{}),
        /// The form was submitted, and only such checks are left. Submit it
        /// again after `finishCheck`. Changing a value they are for ends it.
        waiting: bool = false,
        /// Shown in place of the help while a check runs.
        checking_text: []const u8 = "Checking…",

        /// Something that must hold. `ok` gets the whole model, so it can
        /// compare fields.
        ///
        /// With a `value`, the rule holds once a check of that value says so,
        /// see `takeCheck`. An empty value is not checked. A field can have
        /// one such rule. Put it after the others of the field, so that only
        /// values that pass those are checked.
        pub fn Rule(comptime Model: type) type {
            return struct {
                field: Name,
                message: []const u8,
                ok: *const fn (*const Model) bool = always,
                value: ?*const fn (*const Model) []const u8 = null,
            };
        }

        /// Runs the rules. The first one of a field that fails gives its
        /// message, once the field was left or the form submitted. Returns
        /// whether all hold, which is not so while a value is unchecked.
        pub fn check(self: *Self, model: anytype, rules: anytype) bool;

        /// A field whose value should be checked now, with a task. That is
        /// once the user has left it or submitted, and never twice at a time
        /// for the same field. Call it after `check`, until it returns null.
        pub fn takeCheck(self: *Self) ?Name;

        /// Takes in the result of a check. It is dropped when the value has
        /// changed meanwhile, and `takeCheck` then asks for the new one. Call
        /// `check` or `submit` after it.
        pub fn finishCheck(self: *Self, name: Name, holds: bool) void;

        pub fn isChecking(self: *const Self, name: Name) bool;

        /// Checks everything, shows every message, and goes to the first
        /// field with one. Returns whether the form is valid. When it is not
        /// known yet, that is false and `waiting` is set.
        pub fn submit(self: *Self, model: anytype, rules: anytype) bool;

        /// Forgets what was touched, for an empty form.
        pub fn reset(self: *Self) void;

        /// Tab and Shift-Tab go through the fields. Returns whether the key
        /// was consumed. Call `check` after it.
        pub fn handleKey(self: *Self, key: Key) bool;

        /// A left press goes to the field under it. Returns that field, to
        /// pass the press on to its input.
        pub fn handleMouse(self: *Self, event: MouseEvent) ?Name;

        /// Rows of the whole form.
        pub fn height(self: *const Self) u16;

        /// Where a field goes, or an empty area when it is not entirely
        /// visible.
        pub fn fieldArea(self: *const Self, name: Name, area: Rect) Rect;

        pub fn inputArea(self: *const Self, name: Name, area: Rect) Rect;

        /// Scrolls to the current field, and notes where the inputs are for
        /// clicks. Call it in `view` before `render`.
        pub fn place(self: *Self, area: Rect) void;

        /// Draws the labels, help and messages.
        pub fn render(self: Self, area: Rect, buf: *Buffer) void;
    };
}

/// Whether there is more than blanks.
pub fn isFilled(content: []const u8) bool;

/// Whether this looks like an email address: something, an @, and a name
/// with a dot in it. Only sending a message to it can tell for sure.
pub fn isEmail(content: []const u8) bool;
```

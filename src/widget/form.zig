//! `FormOf`: labels, focus, validation and submitting for a set of inputs.
//!
//! ```zig
//! const Order = zui.FormOf(enum { name, email, send });
//! form: Order = .{ .fields = .init(.{
//!     .name = .{ .label = "Name", .required = true },
//!     .email = .{ .label = "Email" },
//!     .send = .{},
//! }) },
//! name: zui.TextInput, email: zui.TextInput, send: zui.Button,
//!
//! const rules = [_]Order.Rule(Model){
//!     .{ .field = .name, .message = "Enter a name", .ok = nameIsSet },
//!     .{ .field = .email, .message = "Not an address", .ok = emailIsValid },
//! };
//! ```
//!
//! In `update`, call `handleKey` for Tab, then pass the key on to the input
//! of `form.focus.current`, then `check`. `submit` says whether all is well,
//! and else goes to the first field that is not. In `view`, call `place` and
//! `render`, and draw each input in `inputArea`.

const Field = @import("field.zig").Field;
const FocusOf = @import("../focus.zig").FocusOf;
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

pub fn FormOf(comptime Name: type) type {
    const names = std.enums.values(Name);
    return struct {
        const Self = @This();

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

        /// Something that must hold. `ok` gets the whole model, so it can
        /// compare fields.
        pub fn Rule(comptime Model: type) type {
            return struct {
                field: Name,
                message: []const u8,
                ok: *const fn (*const Model) bool,
            };
        }

        /// Runs the rules. The first one of a field that fails gives its
        /// message, once the field was left or the form submitted. Returns
        /// whether all hold.
        pub fn check(self: *Self, model: anytype, rules: anytype) bool {
            self.invalid = .initEmpty();
            for (names) |name| self.fields.getPtr(name).error_message = null;
            for (rules) |rule| {
                if (self.invalid.contains(rule.field) or rule.ok(model)) continue;
                self.invalid.insert(rule.field);
                if (self.touched.contains(rule.field)) self.fields.getPtr(rule.field).error_message = rule.message;
            }
            return self.invalid.count() == 0;
        }

        /// Checks everything, shows every message, and goes to the first
        /// field with one. Returns whether the form is valid.
        pub fn submit(self: *Self, model: anytype, rules: anytype) bool {
            self.touched = .initFull();
            if (self.check(model, rules)) return true;
            for (names) |name| {
                if (!self.invalid.contains(name)) continue;
                self.focus.set(name);
                break;
            }
            return false;
        }

        /// Forgets what was touched, for an empty form.
        pub fn reset(self: *Self) void {
            self.touched = .initEmpty();
            self.invalid = .initEmpty();
            self.focus.set(names[0]);
            self.scroll = 0;
            for (names) |name| self.fields.getPtr(name).error_message = null;
        }

        /// Tab and Shift-Tab go through the fields. Returns whether the key
        /// was consumed. Call `check` after it.
        pub fn handleKey(self: *Self, key: Key) bool {
            const before = self.focus.current;
            if (!self.focus.handleKey(key)) return false;
            self.touched.insert(before);
            return true;
        }

        /// A left press goes to the field under it. Returns that field, to
        /// pass the press on to its input.
        pub fn handleMouse(self: *Self, event: MouseEvent) ?Name {
            const before = self.focus.current;
            const name = self.focus.handleMouse(event) orelse return null;
            if (name != before) self.touched.insert(before);
            return name;
        }

        /// A field always has room for a message, so that nothing moves when
        /// one appears.
        fn rowsOf(self: *const Self, name: Name) u16 {
            var field = self.fields.get(name);
            const bare = field.label.len == 0 and field.help.len == 0;
            if (field.error_message == null and !bare) field.error_message = " ";
            return field.height();
        }

        /// Rows of the whole form.
        pub fn height(self: *const Self) u16 {
            var h: u16 = 0;
            for (names) |name| h +|= self.rowsOf(name) +| self.gap;
            return h -| self.gap;
        }

        /// Where a field goes, or an empty area when it is not entirely
        /// visible.
        pub fn fieldArea(self: *const Self, name: Name, area: Rect) Rect {
            var top: u32 = 0;
            for (names) |other| {
                const h = self.rowsOf(other);
                if (other == name) {
                    if (top < self.scroll or top - self.scroll + h > area.height) return .{};
                    return .init(area.x, area.y + @as(u16, @intCast(top - self.scroll)), area.width, h);
                }
                top += @as(u32, h) + self.gap;
            }
            unreachable;
        }

        pub fn inputArea(self: *const Self, name: Name, area: Rect) Rect {
            const own = self.fieldArea(name, area);
            return if (own.isEmpty()) .{} else self.fields.get(name).inputArea(own);
        }

        /// Scrolls to the current field, and notes where the inputs are for
        /// clicks. Call it in `view` before `render`.
        pub fn place(self: *Self, area: Rect) void {
            var top: u16 = 0;
            for (names) |name| {
                const h = self.rowsOf(name);
                if (name == self.focus.current) {
                    if (top < self.scroll or h >= area.height) {
                        self.scroll = top;
                    } else if (top +| h > self.scroll +| area.height) self.scroll = (top +| h) - area.height;
                }
                top +|= h +| self.gap;
            }
            self.scroll = @min(self.scroll, self.height() -| area.height);
            for (names) |name| self.focus.place(name, self.inputArea(name, area));
        }

        /// Draws the labels, help and messages.
        pub fn render(self: Self, area: Rect, buf: *Buffer) void {
            for (names) |name| {
                const own = self.fieldArea(name, area);
                if (!own.isEmpty()) self.fields.get(name).render(own, buf);
            }
        }
    };
}

/// Whether there is more than blanks.
pub fn isFilled(content: []const u8) bool {
    return std.mem.trim(u8, content, " \t\r\n").len > 0;
}

/// Whether this looks like an email address: something, an @, and a name
/// with a dot in it. Only sending a message to it can tell for sure.
pub fn isEmail(content: []const u8) bool {
    const at = std.mem.lastIndexOfScalar(u8, content, '@') orelse return false;
    const host = content[at + 1 ..];
    if (at == 0 or std.mem.indexOfAny(u8, content, " \t\r\n") != null) return false;
    const dot = std.mem.lastIndexOfScalar(u8, host, '.') orelse return false;
    return dot > 0 and dot + 1 < host.len and std.mem.indexOf(u8, host, "..") == null;
}

const testing = std.testing;

const Sample = struct {
    name: []const u8 = "",
    from: u8 = 5,
    to: u8 = 3,

    const Form = FormOf(enum { name, to, send });
    const rules = [_]Form.Rule(Sample){
        .{ .field = .name, .message = "Enter a name", .ok = hasName },
        .{ .field = .to, .message = "Ends before it starts", .ok = inOrder },
    };
    fn hasName(self: *const Sample) bool {
        return isFilled(self.name);
    }
    fn inOrder(self: *const Sample) bool {
        return self.from <= self.to;
    }
};

test "messages appear after leaving a field, and submit goes to the first problem" {
    var model: Sample = .{};
    var form: Sample.Form = .{ .fields = .init(.{ .name = .{ .label = "Name" }, .to = .{ .label = "To", .help = "hour" }, .send = .{} }) };
    try testing.expect(!form.check(&model, &Sample.rules));
    try testing.expectEqual(null, form.fields.get(.name).error_message);
    try testing.expect(form.handleKey(.{ .code = .tab }));
    _ = form.check(&model, &Sample.rules);
    try testing.expectEqualStrings("Enter a name", form.fields.get(.name).error_message.?);
    try testing.expectEqual(null, form.fields.get(.to).error_message);

    model.name = "Kim";
    try testing.expect(!form.submit(&model, &Sample.rules));
    try testing.expectEqual(.to, form.focus.current);
    try @import("../testing.zig").expectRender(testing.allocator, 22, 9, form, "Name\n\n\n\nTo\n\nEnds before it starts");
    model.to = 6;
    try testing.expect(form.submit(&model, &Sample.rules));
    form.reset();
    try testing.expectEqual(.name, form.focus.current);
}

test "a form scrolls to its current field" {
    var form: Sample.Form = .{ .fields = .init(.{ .name = .{ .label = "Name" }, .to = .{ .label = "To" }, .send = .{} }) };
    const area: Rect = .init(0, 0, 10, 5);
    try testing.expectEqual(9, form.height());
    form.place(area);
    try testing.expectEqual(Rect.init(0, 1, 10, 1), form.inputArea(.name, area));
    try testing.expect(form.inputArea(.to, area).isEmpty());
    form.focus.set(.send);
    form.place(area);
    try testing.expectEqual(4, form.scroll);
    try testing.expectEqual(Rect.init(0, 1, 10, 1), form.inputArea(.to, area));
    try testing.expectEqual(.to, form.handleMouse(.{ .col = 2, .row = 1, .button = .left, .action = .press }));
    try testing.expect(form.touched.contains(.send));
}

test "what counts as an email address" {
    for ([_][]const u8{ "a@b.co", "first.last+tag@mail.example.org" }) |good| try testing.expect(isEmail(good));
    for ([_][]const u8{ "", "a", "@b.co", "a@b", "a@.co", "a@b.", "a b@c.de", "a@b..co" }) |bad| try testing.expect(!isEmail(bad));
}

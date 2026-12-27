//! Focus management for forms.
//!
//! Input widgets each carry a `focused` flag but nothing coordinates
//! them; `Focus` is that coordinator. It is just a wrapping index, so it
//! stays out of the way of heterogeneous field types:
//!
//! ```zig
//! _ = self.focus.handleKey(key);            // Tab / Shift-Tab
//! self.name.focused = self.focus.isAt(0);
//! self.pass.focused = self.focus.isAt(1);
//! if (self.focus.isAt(0) and try self.name.handleKey(key)) return .none;
//! ```

const std = @import("std");
const event_mod = @import("event.zig");
const geometry = @import("geometry.zig");

const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Position = geometry.Position;
const Rect = geometry.Rect;

pub const Focus = struct {
    /// Number of focusable fields.
    count: usize,
    /// Index of the focused field.
    index: usize = 0,
    /// Wrap from the last field back to the first.
    wrap: bool = true,

    pub fn init(count: usize) Focus {
        return .{ .count = count };
    }

    pub fn isAt(self: Focus, i: usize) bool {
        return self.index == i;
    }

    pub fn next(self: *Focus) void {
        if (self.count == 0) return;
        if (self.index + 1 < self.count) {
            self.index += 1;
        } else if (self.wrap) {
            self.index = 0;
        }
    }

    pub fn previous(self: *Focus) void {
        if (self.count == 0) return;
        if (self.index > 0) {
            self.index -= 1;
        } else if (self.wrap) {
            self.index = self.count - 1;
        }
    }

    pub fn set(self: *Focus, i: usize) void {
        if (self.count == 0) return;
        self.index = @min(i, self.count - 1);
    }

    pub fn isLast(self: Focus) bool {
        return self.count > 0 and self.index + 1 == self.count;
    }

    /// Moves focus on Tab and Shift-Tab. Returns whether the key was
    /// consumed, so callers can offer it to the focused field first.
    pub fn handleKey(self: *Focus, key: Key) bool {
        if (!key.is(.tab)) return false;
        if (key.mods.shift) self.previous() else self.next();
        return true;
    }
};

/// Focus by field name instead of by number.
///
/// `Field` is an enum whose names match the inputs on your model. A field
/// that one of them misses does not compile:
///
/// ```zig
/// const Field = enum { name, email, submit };
/// focus: zui.FocusOf(Field) = .{},
/// name: zui.TextInput, email: zui.TextInput, submit: zui.Button,
///
/// self.focus.sync(self);                    // sets every `focused` flag
/// self.focus.place(.name, area);            // in `view`, for clicks
/// _ = self.focus.handleMouse(mouse);        // in `update`
/// ```
pub fn FocusOf(comptime Field: type) type {
    const fields = std.enums.values(Field);
    return struct {
        const Self = @This();

        current: Field = fields[0],
        /// Fields that Tab and clicks pass over.
        disabled: std.EnumSet(Field) = .initEmpty(),
        areas: std.EnumArray(Field, Rect) = .initFill(.{}),

        pub fn isAt(self: Self, field: Field) bool {
            return self.current == field;
        }

        pub fn set(self: *Self, field: Field) void {
            self.current = field;
        }

        pub fn next(self: *Self) void {
            self.step(1);
        }

        pub fn previous(self: *Self) void {
            self.step(fields.len - 1);
        }

        fn step(self: *Self, by: usize) void {
            var i = std.mem.indexOfScalar(Field, fields, self.current).?;
            for (fields) |_| {
                i = (i + by) % fields.len;
                if (self.disabled.contains(fields[i])) continue;
                self.current = fields[i];
                return;
            }
        }

        /// Moves on Tab and Shift-Tab. Returns whether the key was consumed.
        pub fn handleKey(self: *Self, key: Key) bool {
            if (!key.is(.tab)) return false;
            if (key.mods.shift) self.previous() else self.next();
            return true;
        }

        /// Notes where a field was drawn. Call it from `view`.
        pub fn place(self: *Self, field: Field, area: Rect) void {
            self.areas.set(field, area);
        }

        /// The field drawn at a position. Of overlapping ones, the last.
        pub fn fieldAt(self: *const Self, pos: Position) ?Field {
            var i = fields.len;
            while (i > 0) {
                i -= 1;
                if (self.areas.get(fields[i]).contains(pos)) return fields[i];
            }
            return null;
        }

        /// A left press focuses the field under it. Returns that field, so
        /// the press can be passed on to it.
        pub fn handleMouse(self: *Self, event: MouseEvent) ?Field {
            if (!event.isLeft(.press)) return null;
            const field = self.fieldAt(event.position()) orelse return null;
            if (self.disabled.contains(field)) return null;
            self.current = field;
            return field;
        }

        /// Sets the `focused` flag of the inputs of the same names on
        /// `model`, a pointer.
        pub fn sync(self: *const Self, model: anytype) void {
            inline for (fields) |field| {
                @field(model, @tagName(field)).focused = self.current == field;
            }
        }
    };
}

/// A stack of popups, dialogs and menus over the base view. It decides who
/// gets an event. `Id` is an enum with one name per layer.
///
/// ```zig
/// switch (self.layers.route(event)) {
///     .layer => |id| switch (id) { .menu => ..., .confirm => ... },
///     .outside => |id| self.layers.close(id),   // clicked next to it
///     .base => ...,
/// }
/// ```
pub fn Layers(comptime Id: type) type {
    const capacity = std.enums.values(Id).len;
    return struct {
        const Self = @This();

        stack: [capacity]Layer = undefined,
        len: usize = 0,

        const Layer = struct { id: Id, area: Rect = .{}, modal: bool };

        pub const Route = union(enum) {
            /// This layer gets the event.
            layer: Id,
            /// A mouse event outside this modal layer. Nothing below gets it.
            outside: Id,
            /// No layer wants it.
            base,
        };

        /// Puts a layer on top, moving it there if it is open already. A
        /// modal one keeps all input from what is below it.
        pub fn open(self: *Self, id: Id, options: struct { modal: bool = true }) void {
            self.close(id);
            self.stack[self.len] = .{ .id = id, .modal = options.modal };
            self.len += 1;
        }

        pub fn close(self: *Self, id: Id) void {
            for (self.stack[0..self.len], 0..) |layer, i| {
                if (layer.id != id) continue;
                std.mem.copyForwards(Layer, self.stack[i..], self.stack[i + 1 .. self.len]);
                self.len -= 1;
                return;
            }
        }

        pub fn isOpen(self: *const Self, id: Id) bool {
            for (self.stack[0..self.len]) |layer| {
                if (layer.id == id) return true;
            }
            return false;
        }

        pub fn top(self: *const Self) ?Id {
            return if (self.len == 0) null else self.stack[self.len - 1].id;
        }

        /// The open layers in the order to draw them, bottom first.
        pub fn at(self: *const Self, i: usize) ?Id {
            return if (i < self.len) self.stack[i].id else null;
        }

        /// Notes where a layer was drawn. Call it from `view`.
        pub fn place(self: *Self, id: Id, area: Rect) void {
            for (self.stack[0..self.len]) |*layer| {
                if (layer.id == id) layer.area = area;
            }
        }

        /// Who gets this event. `event` is a `zui.Event`, or the model's own
        /// kind of it.
        pub fn route(self: *const Self, event: anytype) Route {
            var i = self.len;
            while (i > 0) {
                i -= 1;
                const layer = self.stack[i];
                switch (event) {
                    .mouse => |mouse| {
                        if (layer.area.contains(mouse.position())) return .{ .layer = layer.id };
                        if (layer.modal) return .{ .outside = layer.id };
                    },
                    .key, .paste => return .{ .layer = layer.id },
                    else => return .base,
                }
            }
            return .base;
        }
    };
}

const testing = std.testing;

test "focus wraps in both directions" {
    var focus = Focus.init(3);
    try testing.expect(focus.isAt(0));

    focus.next();
    focus.next();
    try testing.expect(focus.isAt(2));
    try testing.expect(focus.isLast());

    focus.next();
    try testing.expect(focus.isAt(0));
    focus.previous();
    try testing.expect(focus.isAt(2));
}

test "wrap can be disabled so focus clamps" {
    var focus = Focus{ .count = 2, .wrap = false };
    focus.next();
    focus.next();
    try testing.expect(focus.isAt(1));
    focus.previous();
    focus.previous();
    try testing.expect(focus.isAt(0));
}

test "tab and shift-tab move focus" {
    var focus = Focus.init(3);

    try testing.expect(focus.handleKey(.{ .code = .tab }));
    try testing.expect(focus.isAt(1));

    try testing.expect(focus.handleKey(.{ .code = .tab, .mods = .{ .shift = true } }));
    try testing.expect(focus.isAt(0));

    // Anything else is left alone.
    try testing.expect(!focus.handleKey(.{ .code = .{ .char = 'a' } }));
}

test "an empty focus ring is inert" {
    var focus = Focus.init(0);
    focus.next();
    focus.previous();
    focus.set(5);
    try testing.expectEqual(@as(usize, 0), focus.index);
    try testing.expect(!focus.isLast());
}

test "set clamps to the last field" {
    var focus = Focus.init(3);
    focus.set(99);
    try testing.expect(focus.isAt(2));
}

test "focus by name skips disabled fields and follows clicks" {
    const Field = enum { name, email, submit };
    const Input = struct { focused: bool = false };
    var form: struct { name: Input = .{}, email: Input = .{}, submit: Input = .{} } = .{};
    var focus: FocusOf(Field) = .{};

    focus.disabled.insert(.email);
    try testing.expect(focus.handleKey(.{ .code = .tab }));
    try testing.expect(focus.isAt(.submit));
    focus.sync(&form);
    try testing.expect(form.submit.focused and !form.name.focused);
    focus.next();
    focus.previous();
    try testing.expect(focus.isAt(.submit));

    focus.place(.name, .init(0, 0, 5, 1));
    focus.place(.email, .init(0, 1, 5, 1));
    const press: MouseEvent = .{ .col = 2, .row = 0, .button = .left, .action = .press };
    try testing.expectEqual(.name, focus.handleMouse(press));
    var on_disabled = press;
    on_disabled.row = 1;
    try testing.expectEqual(null, focus.handleMouse(on_disabled));
    try testing.expect(focus.isAt(.name));

    focus.disabled = .initFull();
    focus.next();
    try testing.expect(focus.isAt(.name));
}

test "layers route input to the one on top" {
    const Event = event_mod.Event;
    var layers: Layers(enum { menu, tip, confirm }) = .{};
    const key: Event = .{ .key = .{ .code = .enter } };
    try testing.expectEqual(.base, layers.route(key));

    layers.open(.menu, .{});
    layers.open(.tip, .{ .modal = false });
    layers.place(.menu, .init(0, 0, 4, 4));
    layers.place(.tip, .init(6, 0, 4, 1));
    try testing.expectEqual(.tip, layers.top());
    try testing.expectEqual(.tip, layers.route(key).layer);

    var click: MouseEvent = .{ .col = 1, .row = 1, .button = .left, .action = .press };
    // The tip lets it through to the menu.
    try testing.expectEqual(.menu, layers.route(Event{ .mouse = click }).layer);
    click.col = 20;
    try testing.expectEqual(.menu, layers.route(Event{ .mouse = click }).outside);
    try testing.expectEqual(.base, layers.route(@as(Event, .tick)));

    layers.open(.menu, .{});
    try testing.expectEqual(2, layers.len);
    try testing.expectEqual(.menu, layers.at(1));
    layers.close(.menu);
    layers.close(.confirm);
    try testing.expect(!layers.isOpen(.menu) and layers.isOpen(.tip));
}

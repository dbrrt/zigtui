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

const Key = event_mod.Key;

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

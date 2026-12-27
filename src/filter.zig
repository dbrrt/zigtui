//! `Filter`: a short text typed to narrow down a list, kept inline so that
//! widgets using it need no allocator.

const std = @import("std");
const event_mod = @import("event.zig");
const txt = @import("text.zig");

const Key = event_mod.Key;

pub const Filter = struct {
    bytes: [64]u8 = undefined,
    len: usize = 0,

    pub fn text(self: *const Filter) []const u8 {
        return self.bytes[0..self.len];
    }

    pub fn clear(self: *Filter) void {
        self.len = 0;
    }

    /// Letters add to the filter and Backspace takes one away. Returns
    /// whether the key was consumed.
    pub fn handleKey(self: *Filter, key: Key) bool {
        if (key.mods.ctrl or key.mods.alt) return false;
        switch (key.code) {
            .char => |cp| {
                var encoded: [4]u8 = undefined;
                const n = std.unicode.utf8Encode(cp, &encoded) catch return false;
                if (self.len + n > self.bytes.len) return true;
                @memcpy(self.bytes[self.len..][0..n], encoded[0..n]);
                self.len += n;
            },
            .backspace => self.len = txt.prevBoundary(self.text(), self.len),
            else => return false,
        }
        return true;
    }

    /// Whether `candidate` contains the filter, in either case for ASCII
    /// letters. An empty filter matches everything.
    pub fn matches(self: *const Filter, candidate: []const u8) bool {
        if (self.len == 0) return true;
        if (candidate.len < self.len) return false;
        for (0..candidate.len - self.len + 1) |i| {
            if (std.ascii.eqlIgnoreCase(candidate[i..][0..self.len], self.text())) return true;
        }
        return false;
    }
};

test "a filter matches anywhere, in either case" {
    var filter: Filter = .{};
    try std.testing.expect(filter.matches("anything"));
    for ("Me") |c| _ = filter.handleKey(.{ .code = .{ .char = c } });
    try std.testing.expect(filter.matches("raMEn"));
    try std.testing.expect(!filter.matches("m"));
    try std.testing.expect(!filter.matches("pho"));
    _ = filter.handleKey(.{ .code = .backspace });
    try std.testing.expectEqualStrings("M", filter.text());
    for (0..99) |_| try std.testing.expect(filter.handleKey(.{ .code = .{ .char = 'é' } }));
    try std.testing.expect(std.unicode.utf8ValidateSlice(filter.text()));
}

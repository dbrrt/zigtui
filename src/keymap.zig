//! `Keymap`: named actions bound to keys.
//!
//! One table drives both what a key does and what the help says:
//!
//! ```zig
//! const Action = enum { quit, save };
//! const keymap: zui.Keymap(Action) = .{ .bindings = &.{
//!     .{ .action = .quit, .keys = &.{ "q", "ctrl+c" }, .description = "quit" },
//!     .{ .action = .save, .keys = &.{"ctrl+s"}, .description = "save" },
//! } };
//!
//! if (keymap.find(key)) |action| switch (action) { ... }
//! (zui.KeyHints{ .hints = keymap.hints(&storage) }).render(area, buf);
//! ```

const std = @import("std");
const event_mod = @import("event.zig");
const key_hints = @import("widget/key_hints.zig");

const Command = @import("widget/command_palette.zig").Command;
const HelpItem = @import("widget/help_overlay.zig").HelpItem;
const Hint = key_hints.Hint;
const Key = event_mod.Key;

/// Reads a key such as `q`, `ctrl+s`, `shift+tab`, `f5` or `alt+enter`.
/// Returns null when it names no key.
pub fn parseChord(name: []const u8) ?Key {
    var mods: Key.Mods = .{};
    var rest = name;
    while (true) {
        inline for (.{ "ctrl", "alt", "shift" }) |mod| {
            if (std.mem.startsWith(u8, rest, mod ++ "+") and rest.len > mod.len + 1) {
                @field(mods, mod) = true;
                rest = rest[mod.len + 1 ..];
                break;
            }
        } else break;
    }

    const named = std.StaticStringMap(Key.Code).initComptime(.{
        .{ "enter", .enter },         .{ "tab", .tab },
        .{ "backspace", .backspace }, .{ "escape", .escape },
        .{ "esc", .escape },          .{ "up", .up },
        .{ "down", .down },           .{ "left", .left },
        .{ "right", .right },         .{ "home", .home },
        .{ "end", .end },             .{ "pageup", .page_up },
        .{ "pagedown", .page_down },  .{ "insert", .insert },
        .{ "delete", .delete },       .{ "space", Key.Code{ .char = ' ' } },
    });
    if (named.get(rest)) |code| return .{ .code = code, .mods = mods };

    if (rest.len >= 2 and rest[0] == 'f') {
        const n = std.fmt.parseInt(u8, rest[1..], 10) catch return null;
        return if (n >= 1 and n <= 24) .{ .code = .{ .f = n }, .mods = mods } else null;
    }

    if (rest.len == 0) return null;
    const len = std.unicode.utf8ByteSequenceLength(rest[0]) catch return null;
    if (len != rest.len) return null;
    const cp = std.unicode.utf8Decode(rest) catch return null;
    return .{ .code = .{ .char = cp }, .mods = mods };
}

/// The name of a key, as `parseChord` reads it. `out` needs 32 bytes.
pub fn chordName(key: Key, out: []u8) []const u8 {
    var w: std.Io.Writer = .fixed(out);
    writeChord(key, &w) catch {};
    return w.buffered();
}

fn writeChord(key: Key, w: *std.Io.Writer) !void {
    inline for (.{ "ctrl", "alt", "shift" }) |mod| {
        if (@field(key.mods, mod)) try w.writeAll(mod ++ "+");
    }
    switch (key.code) {
        .char => |cp| {
            if (cp == ' ') return w.writeAll("space");
            var encoded: [4]u8 = undefined;
            const n = std.unicode.utf8Encode(cp, &encoded) catch return;
            try w.writeAll(encoded[0..n]);
        },
        .f => |n| try w.print("f{d}", .{n}),
        .page_up => try w.writeAll("pageup"),
        .page_down => try w.writeAll("pagedown"),
        inline else => |_, tag| try w.writeAll(@tagName(tag)),
    }
}

pub fn Keymap(comptime Action: type) type {
    return struct {
        bindings: []const Binding,

        const Self = @This();

        pub const Binding = struct {
            action: Action,
            /// Any of these triggers the action. Help shows the first.
            keys: []const []const u8,
            description: []const u8 = "",
            /// Heading this belongs under in longer help.
            group: []const u8 = "",
            /// Leave it out of `hints`.
            hidden: bool = false,
        };

        pub const Problem = struct {
            /// The key as written in the table.
            key: []const u8,
            kind: enum { unknown_key, conflict },
        };

        /// The action bound to `key`. The first binding wins.
        pub fn find(self: Self, key: Key) ?Action {
            for (self.bindings) |binding| {
                for (binding.keys) |name| {
                    const chord = parseChord(name) orelse continue;
                    if (std.meta.eql(chord, key)) return binding.action;
                }
            }
            return null;
        }

        /// The binding of an action, for showing its key elsewhere.
        pub fn bindingOf(self: Self, action: Action) ?Binding {
            for (self.bindings) |binding| {
                if (std.meta.eql(binding.action, action)) return binding;
            }
            return null;
        }

        /// The first key that names nothing or that two actions claim.
        /// Check it in a test, or at compile time.
        pub fn check(self: Self) ?Problem {
            for (self.bindings, 0..) |binding, i| {
                for (binding.keys) |name| {
                    const chord = parseChord(name) orelse
                        return .{ .key = name, .kind = .unknown_key };
                    for (self.bindings[0..i]) |other| {
                        for (other.keys) |taken| {
                            const claimed = parseChord(taken) orelse continue;
                            if (std.meta.eql(claimed, chord))
                                return .{ .key = name, .kind = .conflict };
                        }
                    }
                }
            }
            return null;
        }

        /// Fills `out` with the hints for `KeyHints` or `KeyMenu`. Those
        /// that do not fit are left out.
        pub fn hints(self: Self, out: []Hint) []const Hint {
            var n: usize = 0;
            for (self.bindings) |binding| {
                if (binding.hidden or binding.keys.len == 0) continue;
                if (n == out.len) break;
                out[n] = .{ .key = binding.keys[0], .description = binding.description };
                n += 1;
            }
            return out[0..n];
        }

        /// Fills `out` with every binding for `HelpOverlay`, hidden ones
        /// left out.
        pub fn help(self: Self, out: []HelpItem) []const HelpItem {
            var n: usize = 0;
            for (self.bindings) |binding| {
                if (binding.hidden or binding.keys.len == 0) continue;
                if (n == out.len) break;
                out[n] = .{ .keys = binding.keys, .description = binding.description, .group = binding.group };
                n += 1;
            }
            return out[0..n];
        }

        /// Fills `out` with the actions for `CommandPalette`. The `id` of
        /// each is the number of its enum value.
        pub fn commands(self: Self, out: []Command) []const Command {
            var n: usize = 0;
            for (self.bindings) |binding| {
                if (binding.hidden or binding.description.len == 0) continue;
                if (n == out.len) break;
                out[n] = .{
                    .id = @intFromEnum(binding.action),
                    .name = binding.description,
                    .key = if (binding.keys.len > 0) binding.keys[0] else "",
                    .group = binding.group,
                };
                n += 1;
            }
            return out[0..n];
        }
    };
}

const testing = std.testing;

test "chords parse to what the terminal sends" {
    const cases = .{
        .{ "q", "q" },                 .{ "ctrl+s", "\x13" },
        .{ "shift+tab", "\x1b[Z" },    .{ "alt+x", "\x1bx" },
        .{ "pageup", "\x1b[5~" },      .{ "f5", "\x1b[15~" },
        .{ "ctrl+left", "\x1b[1;5D" },
        .{ "é", "é" },
        .{ "+", "+" },                 .{ "space", " " },
        .{ "esc", "\x1b" },
    };
    inline for (cases) |case|
        try testing.expectEqual(event_mod.parseKey(case[1]).event.?.key, parseChord(case[0]).?);
    for ([_][]const u8{ "", "ctrl+", "nope", "f99", "ab" }) |bad|
        try testing.expectEqual(null, parseChord(bad));
}

const SampleAction = enum { quit, save, help };
const sample: Keymap(SampleAction) = .{ .bindings = &.{
    .{ .action = .quit, .keys = &.{ "q", "ctrl+c" }, .description = "quit" },
    .{ .action = .save, .keys = &.{"ctrl+s"}, .description = "save" },
    .{ .action = .help, .keys = &.{"?"}, .hidden = true },
} };

test "keys find their action" {
    try testing.expectEqual(.quit, sample.find(parseChord("ctrl+c").?));
    try testing.expectEqual(.save, sample.find(parseChord("ctrl+s").?));
    try testing.expectEqual(null, sample.find(parseChord("s").?));
    try testing.expectEqualStrings("?", sample.bindingOf(.help).?.keys[0]);
}

test "conflicts and unknown keys are reported" {
    try testing.expectEqual(null, sample.check());
    const clash: Keymap(SampleAction) = .{ .bindings = &.{
        .{ .action = .quit, .keys = &.{"escape"} },
        .{ .action = .help, .keys = &.{"esc"} },
    } };
    try testing.expectEqual(.conflict, clash.check().?.kind);
    const typo: Keymap(SampleAction) = .{ .bindings = &.{.{ .action = .quit, .keys = &.{"cntrl+q"} }} };
    try testing.expectEqualStrings("cntrl+q", typo.check().?.key);
}

test "hints skip hidden bindings and stop when full" {
    var storage: [4]Hint = undefined;
    const all = sample.hints(&storage);
    try testing.expectEqual(2, all.len);
    try testing.expectEqualStrings("q", all[0].key);
    try testing.expectEqual(1, sample.hints(storage[0..1]).len);
}

test "help and commands come from the same table" {
    var items: [4]HelpItem = undefined;
    try testing.expectEqual(2, sample.help(&items).len);
    var list: [4]Command = undefined;
    const all = sample.commands(&list);
    try testing.expectEqual(2, all.len);
    try testing.expectEqual(SampleAction.save, @as(SampleAction, @enumFromInt(all[1].id)));
    try testing.expectEqualStrings("ctrl+s", all[1].key);
}

test "a key's name reads back as the same key" {
    for ([_][]const u8{ "q", "ctrl+s", "alt+shift+enter", "f12", "space", "pageup", "escape", "é", "ctrl+alt+delete" }) |name| {
        var out: [32]u8 = undefined;
        try std.testing.expectEqualStrings(name, chordName(parseChord(name).?, &out));
    }
}

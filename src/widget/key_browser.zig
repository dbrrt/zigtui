//! `KeyBrowser`: the keys of a key-value store, with their types, how long
//! they live and how big they are. What a key shares with the one above it
//! is dim.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const format = @import("../format.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const StoredKey = struct {
    name: []const u8,
    /// Such as `hash` or `list`.
    type: []const u8 = "string",
    /// Time left, or null when it stays.
    ttl_ms: ?u64 = null,
    bytes: ?u64 = null,
};

pub const KeyBrowser = struct {
    keys: []const StoredKey = &.{},
    /// Ends a part of a key.
    separator: u8 = ':',
    selected: usize = 0,
    offset: usize = 0,
    picked: ?usize = null,
    /// Keys that live no longer than this are marked.
    soon_ms: u64 = 60_000,
    focused: bool = true,
    style: Style = .{},
    type_style: Style = Style.default.withFg(.cyan),
    soon_style: Style = Style.default.withFg(.yellow),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn takePicked(self: *KeyBrowser) ?usize {
        return rows.take(&self.picked);
    }

    /// Enter opens a key, and the left and right keys go to the previous and
    /// next group.
    pub fn handleKey(self: *KeyBrowser, key: Key, area: Rect) bool {
        const n = self.keys.len;
        if (!self.focused or n == 0) return false;
        if (key.is(.left) or key.is(.right)) {
            const from = @min(self.selected, n - 1);
            var to = from;
            if (key.is(.right)) {
                while (to < n and self.sameGroup(to, from)) to += 1;
                if (to == n) return false;
            } else {
                while (to > 0 and self.sameGroup(to - 1, from)) to -= 1;
                if (to == from) {
                    if (to == 0) return false;
                    to -= 1;
                    while (to > 0 and self.sameGroup(to - 1, to)) to -= 1;
                }
            }
            self.selected = to;
            self.offset = rows.viewport(self, n, area.height).reveal(to);
            return true;
        }
        return rows.pickKey(self, key, "picked", n, area.height);
    }

    /// A double click opens a key, and the wheel scrolls.
    pub fn handleMouse(self: *KeyBrowser, event: MouseEvent, area: Rect) bool {
        return rows.pickMouse(self, event, "picked", area, self.keys.len);
    }

    fn group(self: KeyBrowser, i: usize) []const u8 {
        const name = self.keys[i].name;
        return name[0 .. std.mem.indexOfScalar(u8, name, self.separator) orelse name.len];
    }

    fn sameGroup(self: KeyBrowser, a: usize, b: usize) bool {
        return std.mem.eql(u8, self.group(a), self.group(b));
    }

    /// Bytes at the start that are whole parts of the key above.
    fn shared(self: KeyBrowser, i: usize) usize {
        if (i == 0) return 0;
        const a = self.keys[i - 1].name;
        const b = self.keys[i].name;
        const same = std.mem.indexOfDiff(u8, a, b) orelse b.len;
        return if (std.mem.lastIndexOfScalar(u8, b[0..same], self.separator)) |at| at + 1 else 0;
    }

    pub fn render(self: KeyBrowser, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.keys.len == 0) return;
        buf.fill(area, " ", self.style);
        const types = rows.widest(self.keys, "type", 10);
        var it = rows.visible(self, self.keys.len, area);
        while (it.next()) |row| {
            const key = self.keys[row.index];
            const base = rows.start(self, row.rect, row.index == @min(self.selected, self.keys.len - 1), buf);
            const meta = self.meta_style.over(base);
            var a: [32]u8 = undefined;
            var rest = rows.column(row.rect, key.type, types, self.type_style.over(base), buf);
            if (rest.width >= 36) {
                const tail = rows.skip(rest, rest.width - 16);
                rest = rows.first(rest, rest.width - 17);
                const ttl = key.ttl_ms orelse 0;
                const lives = rows.number(tail, if (key.ttl_ms == null) "∞" else format.duration(ttl, &a), 7, if (key.ttl_ms != null and ttl <= self.soon_ms) self.soon_style.over(base) else meta, buf);
                if (key.bytes) |bytes| _ = rows.number(lives, format.size(bytes, &a), 8, base, buf);
            }
            // The first row on screen shows all of its key.
            const cut = if (row.rect.y == area.y) 0 else self.shared(row.index);
            rest = rows.left(rest, key.name[0..cut], meta, buf);
            rows.cut(rest, key.name[cut..], base, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "shared parts, time to live and groups" {
    var browser: KeyBrowser = .{ .keys = &.{
        .{ .name = "menu:soup", .ttl_ms = 9000 },
        .{ .name = "menu:tea", .bytes = 80 },
        .{ .name = "table:7", .type = "hash" },
    } };
    try expectRender(testing.allocator, 44, 3, browser,
        \\string menu:soup                 9s
        \\string menu:tea                   ∞     80 B
        \\hash   table:7                    ∞
    );
    try testing.expectEqual(5, browser.shared(1));
    try testing.expectEqual(0, browser.shared(2));
    const area: Rect = .init(0, 0, 44, 3);
    try testing.expect(browser.handleKey(.{ .code = .right }, area));
    try testing.expectEqual(2, browser.selected);
    try testing.expect(!browser.handleKey(.{ .code = .right }, area));
    try testing.expect(browser.handleKey(.{ .code = .left }, area));
    try testing.expectEqual(0, browser.selected);
}

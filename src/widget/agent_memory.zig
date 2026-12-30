//! `AgentMemory`: facts an agent keeps across sessions, with their kind, pin
//! mark, and keys to edit or forget them.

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

pub const MemoryItem = struct {
    fact: []const u8,
    kind: enum { rule, project, preference, episode } = .project,
    source: []const u8 = "",
    pinned: bool = false,
    age_ms: u64 = 0,
};

pub const AgentMemory = struct {
    memories: []const MemoryItem = &.{},
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    empty_text: []const u8 = "No saved memories",
    focused: bool = true,
    style: Style = .{},
    pin_style: Style = Style.default.withFg(.yellow).withBold(),
    kind_style: Style = Style.default.withFg(.cyan),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = union(enum) { edit: usize, add, toggle_pin: usize, forget: usize };

    /// What the user asked to change, once.
    pub fn takeRequest(self: *AgentMemory) ?Request {
        return rows.take(&self.request);
    }

    /// Enter edits a memory, `n` adds one, `p` pins or unpins, and `x` or
    /// Delete forgets it.
    pub fn handleKey(self: *AgentMemory, key: Key, area: Rect) bool {
        if (!self.focused) return false;
        if (key.matches('n', .{})) {
            self.request = .add;
            return true;
        }
        const n = self.memories.len;
        if (n == 0) return false;
        const at = @min(self.selected, n - 1);
        if (key.is(.enter)) {
            self.request = .{ .edit = at };
        } else if (key.matches('p', .{})) {
            self.request = .{ .toggle_pin = at };
        } else if (key.matches('x', .{}) or key.is(.delete)) {
            self.request = .{ .forget = at };
        } else return rows.handleKey(self, key, n, area.height);
        return true;
    }

    /// Clicking the pin column toggles it, a double click edits, and the wheel
    /// scrolls.
    pub fn handleMouse(self: *AgentMemory, event: MouseEvent, area: Rect) bool {
        const hit = rows.handleMouse(self, event, area, self.memories.len);
        if (hit == .row) {
            if (event.col < area.x +| 2) {
                self.request = .{ .toggle_pin = hit.row };
            } else if (event.clicks == 2) {
                self.request = .{ .edit = hit.row };
            }
        }
        return hit != .none;
    }

    pub fn render(self: AgentMemory, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        if (self.memories.len == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, self.meta_style.over(self.style), buf);
            return;
        }
        var it = rows.visible(self, self.memories.len, area);
        while (it.next()) |row| {
            const mem = self.memories[row.index];
            const base = rows.start(self, row.rect, row.index == @min(self.selected, self.memories.len - 1), buf);
            const meta = self.meta_style.over(base);
            const tag = switch (mem.kind) {
                .rule => "rule",
                .project => "proj",
                .preference => "pref",
                .episode => "epis",
            };
            var rest = rows.left(
                row.rect,
                if (mem.pinned) "★ " else "· ",
                if (mem.pinned) self.pin_style.over(base) else meta,
                buf,
            );
            rest = rows.column(rest, tag, 4, self.kind_style.over(base), buf);
            if (mem.age_ms > 0) {
                var age_buf: [32]u8 = undefined;
                rest = rows.right(rest, format.duration(mem.age_ms, &age_buf), 10, meta, buf);
            }
            if (mem.source.len > 0) rest = rows.right(rest, mem.source, 12, meta, buf);
            rows.cut(rest, mem.fact, base, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "pinned memories, kinds and forgetting" {
    var list: AgentMemory = .{ .memories = &.{
        .{ .fact = "prices are stored in yen integers", .kind = .rule, .pinned = true },
        .{ .fact = "use miso tare for winter bowls", .kind = .preference, .source = "session #12", .age_ms = 7_200_000 },
    } };
    try expectRender(testing.allocator, 56, 2, list,
        \\★ rule prices are stored in yen integers
        \\· pref use miso tare for winter bowls session #12 2h 00m
    );
    const area: Rect = .init(0, 0, 56, 2);
    try testing.expect(list.handleKey(.{ .code = .{ .char = 'p' } }, area));
    try testing.expectEqual(AgentMemory.Request{ .toggle_pin = 0 }, list.takeRequest().?);
    try testing.expect(list.handleKey(.{ .code = .down }, area));
    try testing.expect(list.handleKey(.{ .code = .delete }, area));
    try testing.expectEqual(AgentMemory.Request{ .forget = 1 }, list.takeRequest().?);
    try expectRender(testing.allocator, 0, 0, list, "");
    try expectRender(testing.allocator, 1, 1, AgentMemory{}, "N");
}

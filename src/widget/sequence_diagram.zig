//! `SequenceDiagram`: messages between parties from the top down, each an
//! arrow from the column of one to the column of the other.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");
const text = @import("../text.zig");

const Buffer = buffer_mod.Buffer;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const SequenceMessage = struct {
    /// Indices of `parties`. The same one twice is a note to itself.
    from: usize,
    to: usize,
    label: []const u8 = "",
    kind: enum { call, answer, failed } = .call,
};

pub const SequenceDiagram = struct {
    parties: []const []const u8 = &.{},
    messages: []const SequenceMessage = &.{},
    selected: usize = 0,
    offset: usize = 0,
    focused: bool = true,
    style: Style = .{},
    party_style: Style = Style.default.withBold(),
    line_style: Style = Style.default.withDim(),
    call_style: Style = Style.default.withFg(.blue),
    answer_style: Style = Style.default.withFg(.green),
    failed_style: Style = Style.default.withFg(.red),
    selected_style: Style = Style.default.withReverse(),

    fn list(area: Rect) Rect {
        return rows.below(area, @intFromBool(area.height > 1));
    }

    pub fn handleKey(self: *SequenceDiagram, key: Key, area: Rect) bool {
        return self.focused and rows.handleKey(self, key, self.messages.len, list(area).height);
    }

    /// A click selects, and the wheel scrolls.
    pub fn handleMouse(self: *SequenceDiagram, event: MouseEvent, area: Rect) bool {
        return rows.handleMouse(self, event, list(area), self.messages.len) != .none;
    }

    fn laneWidth(self: SequenceDiagram, area: Rect) u16 {
        return @intCast(@min(area.width / self.parties.len, 40));
    }

    fn center(self: SequenceDiagram, area: Rect, party: usize) u16 {
        const w = self.laneWidth(area);
        return area.x + @as(u16, @intCast(@min(party, self.parties.len - 1))) * w + w / 2;
    }

    pub fn render(self: SequenceDiagram, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.parties.len == 0) return;
        buf.fill(area, " ", self.style);
        const w = self.laneWidth(area);
        if (w < 3) return rows.cut(rows.rowRect(area, 0), "Too narrow", self.line_style.over(self.style), buf);
        const inside = list(area);
        if (inside.height < area.height) for (self.parties, 0..) |name, i| {
            const lane: Rect = .init(area.x + @as(u16, @intCast(i)) * w, area.y, w - 1, 1);
            const width = @min(text.width(name), lane.width);
            const x = std.math.clamp(self.center(area, i) -| width / 2, lane.x, lane.right() - width);
            rows.cut(.init(x, area.y, width, 1), name, self.party_style.over(self.style), buf);
        };
        for (0..inside.height) |k| for (0..self.parties.len) |i| {
            _ = buf.setString(self.center(area, i), rows.rowRect(inside, k).y, "│", 1, self.line_style.over(self.style));
        };
        var it = rows.visible(self, self.messages.len, inside);
        while (it.next()) |row| {
            const message = self.messages[row.index];
            const current = self.focused and row.index == @min(self.selected, self.messages.len - 1);
            const own = (switch (message.kind) {
                .call => self.call_style,
                .answer => self.answer_style,
                .failed => self.failed_style,
            }).over(self.style);
            const st = if (current) self.selected_style.over(own) else own;
            const a = self.center(area, message.from);
            const b = self.center(area, message.to);
            const y = row.rect.y;
            if (a == b) {
                const room = rows.skip(row.rect, a + 2 - area.x);
                rows.cut(rows.left(room, "◂ ", st, buf), message.label, st, buf);
                continue;
            }
            const x = @min(a, b) + 1;
            const line: Rect = .init(x, y, @max(a, b) - x, 1);
            buf.fill(line, if (message.kind == .answer) "╌" else "─", st);
            const head = if (b > a) line.right() - 1 else line.x;
            _ = buf.setString(head, y, if (message.kind == .failed) "╳" else if (b > a) "▶" else "◀", 1, st);
            if (line.width < 5 or message.label.len == 0) continue;
            const label = @min(text.width(message.label), line.width - 4);
            rows.cut(.init(line.x + (line.width - label) / 2, y, label, 1), message.label, st, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "calls, answers and a note" {
    const diagram: SequenceDiagram = .{ .focused = false, .parties = &.{ "guest", "kitchen" }, .messages = &.{
        .{ .from = 0, .to = 1, .label = "soup" },
        .{ .from = 1, .to = 1, .label = "cook" },
        .{ .from = 1, .to = 0, .kind = .answer },
        .{ .from = 0, .to = 1, .kind = .failed },
    } };
    try expectRender(testing.allocator, 32, 5, diagram,
        \\      guest          kitchen
        \\        │─────soup─────▶│
        \\        │               │ ◂ cook
        \\        │◀╌╌╌╌╌╌╌╌╌╌╌╌╌╌│
        \\        │──────────────╳│
    );
}

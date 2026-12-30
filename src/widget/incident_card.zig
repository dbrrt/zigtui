//! `IncidentCard`: one outage, with how bad it is, how far it is, who leads
//! and what happened last.

const std = @import("std");
const Block = @import("block.zig").Block;
const BorderSet = @import("block.zig").BorderSet;
const buffer_mod = @import("../buffer.zig");
const format = @import("../format.zig");
const geometry = @import("../geometry.zig");
const rich = @import("../rich.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const IncidentUpdate = struct {
    time: []const u8,
    author: []const u8 = "",
    text: []const u8,
};

pub const IncidentCard = struct {
    title: []const u8,
    /// 1 is the worst.
    severity: u8 = 3,
    state: State = .investigating,
    elapsed_ms: u64 = 0,
    lead: []const u8 = "",
    affected: []const u8 = "",
    /// The latest first.
    updates: []const IncidentUpdate = &.{},
    borders: BorderSet = .rounded,
    style: Style = .{},
    title_style: Style = Style.default.withBold(),
    urgent_style: Style = Style.default.withFg(.red),
    done_style: Style = Style.default.withFg(.green),
    meta_style: Style = Style.default.withDim(),

    pub const State = enum { investigating, identified, monitoring, resolved };

    pub fn render(self: IncidentCard, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        const resolved = self.state == .resolved;
        const tone = (if (resolved) self.done_style else if (self.severity <= 2) self.urgent_style else self.meta_style).over(self.style);
        const meta = self.meta_style.over(self.style);
        const frame: Block = .{ .borders = self.borders, .style = tone };
        frame.render(area, buf);
        const inside = frame.innerArea(area);
        if (inside.isEmpty()) return;
        buf.fill(inside, " ", self.style);

        var scratch: [32]u8 = undefined;
        var rest = rows.leftFmt(rows.rowRect(inside, 0), "SEV{d} ", .{self.severity}, tone.withBold(), buf);
        rest = rows.right(rest, format.duration(self.elapsed_ms, &scratch), 10, meta, buf);
        rows.cut(rest, self.title, self.title_style.over(self.style), buf);
        if (inside.height > 1) self.renderStates(rows.rowRect(inside, 1), tone, buf);
        if (inside.height > 2) {
            rest = rows.rowRect(inside, 2);
            if (self.lead.len > 0) {
                rest = rows.left(rest, "lead ", meta, buf);
                rest = rows.skip(rows.left(rest, self.lead, self.style, buf), 2);
            }
            if (self.affected.len > 0) rows.cut(rows.left(rest, "affects ", meta, buf), self.affected, self.style, buf);
        }

        var left = rows.below(inside, 4);
        const times = rows.widest(self.updates, "time", 8);
        for (self.updates) |update| {
            if (left.isEmpty()) return;
            const row = rows.rowRect(left, 0);
            const indent = times + 1;
            rows.cut(rows.first(row, times), update.time, meta, buf);
            const column = rows.skip(left, indent);
            if (column.isEmpty()) return;
            const n: rich.Content = .{ .text = update.text };
            var body = column;
            if (update.author.len > 0) {
                rows.cut(rows.rowRect(column, 0), update.author, meta, buf);
                body = rows.below(column, 1);
            }
            n.drawWrapped(body, buf, self.style, .left);
            left = rows.below(left, @as(usize, body.y - left.y) + n.wrappedHeight(body.width));
        }
    }

    fn renderStates(self: IncidentCard, row: Rect, tone: Style, buf: *Buffer) void {
        const states = std.enums.values(State);
        const meta = self.meta_style.over(self.style);
        // The names of the other states only when all of them fit.
        const names = row.width >= 52;
        var rest = row;
        for (states, 0..) |state, i| {
            const done = @intFromEnum(state) < @intFromEnum(self.state) or self.state == .resolved;
            const now = state == self.state;
            if (i > 0) rest = rows.left(rest, if (names) "──" else "─", meta, buf);
            rest = rows.left(rest, if (done) "✓" else if (now) "●" else "○", if (now or done) tone else meta, buf);
            if (now or names) rest = rows.left(rest, @tagName(state), if (now) tone else meta, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "states and updates" {
    const card: IncidentCard = .{
        .title = "No hot water",
        .severity = 1,
        .state = .identified,
        .elapsed_ms = 3_900_000,
        .lead = "Ada",
        .updates = &.{ .{ .time = "12:40", .text = "The boiler is off, a plumber is on the way" }, .{ .time = "12:05", .author = "Grace", .text = "Cold" } },
    };
    try expectRender(testing.allocator, 34, 10, card,
        \\╭────────────────────────────────╮
        \\│SEV1 No hot water         1h 05m│
        \\│✓─●identified─○─○               │
        \\│lead Ada                        │
        \\│                                │
        \\│12:40 The boiler is off, a      │
        \\│      plumber is on the way     │
        \\│12:05 Grace                     │
        \\│      Cold                      │
        \\╰────────────────────────────────╯
    );
}

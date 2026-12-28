//! `MergeView`: two versions of a text brought together, with a choice for
//! each conflict.
//!
//! ```zig
//! var merge = try zui.Merge.init(gpa, base, ours, theirs);
//! var choices: [64]zui.MergeChoice = @splat(.open);
//! view: zui.MergeView = .{ .chunks = merge.chunks, .choices = &choices },
//! ```

const Chunk = @import("../merge.zig").Chunk;
const viewport = @import("../viewport.zig");
const Viewport = viewport.Viewport;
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

/// `both` puts ours before theirs.
pub const MergeChoice = enum { open, ours, theirs, both, base };

pub const MergeView = struct {
    chunks: []const Chunk,
    /// One per conflict, owned by the caller. Conflicts past the end cannot
    /// be settled.
    choices: []MergeChoice,
    /// The conflict that keys act on.
    current: usize = 0,
    /// First visible row.
    offset: usize = 0,
    focused: bool = false,
    ours_name: []const u8 = "ours",
    theirs_name: []const u8 = "theirs",
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    added_style: Style = Style.default.withFg(.green),
    conflict_style: Style = Style.default.withFg(.yellow),
    selected_style: Style = Style.default.withReverse(),
    disabled_style: Style = Style.default.withDim(),
    border_style: Style = Style.default.withDim(),

    pub fn conflictCount(self: *const MergeView) usize {
        var n: usize = 0;
        for (self.chunks) |chunk| n += @intFromBool(chunk.kind == .conflict);
        return n;
    }

    fn choice(self: *const MergeView, conflict: usize) MergeChoice {
        return if (conflict < self.choices.len) self.choices[conflict] else .open;
    }

    /// Conflicts still to settle.
    pub fn openCount(self: *const MergeView) usize {
        var n: usize = 0;
        for (0..self.conflictCount()) |i| n += @intFromBool(self.choice(i) == .open);
        return n;
    }

    /// Writes the merged text. A conflict that is open gets the usual marks.
    pub fn write(self: *const MergeView, w: *std.Io.Writer) std.Io.Writer.Error!void {
        var conflict: usize = 0;
        for (self.chunks) |chunk| switch (chunk.kind) {
            .same, .ours, .both => try lines(w, chunk.ours),
            .theirs => try lines(w, chunk.theirs),
            .conflict => {
                defer conflict += 1;
                switch (self.choice(conflict)) {
                    .open => {
                        try w.print("<<<<<<< {s}\n", .{self.ours_name});
                        try lines(w, chunk.ours);
                        try w.writeAll("=======\n");
                        try lines(w, chunk.theirs);
                        try w.print(">>>>>>> {s}\n", .{self.theirs_name});
                    },
                    .ours => try lines(w, chunk.ours),
                    .theirs => try lines(w, chunk.theirs),
                    .both => {
                        try lines(w, chunk.ours);
                        try lines(w, chunk.theirs);
                    },
                    .base => try lines(w, chunk.base),
                }
            },
        };
    }

    fn lines(w: *std.Io.Writer, all: []const []const u8) std.Io.Writer.Error!void {
        for (all) |line| try w.print("{s}\n", .{line});
    }

    /// Rows of a chunk. A conflict has a heading and its versions beside each
    /// other.
    fn rowsOf(chunk: Chunk) usize {
        return switch (chunk.kind) {
            .same, .ours, .both => chunk.ours.len,
            .theirs => chunk.theirs.len,
            .conflict => 1 + @max(chunk.ours.len, chunk.theirs.len),
        };
    }

    pub fn rowCount(self: *const MergeView) usize {
        var n: usize = 0;
        for (self.chunks) |chunk| n += rowsOf(chunk);
        return n;
    }

    fn rowOf(self: *const MergeView, conflict: usize) usize {
        var row: usize = 0;
        var i: usize = 0;
        for (self.chunks) |chunk| {
            if (chunk.kind == .conflict) {
                if (i == conflict) break;
                i += 1;
            }
            row += rowsOf(chunk);
        }
        return row;
    }

    fn view(self: *const MergeView, area: Rect) Viewport {
        return .{ .total = self.rowCount(), .height = area.height -| 1, .offset = self.offset };
    }

    /// Scrolls to the current conflict, with a little of what is above it.
    pub fn scrollToCurrent(self: *MergeView, area: Rect) void {
        self.offset = @min(self.rowOf(self.current) -| 2, self.view(area).maxOffset());
    }

    /// n and p go to the next and the previous conflict. o takes ours, t
    /// theirs, b both, a the text before either, and u opens it again. Arrows
    /// and paging scroll. Returns whether the key was consumed.
    pub fn handleKey(self: *MergeView, key: Key, area: Rect) bool {
        if (!self.focused or key.mods.ctrl or key.mods.alt) return false;
        if (key.code == .char) {
            const n = self.conflictCount();
            const chosen: MergeChoice = switch (key.code.char) {
                'n', 'p' => |c| {
                    if (c == 'n') self.current = @min(self.current +| 1, n -| 1) else self.current -|= 1;
                    self.scrollToCurrent(area);
                    return true;
                },
                'o' => .ours,
                't' => .theirs,
                'b' => .both,
                'a' => .base,
                'u' => .open,
                else => return false,
            };
            if (self.current < @min(n, self.choices.len)) self.choices[self.current] = chosen;
            return true;
        }
        self.offset = self.view(area).scrolled(Viewport.Move.fromKey(key) orelse return false);
        return true;
    }

    /// A press on one version of a conflict takes it, and the wheel scrolls.
    /// Returns whether the event was consumed.
    pub fn handleMouse(self: *MergeView, event: MouseEvent, area: Rect) bool {
        if (!area.contains(event.position()) or event.row == area.y) return false;
        if (event.scrolled(self.offset, self.view(area).maxOffset())) |offset| {
            self.offset = offset;
            return true;
        }
        if (!event.isLeft(.press)) return false;
        const at = self.offset +| (event.row - area.y - 1);
        var row: usize = 0;
        var conflict: usize = 0;
        for (self.chunks) |chunk| {
            const n = rowsOf(chunk);
            if (at < row + n) {
                if (chunk.kind != .conflict) return false;
                self.current = conflict;
                const left = event.col < area.x + area.width / 2;
                if (at > row and conflict < self.choices.len) self.choices[conflict] = if (left) .ours else .theirs;
                return true;
            }
            row += n;
            conflict += @intFromBool(chunk.kind == .conflict);
        }
        return false;
    }

    pub fn render(self: MergeView, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        const half = area.width / 2;
        (Content{ .text = self.ours_name }).draw(.init(area.x, area.y, half, 1), buf, self.header_style, .left, "…");
        if (half + 2 < area.width) (Content{ .text = self.theirs_name }).draw(.init(area.x + half + 2, area.y, area.width - half - 2, 1), buf, self.header_style, .left, "…");
        const body: Rect = .init(area.x, area.y + 1, area.width, area.height - 1);
        var row: usize = 0;
        var conflict: usize = 0;
        for (self.chunks) |chunk| {
            const n = rowsOf(chunk);
            defer row += n;
            defer conflict += @intFromBool(chunk.kind == .conflict);
            if (row + n <= self.offset) continue;
            if (row >= self.offset +| body.height) return;
            for (@max(row, self.offset)..@min(row + n, self.offset +| body.height)) |r| {
                const line: Rect = .init(body.x, body.y + @as(u16, @intCast(r - self.offset)), body.width, 1);
                if (chunk.kind == .conflict) {
                    self.renderConflict(chunk, conflict, r - row, line, buf);
                } else {
                    const from = if (chunk.kind == .theirs) chunk.theirs else chunk.ours;
                    const st = if (chunk.kind == .same) self.style else self.added_style.over(self.style);
                    const x = buf.setString(line.x, line.y, if (chunk.kind == .same) "  " else "+ ", line.width, st);
                    (Content{ .text = from[r - row] }).draw(.init(x, line.y, line.right() - x, 1), buf, st, .left, "…");
                }
            }
        }
    }

    fn renderConflict(self: MergeView, chunk: Chunk, conflict: usize, row: usize, line: Rect, buf: *Buffer) void {
        const chosen = self.choice(conflict);
        if (row == 0) {
            const here = self.focused and conflict == self.current;
            const st = if (here) self.selected_style.over(self.conflict_style) else self.conflict_style;
            if (here) buf.fill(line, " ", st);
            var scratch: [64]u8 = undefined;
            const state = switch (chosen) {
                .open => "conflict",
                .ours => "ours taken",
                .theirs => "theirs taken",
                .both => "both taken",
                .base => "neither taken",
            };
            const title = std.fmt.bufPrint(&scratch, "{s} {d} of {d}: {s}", .{ if (chosen == .open) "!" else "✓", conflict + 1, self.conflictCount(), state }) catch return;
            _ = buf.setString(line.x, line.y, title, line.width, st);
            return;
        }
        const half = line.width / 2;
        const taken = [2]bool{ chosen == .ours or chosen == .both or chosen == .open, chosen == .theirs or chosen == .both or chosen == .open };
        for ([_][]const []const u8{ chunk.ours, chunk.theirs }, taken, 0..) |from, on, side| {
            if (row > from.len) continue;
            const x = if (side == 0) line.x + 2 else line.x + half + 2;
            const right = if (side == 0) line.x + half else line.right();
            const st = if (!on) self.disabled_style.over(self.style) else if (chosen == .open) self.style else self.added_style.over(self.style);
            if (x < right) (Content{ .text = from[row - 1] }).draw(.init(x, line.y, right - x, 1), buf, st, .left, "…");
        }
        if (half < line.width) _ = buf.setCell(line.x + half, line.y, "│", self.border_style);
    }
};

test "a conflict is settled and written" {
    const testing = std.testing;
    const Merge = @import("../merge.zig").Merge;
    var merge = try Merge.init(testing.allocator, "Menu\nramen 12\nend\n", "Menu\nramen 13\nend\n", "New menu\nramen 14\ntea 3\nend\n");
    defer merge.deinit();
    var choices: [1]MergeChoice = @splat(.open);
    var view: MergeView = .{ .chunks = merge.chunks, .choices = &choices, .focused = true };
    const area: Rect = .init(0, 0, 26, 6);
    try @import("../testing.zig").expectRender(testing.allocator, 26, 6, view,
        \\ours           theirs
        \\! 1 of 1: conflict
        \\  Menu       │ New menu
        \\  ramen 13   │ ramen 14
        \\             │ tea 3
        \\  end
    );
    try testing.expectEqual(1, view.openCount());
    try testing.expect(view.handleMouse(.{ .col = 20, .row = 2, .button = .left, .action = .press }, area));
    var out: [128]u8 = undefined;
    var w: std.Io.Writer = .fixed(&out);
    try view.write(&w);
    try testing.expectEqualStrings("New menu\nramen 14\ntea 3\nend\n", w.buffered());
    _ = view.handleKey(.{ .code = .{ .char = 'u' } }, area);
    w = .fixed(&out);
    try view.write(&w);
    try testing.expect(std.mem.startsWith(u8, w.buffered(), "<<<<<<< ours\nMenu\nramen 13\n=======\n"));
    for (0..8) |width| for (0..6) |h| {
        var buf = try Buffer.init(testing.allocator, .init(0, 0, @intCast(width), @intCast(h)));
        defer buf.deinit();
        view.render(buf.area, &buf);
    };
}

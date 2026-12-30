//! `RebaseTodo`: the commits of an interactive rebase, put in order and given
//! an action each.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const RebaseStep = struct {
    action: Action = .pick,
    id: []const u8,
    subject: []const u8,

    pub const Action = enum { pick, reword, edit, squash, fixup, drop };
};

pub const RebaseTodo = struct {
    /// The oldest first, as git has it. They are changed in place.
    steps: []RebaseStep = &.{},
    selected: usize = 0,
    offset: usize = 0,
    confirmed: bool = false,
    focused: bool = true,
    style: Style = .{},
    action_style: Style = Style.default.withFg(.cyan),
    problem_style: Style = Style.default.withFg(.red),
    id_style: Style = Style.default.withFg(.yellow),
    dropped_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Whether Enter was pressed on a list that git would take, once.
    pub fn takeConfirmed(self: *RebaseTodo) bool {
        defer self.confirmed = false;
        return self.confirmed;
    }

    /// The first step that is melded into the one before it while there is
    /// none.
    pub fn problemAt(self: RebaseTodo) ?usize {
        for (self.steps, 0..) |step, i| switch (step.action) {
            .drop => {},
            .squash, .fixup => return i,
            else => return null,
        };
        return null;
    }

    /// `p`, `r`, `e`, `s`, `f` and `d` set the action, as the first letter in
    /// git does. `K` and `J`, or Up and Down with Alt, move the commit.
    pub fn handleKey(self: *RebaseTodo, key: Key, area: Rect) bool {
        const n = self.steps.len;
        if (!self.focused or n == 0) return false;
        const at = @min(self.selected, n - 1);
        const up = key.matches('K', .{}) or (key.code == .up and key.mods.alt);
        const down = key.matches('J', .{}) or (key.code == .down and key.mods.alt);
        if (up or down) {
            const to = if (up) at -| 1 else @min(at + 1, n - 1);
            std.mem.swap(RebaseStep, &self.steps[at], &self.steps[to]);
            self.selected = to;
            self.offset = rows.viewport(self, n, area.height).reveal(to);
            return true;
        }
        if (key.is(.enter)) {
            if (self.problemAt()) |problem| {
                self.selected = problem;
                self.offset = rows.viewport(self, n, area.height).reveal(problem);
            } else self.confirmed = true;
            return true;
        }
        inline for (@typeInfo(RebaseStep.Action).@"enum".fields) |field| {
            if (key.matches(field.name[0], .{})) {
                self.steps[at].action = @enumFromInt(field.value);
                return true;
            }
        }
        return rows.handleKey(self, key, n, area.height);
    }

    /// A click selects and the wheel scrolls.
    pub fn handleMouse(self: *RebaseTodo, event: MouseEvent, area: Rect) bool {
        return rows.handleMouse(self, event, area, self.steps.len) != .none;
    }

    pub fn render(self: RebaseTodo, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.steps.len == 0) return;
        buf.fill(area, " ", self.style);
        const id_width = rows.widest(self.steps, "id", 12);
        const problem = self.problemAt();
        var it = rows.visible(self, self.steps.len, area);
        while (it.next()) |row| {
            const step = self.steps[row.index];
            const base = rows.start(self, row.rect, row.index == @min(self.selected, self.steps.len - 1), buf);
            const dropped = step.action == .drop;
            const wrong = problem == row.index;
            const st = if (wrong) self.problem_style else if (dropped) self.dropped_style else self.action_style;
            var rest = rows.column(row.rect, @tagName(step.action), 6, st.over(base), buf);
            // Melded commits hang on the one before.
            if (step.action == .squash or step.action == .fixup) rest = rows.left(rest, "╰ ", st.over(base), buf);
            rest = rows.column(rest, step.id, id_width, (if (dropped) self.dropped_style else self.id_style).over(base), buf);
            if (wrong) rest = rows.right(rest, "nothing to meld into", 8, st.over(base), buf);
            rows.cut(rest, step.subject, if (dropped) self.dropped_style.over(base) else base, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "actions, order and a list that git would refuse" {
    var steps = [_]RebaseStep{ .{ .id = "a1", .subject = "Tea" }, .{ .id = "b2", .subject = "Soup" }, .{ .id = "c3", .subject = "Rice" } };
    var todo: RebaseTodo = .{ .steps = &steps, .selected = 1 };
    const area: Rect = .init(0, 0, 20, 3);
    _ = todo.handleKey(.{ .code = .{ .char = 'f' } }, area);
    _ = todo.handleKey(.{ .code = .down }, area);
    _ = todo.handleKey(.{ .code = .{ .char = 'd' } }, area);
    try expectRender(testing.allocator, 20, 3, todo,
        \\pick   a1 Tea
        \\fixup  ╰ b2 Soup
        \\drop   c3 Rice
    );
    _ = todo.handleKey(.{ .code = .up }, area);
    _ = todo.handleKey(.{ .code = .up, .mods = .{ .alt = true } }, area);
    try testing.expectEqualStrings("b2", steps[0].id);
    try testing.expectEqual(0, todo.problemAt());
    _ = todo.handleKey(.{ .code = .enter }, area);
    try testing.expect(!todo.takeConfirmed());
    _ = todo.handleKey(.{ .code = .{ .char = 'p' } }, area);
    _ = todo.handleKey(.{ .code = .enter }, area);
    try testing.expect(todo.takeConfirmed());
}

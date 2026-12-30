//! `CodeActions`: quick fixes and refactorings offered at the cursor, with
//! number keys to pick one right away.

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

pub const CodeAction = struct {
    title: []const u8,
    kind: enum { fix, refactor, extract, source } = .fix,
    preferred: bool = false,
    code: []const u8 = "",
};

pub const CodeActions = struct {
    actions: []const CodeAction = &.{},
    selected: usize = 0,
    offset: usize = 0,
    decision: ?Decision = null,
    focused: bool = true,
    style: Style = .{},
    preferred_style: Style = Style.default.withFg(.yellow).withBold(),
    kind_style: Style = Style.default.withFg(.cyan),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Decision = union(enum) { apply: usize, cancel };

    /// What the user chose, once.
    pub fn takeDecision(self: *CodeActions) ?Decision {
        return rows.take(&self.decision);
    }

    /// `1` through `9` apply an action straight away, Enter applies the
    /// selected one, and Escape dismisses the list.
    pub fn handleKey(self: *CodeActions, key: Key, area: Rect) bool {
        if (!self.focused) return false;
        if (key.is(.escape)) {
            self.decision = .cancel;
            return true;
        }
        const n = self.actions.len;
        if (n == 0) return false;
        if (key.mods == Key.Mods{} and key.code == .char and key.code.char >= '1' and key.code.char <= '9') {
            const pick: usize = @intCast(key.code.char - '1');
            if (pick < n) {
                self.selected = pick;
                self.decision = .{ .apply = pick };
                return true;
            }
        }
        if (key.is(.enter)) {
            self.decision = .{ .apply = @min(self.selected, n - 1) };
            return true;
        }
        return rows.handleKey(self, key, n, area.height);
    }

    /// A click selects, a double click applies, and the wheel scrolls.
    pub fn handleMouse(self: *CodeActions, event: MouseEvent, area: Rect) bool {
        const hit = rows.handleMouse(self, event, area, self.actions.len);
        if (hit == .row and event.clicks == 2) self.decision = .{ .apply = hit.row };
        return hit != .none;
    }

    pub fn render(self: CodeActions, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.actions.len == 0) return;
        buf.fill(area, " ", self.style);
        var it = rows.visible(self, self.actions.len, area);
        while (it.next()) |row| {
            const act = self.actions[row.index];
            const base = rows.start(self, row.rect, row.index == @min(self.selected, self.actions.len - 1), buf);
            const meta = self.meta_style.over(base);
            var rest = if (row.index < 9)
                rows.leftFmt(row.rect, "{d} ", .{row.index + 1}, meta, buf)
            else
                rows.left(row.rect, "  ", meta, buf);
            rest = rows.left(
                rest,
                if (act.preferred) "★ " else "· ",
                if (act.preferred) self.preferred_style.over(base) else meta,
                buf,
            );
            const tag = switch (act.kind) {
                .fix => "fix",
                .refactor => "ref",
                .extract => "ext",
                .source => "src",
            };
            rest = rows.column(rest, tag, 3, self.kind_style.over(base), buf);
            if (act.code.len > 0) rest = rows.right(rest, act.code, 8, meta, buf);
            rows.cut(rest, act.title, base, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "quick fixes, preferred mark and digit shortcuts" {
    var menu: CodeActions = .{ .actions = &.{
        .{ .title = "add missing .dessert prong", .kind = .fix, .preferred = true, .code = "switch" },
        .{ .title = "extract helper makeBroth", .kind = .extract },
    } };
    try expectRender(testing.allocator, 44, 2, menu,
        \\1 ★ fix add missing .dessert prong    switch
        \\2 · ext extract helper makeBroth
    );
    const area: Rect = .init(0, 0, 44, 2);
    try testing.expect(menu.handleKey(.{ .code = .{ .char = '2' } }, area));
    try testing.expectEqual(CodeActions.Decision{ .apply = 1 }, menu.takeDecision().?);
    try testing.expect(menu.handleKey(.{ .code = .escape }, area));
    try testing.expectEqual(CodeActions.Decision.cancel, menu.takeDecision().?);
    try expectRender(testing.allocator, 0, 0, menu, "");
    try expectRender(testing.allocator, 1, 1, menu, "1");
}

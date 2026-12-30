//! `ApprovalPrompt`: asks before something is done, and shows exactly what.
//!
//! ```zig
//! if (self.approval.handleKey(key, area)) {
//!     if (self.approval.takeAnswer()) |choice| switch (choice) {
//!         0 => try self.runOnce(),
//!         1 => try self.runAlways(),
//!         else => self.decline(),
//!     };
//! }
//! ```
//!
//! When the request does not fit, it says how much is out of sight.

const Block = @import("block.zig").Block;
const BorderSet = @import("block.zig").BorderSet;
const Level = @import("badge.zig").Level;
const Viewport = @import("../viewport.zig").Viewport;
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

pub const ApprovalChoice = struct {
    label: []const u8,
    /// Answers with this choice right away.
    key: ?u21 = null,
};

pub const ApprovalPrompt = struct {
    title: []const u8 = "Allow this?",
    /// What will be done, such as the whole command.
    request: []const u8,
    /// Why, or what it leads to.
    reason: []const u8 = "",
    level: Level = .warning,
    choices: []const ApprovalChoice = &.{
        .{ .label = "Allow once", .key = 'y' },
        .{ .label = "Always allow", .key = 'a' },
        .{ .label = "Deny", .key = 'n' },
    },
    selected: usize = 0,
    /// The choice that Escape stands for.
    declined: ?usize = 2,
    answer: ?usize = null,
    /// First visible row of the request.
    scroll: usize = 0,
    focused: bool = true,
    borders: BorderSet = .rounded,
    style: Style = .{},
    title_style: Style = Style.default.withBold(),
    reason_style: Style = Style.default.withDim(),
    key_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),
    selected_symbol: []const u8 = "❯ ",

    /// The number of the choice that was made, once.
    pub fn takeAnswer(self: *ApprovalPrompt) ?usize {
        defer self.answer = null;
        return self.answer;
    }

    fn block(self: *const ApprovalPrompt) Block {
        return .{ .borders = self.borders, .style = Style.default.withFg(self.level.color()), .padding = .symmetric(1, 0) };
    }

    fn rowsOf(source: []const u8, width: u16) usize {
        var n: usize = 0;
        var it = text.wrap(source, @max(width, 1));
        while (it.next()) |_| n += 1;
        return n;
    }

    /// Rows it takes to show all of it.
    pub fn height(self: ApprovalPrompt, width: u16) u16 {
        const inner = width -| 4;
        const rows = rowsOf(self.request, inner) + rowsOf(self.reason, inner) + self.choices.len + 3;
        return std.math.lossyCast(u16, rows);
    }

    const Parts = struct {
        request: Rect,
        reason: Rect,
        choices: Rect,
        /// Rows of the request, of which `visible` are shown at a time.
        total: usize,
        visible: u16,

        fn view(self: Parts, offset: usize) Viewport {
            return .{ .total = self.total, .height = self.visible, .offset = offset };
        }
    };

    /// The choices come first when there is little room, then the request.
    fn parts(self: *const ApprovalPrompt, area: Rect) Parts {
        const inner = self.block().innerArea(area);
        const choices: u16 = @intCast(@min(self.choices.len, inner.height));
        const above = inner.height - choices;
        const room = above - @intFromBool(above > 1);
        const total = rowsOf(self.request, inner.width);
        const request: u16 = @intCast(@min(total, room));
        const reason: u16 = @intCast(@min(rowsOf(self.reason, inner.width), room - request));
        return .{
            .request = .init(inner.x, inner.y, inner.width, request),
            .reason = .init(inner.x, inner.y + request, inner.width, reason),
            .choices = .init(inner.x, inner.bottom() - choices, inner.width, choices),
            .total = total,
            // The last row says what is missing.
            .visible = if (total > request) request -| 1 else request,
        };
    }

    fn current(self: *const ApprovalPrompt) usize {
        return @min(self.selected, self.choices.len -| 1);
    }

    fn firstChoice(self: *const ApprovalPrompt, area: Rect) usize {
        return (self.current() + 1) -| area.height;
    }

    /// Up and Down choose, Enter answers, and so do the keys of the choices.
    /// Escape declines. PageUp and PageDown scroll the request. Returns
    /// whether the key was consumed.
    pub fn handleKey(self: *ApprovalPrompt, key: Key, area: Rect) bool {
        if (!self.focused or self.choices.len == 0) return false;
        switch (key.code) {
            .up => self.selected = self.current() -| 1,
            .down => self.selected = @min(self.current() + 1, self.choices.len - 1),
            .page_up, .page_down => {
                const shown = self.parts(area);
                if (shown.visible == 0) return false;
                self.scroll = shown.view(self.scroll).scrolled(Viewport.Move.fromKey(key) orelse return false);
            },
            .enter => self.answer = self.current(),
            .escape => self.answer = self.declined orelse return false,
            else => {
                const found = for (self.choices, 0..) |choice, i| {
                    if (choice.key) |char| if (key.matches(char, .{})) break i;
                } else return false;
                self.selected = found;
                self.answer = found;
            },
        }
        return true;
    }

    /// A left press on a choice answers with it, and the wheel scrolls the
    /// request. Returns whether the event was consumed. `area` is the one
    /// passed to `render`.
    pub fn handleMouse(self: *ApprovalPrompt, event: MouseEvent, area: Rect) bool {
        const shown = self.parts(area);
        if (shown.request.contains(event.position())) {
            const v = shown.view(self.scroll);
            self.scroll = event.scrolled(@min(self.scroll, v.maxOffset()), v.maxOffset()) orelse return false;
            return true;
        }
        if (!event.isLeft(.press) or !shown.choices.contains(event.position())) return false;
        self.selected = self.firstChoice(shown.choices) + (event.row - shown.choices.y);
        self.answer = self.selected;
        return true;
    }

    pub fn render(self: ApprovalPrompt, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        var box = self.block();
        const frame = box.style;
        box.title_spans = &.{
            .{ .text = " ", .style = frame },
            .{ .text = self.level.symbol(), .style = frame },
            .{ .text = " ", .style = frame },
            .{ .text = self.title, .style = self.title_style },
            .{ .text = " ", .style = frame },
        };
        box.render(area, buf);

        const shown = self.parts(area);
        const offset = @min(self.scroll, shown.view(0).maxOffset());
        self.renderRequest(shown, offset, buf);
        (Content{ .text = self.reason }).drawWrapped(shown.reason, buf, self.reason_style.over(self.style), .left);

        const first = self.firstChoice(shown.choices);
        for (0..shown.choices.height) |k| {
            const row: Rect = .init(shown.choices.x, shown.choices.y + @as(u16, @intCast(k)), shown.choices.width, 1);
            self.renderChoice(self.choices[first + k], first + k == self.current(), row, buf);
        }
    }

    fn renderRequest(self: *const ApprovalPrompt, shown: Parts, offset: usize, buf: *Buffer) void {
        const area = shown.request;
        if (area.isEmpty()) return;
        var rows = text.wrap(self.request, area.width);
        for (0..offset) |_| _ = rows.next();
        for (0..shown.visible) |k| {
            const row = rows.next() orelse break;
            const end = buf.setString(area.x, area.y + @as(u16, @intCast(k)), row, area.width, self.style);
            if (rows.hyphen) _ = buf.setString(end, area.y + @as(u16, @intCast(k)), "-", area.right() - end, self.style);
        }
        if (shown.visible == area.height) return;
        const below = shown.total - offset - shown.visible;
        var scratch: [64]u8 = undefined;
        const note = if (below > 0)
            std.fmt.bufPrint(&scratch, "… {d} more, PageDown", .{below}) catch unreachable
        else
            std.fmt.bufPrint(&scratch, "… {d} above, PageUp", .{offset}) catch unreachable;
        _ = buf.setString(area.x, area.bottom() - 1, note, area.width, self.reason_style);
    }

    fn renderChoice(self: *const ApprovalPrompt, choice: ApprovalChoice, is_selected: bool, row: Rect, buf: *Buffer) void {
        if (row.isEmpty()) return;
        const st = if (is_selected and self.focused) self.selected_style.over(self.style) else self.style;
        buf.fill(row, " ", st);
        const indent = @min(text.width(self.selected_symbol), row.width);
        if (is_selected) _ = buf.setString(row.x, row.y, self.selected_symbol, indent, st);
        var right = row.right();
        if (choice.key) |char| {
            var encoded: [4]u8 = undefined;
            const name = encoded[0 .. std.unicode.utf8Encode(char, &encoded) catch 0];
            const w = text.width(name);
            if (w > 0 and row.width > indent + w + 1) {
                right -= w;
                _ = buf.setString(right, row.y, name, w, self.key_style.over(st));
                right -= 1;
            }
        }
        (Content{ .text = choice.label }).draw(.init(row.x + indent, row.y, right - row.x - indent, 1), buf, st, .left, "…");
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "a request is answered by key, by letter and by mouse" {
    var prompt: ApprovalPrompt = .{ .title = "Run it?", .request = "rm -rf menu", .reason = "Removes the menu." };
    const area: Rect = .init(0, 0, 24, 8);
    try testing.expectEqual(8, prompt.height(24));
    var buf = try Buffer.init(testing.allocator, area);
    defer buf.deinit();
    prompt.render(area, &buf);
    const rows = [_][]const u8{ "│ rm -rf menu          │", "│ Removes the menu.    │", "│                      │", "│ ❯ Allow once       y │", "│   Always allow     a │", "│   Deny             n │" };
    for (rows, 1..) |expected, y| {
        const row = try @import("../testing.zig").rowText(testing.allocator, &buf, @intCast(y));
        defer testing.allocator.free(row);
        try testing.expectEqualStrings(expected, row);
    }
    try testing.expectEqual(null, prompt.takeAnswer());
    try testing.expect(prompt.handleKey(.{ .code = .down }, area));
    try testing.expectEqual(null, prompt.takeAnswer());
    try testing.expect(prompt.handleKey(.{ .code = .enter }, area));
    try testing.expectEqual(1, prompt.takeAnswer());
    try testing.expectEqual(null, prompt.takeAnswer());
    try testing.expect(prompt.handleKey(.{ .code = .{ .char = 'y' } }, area));
    try testing.expectEqual(0, prompt.takeAnswer());
    try testing.expect(prompt.handleKey(.{ .code = .escape }, area));
    try testing.expectEqual(2, prompt.takeAnswer());
    try testing.expect(!prompt.handleKey(.{ .code = .{ .char = 'x' } }, area));
    try testing.expect(prompt.handleMouse(.{ .col = 5, .row = 5, .button = .left, .action = .press }, area));
    try testing.expectEqual(1, prompt.takeAnswer());
}

test "a long request says what is out of sight" {
    var prompt: ApprovalPrompt = .{ .title = "?", .request = "a\nb\nc\nd\ne", .borders = .none, .choices = &.{.{ .label = "Yes" }}, .declined = null };
    const area: Rect = .init(0, 0, 26, 7);
    try expectRender(testing.allocator, 26, 6, prompt, "  ! ?\n  a\n  … 4 more, PageDown\n\n  ❯ Yes\n");
    try testing.expect(prompt.handleKey(.{ .code = .page_down }, area));
    try testing.expectEqual(2, prompt.scroll);
    try testing.expect(prompt.handleKey(.{ .code = .page_down }, area));
    try expectRender(testing.allocator, 26, 7, prompt, "  ! ?\n  d\n  e\n  … 3 above, PageUp\n\n  ❯ Yes\n");
    try testing.expect(!prompt.handleKey(.{ .code = .escape }, area));
}

test "every size" {
    const prompt: ApprovalPrompt = .{ .request = "zig build\ntest", .reason = "To check it", .selected = 9 };
    for (0..16) |w| for (0..12) |h| {
        var buf = try Buffer.init(testing.allocator, .init(0, 0, @intCast(w), @intCast(h)));
        defer buf.deinit();
        prompt.render(buf.area, &buf);
    };
}

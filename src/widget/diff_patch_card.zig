//! `DiffPatchCard`: a proposed patch to one file, with an accept or reject
//! choice on each hunk.

const Block = @import("block.zig").Block;
const BorderSet = @import("block.zig").BorderSet;
const Viewport = @import("../viewport.zig").Viewport;
const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const geometry = @import("../geometry.zig");
const rich = @import("../rich.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Content = rich.Content;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const PatchDecision = enum {
    pending,
    accepted,
    rejected,

    pub fn badge(self: PatchDecision) []const u8 {
        return switch (self) {
            .pending => "[?]",
            .accepted => "[✓]",
            .rejected => "[✗]",
        };
    }
};

pub const PatchHunk = struct {
    /// Optional `@@ -1,3 +1,4 @@` heading.
    header: []const u8 = "",
    /// Unified diff lines (`+`, `-`, ` `).
    lines: []const u8,
};

pub const DiffPatchCard = struct {
    path: []const u8,
    hunks: []const PatchHunk = &.{},
    /// Caller-owned decisions, one per hunk.
    decisions: []PatchDecision = &.{},
    /// Selected hunk index.
    current: usize = 0,
    /// First visible body line.
    scroll: usize = 0,
    focused: bool = false,
    borders: BorderSet = .rounded,
    style: Style = .{},
    title_style: Style = Style.default.withBold(),
    hunk_style: Style = Style.default.withFg(.cyan),
    added_style: Style = Style.default.withFg(.green),
    removed_style: Style = Style.default.withFg(.red),
    meta_style: Style = Style.default.withDim(),
    border_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Counts = struct { added: usize = 0, removed: usize = 0 };

    /// Added and removed line totals across all hunks.
    pub fn counts(self: DiffPatchCard) Counts {
        var out: Counts = .{};
        for (self.hunks) |hunk| {
            var it = std.mem.splitScalar(u8, std.mem.trimEnd(u8, hunk.lines, "\r\n"), '\n');
            while (it.next()) |raw| {
                if (raw.len == 0) continue;
                if (raw[0] == '+') out.added += 1 else if (raw[0] == '-') out.removed += 1;
            }
        }
        return out;
    }

    pub fn acceptAll(self: *DiffPatchCard) void {
        const n = @min(self.decisions.len, self.hunks.len);
        @memset(self.decisions[0..n], .accepted);
    }

    pub fn rejectAll(self: *DiffPatchCard) void {
        const n = @min(self.decisions.len, self.hunks.len);
        @memset(self.decisions[0..n], .rejected);
    }

    fn activeHunk(self: *const DiffPatchCard) usize {
        return @min(self.current, self.hunks.len -| 1);
    }

    fn decisionAt(self: *const DiffPatchCard, index: usize) PatchDecision {
        return if (index < self.decisions.len) self.decisions[index] else .pending;
    }

    fn setDecision(self: *DiffPatchCard, index: usize, to: PatchDecision) bool {
        if (index >= self.decisions.len or index >= self.hunks.len) return false;
        self.decisions[index] = to;
        return true;
    }

    fn hunkLines(hunk: PatchHunk) usize {
        const trimmed = std.mem.trimEnd(u8, hunk.lines, "\r\n");
        const body = if (trimmed.len == 0) 0 else std.mem.count(u8, trimmed, "\n") + 1;
        return 1 + body;
    }

    fn totalRows(self: *const DiffPatchCard) usize {
        var rows: usize = 0;
        for (self.hunks) |hunk| rows += hunkLines(hunk);
        return rows;
    }

    fn hunkRowStart(self: *const DiffPatchCard, index: usize) usize {
        var row: usize = 0;
        for (self.hunks[0..@min(index, self.hunks.len)]) |hunk| row += hunkLines(hunk);
        return row;
    }

    fn box(self: *const DiffPatchCard) Block {
        return .{ .borders = self.borders, .style = self.border_style.over(self.style) };
    }

    /// Up/Down move between hunks, `y` accepts, `n` rejects, `a` accepts all,
    /// Space/Enter cycles the active hunk, and PageUp/PageDown scroll.
    pub fn handleKey(self: *DiffPatchCard, key: Key, area: Rect) bool {
        if (!self.focused or self.hunks.len == 0) return false;
        const inner = self.box().innerArea(area);
        const cur = self.activeHunk();
        if (key.is(.up) or key.matches('k', .{})) {
            self.current = cur -| 1;
            self.revealHunk(self.current, inner.height);
            return true;
        }
        if (key.is(.down) or key.matches('j', .{})) {
            self.current = @min(cur + 1, self.hunks.len - 1);
            self.revealHunk(self.current, inner.height);
            return true;
        }
        if (key.matches('y', .{})) return self.setDecision(cur, .accepted);
        if (key.matches('n', .{})) return self.setDecision(cur, .rejected);
        if (key.matches('a', .{})) {
            if (self.decisions.len == 0) return false;
            self.acceptAll();
            return true;
        }
        if (key.is(.enter) or key.matches(' ', .{})) {
            const next: PatchDecision = switch (self.decisionAt(cur)) {
                .pending => .accepted,
                .accepted => .rejected,
                .rejected => .pending,
            };
            return self.setDecision(cur, next);
        }
        const move = Viewport.Move.fromKey(key) orelse return false;
        const v: Viewport = .{ .total = self.totalRows(), .height = inner.height, .offset = self.scroll };
        if (v.maxOffset() == 0) return false;
        self.scroll = v.scrolled(move);
        return true;
    }

    fn revealHunk(self: *DiffPatchCard, index: usize, height: u16) void {
        if (height == 0) return;
        const v: Viewport = .{ .total = self.totalRows(), .height = height, .offset = self.scroll };
        self.scroll = @min(v.reveal(self.hunkRowStart(index)), v.maxOffset());
    }

    /// Clicking a hunk selects it; clicking its `[?]` badge cycles its
    /// decision, and the wheel scrolls.
    pub fn handleMouse(self: *DiffPatchCard, event: MouseEvent, area: Rect) bool {
        const inner = self.box().innerArea(area);
        if (!inner.contains(event.position()) or self.hunks.len == 0) return false;
        const v: Viewport = .{ .total = self.totalRows(), .height = inner.height, .offset = self.scroll };
        if (event.scrolled(@min(self.scroll, v.maxOffset()), v.maxOffset())) |to| {
            self.scroll = to;
            return true;
        }
        if (!event.isLeft(.press)) return false;
        const target = @min(self.scroll, v.maxOffset()) + (event.row - inner.y);
        var line: usize = 0;
        for (self.hunks, 0..) |hunk, i| {
            const len = hunkLines(hunk);
            if (target < line + len) {
                self.current = i;
                if (target == line and event.col < inner.x +| 4 and i < self.decisions.len) {
                    self.decisions[i] = switch (self.decisions[i]) {
                        .pending => .accepted,
                        .accepted => .rejected,
                        .rejected => .pending,
                    };
                }
                return true;
            }
            line += len;
        }
        return false;
    }

    pub fn render(self: DiffPatchCard, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        const diff_counts = self.counts();
        var plus_buf: [24]u8 = undefined;
        var minus_buf: [24]u8 = undefined;
        const plus = std.fmt.bufPrint(&plus_buf, " +{d}", .{diff_counts.added}) catch "";
        const minus = std.fmt.bufPrint(&minus_buf, " -{d} ", .{diff_counts.removed}) catch "";

        var frame = self.box();
        frame.title_spans = &.{
            .{ .text = " ", .style = frame.style },
            .{ .text = self.path, .style = self.title_style.over(self.style) },
            .{ .text = plus, .style = self.added_style.over(self.style) },
            .{ .text = minus, .style = self.removed_style.over(self.style) },
        };
        frame.render(area, buf);

        const inner = frame.innerArea(area);
        if (inner.isEmpty()) return;
        buf.fill(inner, " ", self.style);
        if (self.hunks.len == 0) return;

        const v: Viewport = .{ .total = self.totalRows(), .height = inner.height };
        const offset = @min(self.scroll, v.maxOffset());
        const cur = self.activeHunk();

        var row_idx: usize = 0;
        var y = inner.y;
        for (self.hunks, 0..) |hunk, i| {
            if (y >= inner.bottom()) break;
            if (row_idx >= offset) {
                self.renderHunkHead(i, hunk, i == cur, .init(inner.x, y, inner.width, 1), buf);
                y += 1;
            }
            row_idx += 1;

            const trimmed = std.mem.trimEnd(u8, hunk.lines, "\r\n");
            if (trimmed.len == 0) continue;
            var it = std.mem.splitScalar(u8, trimmed, '\n');
            while (it.next()) |raw| {
                if (y >= inner.bottom()) break;
                const clean = std.mem.trimEnd(u8, raw, "\r");
                if (row_idx >= offset) {
                    const st = if (clean.len > 0 and clean[0] == '+')
                        self.added_style.over(self.style)
                    else if (clean.len > 0 and clean[0] == '-')
                        self.removed_style.over(self.style)
                    else
                        self.style;
                    _ = buf.setString(inner.x, y, clean, inner.width, st);
                    y += 1;
                }
                row_idx += 1;
            }
        }
    }

    fn renderHunkHead(self: *const DiffPatchCard, index: usize, hunk: PatchHunk, is_current: bool, row: Rect, buf: *Buffer) void {
        const decision = self.decisionAt(index);
        const base = if (is_current and self.focused) self.selected_style.over(self.style) else self.hunk_style.over(self.style);
        buf.fill(row, " ", base);

        const badge_st = switch (decision) {
            .accepted => self.added_style.over(base),
            .rejected => self.removed_style.over(base),
            .pending => base,
        };
        const x = buf.setString(row.x, row.y, decision.badge(), row.width, badge_st);
        var fallback: [32]u8 = undefined;
        const head = if (hunk.header.len > 0)
            hunk.header
        else
            std.fmt.bufPrint(&fallback, "@@ hunk {d} @@", .{index + 1}) catch "@@";
        if (x + 1 < row.right()) {
            (Content{ .text = head }).draw(.init(x + 1, row.y, row.right() - x - 1, 1), buf, base, .left, "…");
        }
    }
};

const testing = std.testing;

test "patch card counts changes and records hunk decisions" {
    var decisions = [_]PatchDecision{ .pending, .pending };
    var card: DiffPatchCard = .{
        .path = "src/menu.zig",
        .hunks = &.{
            .{ .header = "@@ -1,2 +1,2 @@", .lines = "-ramen 12\n+ramen 13" },
            .{ .header = "@@ -8,1 +8,2 @@", .lines = " tea 3\n+broth 4" },
        },
        .decisions = &decisions,
        .focused = true,
    };
    const c = card.counts();
    try testing.expectEqual(2, c.added);
    try testing.expectEqual(1, c.removed);

    const area: Rect = .init(0, 0, 32, 9);
    try testing.expect(card.handleKey(.{ .code = .{ .char = 'y' } }, area));
    try testing.expectEqual(PatchDecision.accepted, decisions[0]);
    try testing.expect(card.handleKey(.{ .code = .down }, area));
    try testing.expectEqual(1, card.current);
    try testing.expect(card.handleKey(.{ .code = .{ .char = 'n' } }, area));
    try testing.expectEqual(PatchDecision.rejected, decisions[1]);

    var buf = try Buffer.init(testing.allocator, area);
    defer buf.deinit();
    card.render(area, &buf);
    const row1 = try @import("../testing.zig").rowText(testing.allocator, &buf, 1);
    defer testing.allocator.free(row1);
    try testing.expect(std.mem.indexOf(u8, row1, "[✓]") != null);
}

test "every size" {
    var decisions = [_]PatchDecision{.accepted};
    const card: DiffPatchCard = .{
        .path = "orders.zig",
        .hunks = &.{.{ .header = "@@ -1 +1 @@", .lines = "-a\n+b" }},
        .decisions = &decisions,
    };
    for (0..18) |w| for (0..8) |h| {
        var buf = try Buffer.init(testing.allocator, .init(0, 0, @intCast(w), @intCast(h)));
        defer buf.deinit();
        card.render(buf.area, &buf);
    };
}

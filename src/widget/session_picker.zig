//! `SessionPicker`: browse and filter saved agent conversations by title,
//! branch, message count and token usage.

const Block = @import("block.zig").Block;
const BorderSet = @import("block.zig").BorderSet;
const Viewport = @import("../viewport.zig").Viewport;
const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const format = @import("../format.zig");
const fuzzy = @import("../fuzzy.zig");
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

pub const SessionItem = struct {
    title: []const u8,
    branch: []const u8 = "",
    messages: u32 = 0,
    tokens: u64 = 0,
    /// Short age label such as `"4m"`, `"2h"` or `"yesterday"`.
    age: []const u8 = "",
    pinned: bool = false,
};

pub const max_matches = 128;

pub const SessionPicker = struct {
    title: []const u8 = "Sessions",
    sessions: []const SessionItem = &.{},
    /// Optional fuzzy filter applied to session titles and branch names.
    query: []const u8 = "",
    /// Index of the currently active session (`●`).
    current: usize = 0,
    /// Cursor position within the filtered list.
    selected: usize = 0,
    offset: usize = 0,
    chosen: ?usize = null,
    show_tokens: bool = true,
    focused: bool = false,
    borders: BorderSet = .rounded,
    style: Style = .{},
    title_style: Style = Style.default.withBold(),
    meta_style: Style = Style.default.withDim(),
    pin_style: Style = Style.default.withFg(.yellow).withBold(),
    badge_style: Style = Style.default.withFg(.cyan),
    border_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Returns the chosen session index (into `sessions`), once.
    pub fn takeChosen(self: *SessionPicker) ?usize {
        defer self.chosen = null;
        return self.chosen;
    }

    fn collectMatches(self: *const SessionPicker, out: *[max_matches]usize) []usize {
        var scores: [max_matches]i32 = undefined;
        var len: usize = 0;
        for (self.sessions, 0..) |item, idx| {
            if (self.query.len == 0) {
                if (len < max_matches) {
                    out[len] = idx;
                    len += 1;
                }
                continue;
            }
            const m_title = fuzzy.match(self.query, item.title);
            const m_branch = if (item.branch.len > 0) fuzzy.match(self.query, item.branch) else null;
            const best: i32 = if (m_title != null and m_branch != null)
                @max(m_title.?.score, m_branch.?.score)
            else if (m_title) |m|
                m.score
            else if (m_branch) |m|
                m.score
            else
                continue;

            if (len < max_matches) {
                var pos = len;
                while (pos > 0 and best > scores[pos - 1]) : (pos -= 1) {
                    out[pos] = out[pos - 1];
                    scores[pos] = scores[pos - 1];
                }
                out[pos] = idx;
                scores[pos] = best;
                len += 1;
            }
        }
        return out[0..len];
    }

    pub fn matchCount(self: SessionPicker) usize {
        var indices: [max_matches]usize = undefined;
        return self.collectMatches(&indices).len;
    }

    fn box(self: *const SessionPicker) Block {
        return .{
            .title = self.title,
            .borders = self.borders,
            .style = self.border_style.over(self.style),
            .title_style = self.title_style.over(self.style),
        };
    }

    /// Arrow/page keys move the cursor; Enter and Space open the selected
    /// session.
    pub fn handleKey(self: *SessionPicker, key: Key, area: Rect) bool {
        if (!self.focused) return false;
        var indices: [max_matches]usize = undefined;
        const matches = self.collectMatches(&indices);
        if (matches.len == 0) return false;

        const cur = @min(self.selected, matches.len - 1);
        if (key.is(.enter) or key.matches(' ', .{})) {
            self.current = matches[cur];
            self.chosen = matches[cur];
            return true;
        }
        const inner = self.box().innerArea(area);
        const move = Viewport.Move.fromKey(key) orelse return false;
        const v: Viewport = .{ .total = matches.len, .height = inner.height, .offset = @min(self.offset, matches.len -| inner.height) };
        self.selected = v.moved(cur, move);
        self.offset = v.reveal(self.selected);
        return true;
    }

    /// Clicking a row selects and opens that session; the wheel scrolls.
    pub fn handleMouse(self: *SessionPicker, event: MouseEvent, area: Rect) bool {
        const inner = self.box().innerArea(area);
        if (!inner.contains(event.position())) return false;
        var indices: [max_matches]usize = undefined;
        const matches = self.collectMatches(&indices);
        if (matches.len == 0) return false;

        const v: Viewport = .{ .total = matches.len, .height = inner.height, .offset = @min(self.offset, matches.len -| inner.height) };
        if (event.scrolled(v.offset, v.maxOffset())) |to| {
            self.offset = to;
            return true;
        }
        if (!event.isLeft(.press)) return false;
        const row = v.rowAt(inner, event.position()) orelse return false;
        self.selected = row;
        self.current = matches[row];
        self.chosen = matches[row];
        return true;
    }

    pub fn render(self: SessionPicker, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        var head_buf: [96]u8 = undefined;
        var frame = self.box();
        if (self.query.len > 0) {
            const label = if (self.title.len > 0)
                std.fmt.bufPrint(&head_buf, "{s} /{s}", .{ self.title, self.query }) catch self.title
            else
                std.fmt.bufPrint(&head_buf, "/{s}", .{self.query}) catch self.query;
            frame.title = label;
        }
        frame.render(area, buf);
        const inner = frame.innerArea(area);
        if (inner.isEmpty()) return;
        buf.fill(inner, " ", self.style);

        var indices: [max_matches]usize = undefined;
        const matches = self.collectMatches(&indices);
        if (matches.len == 0) {
            _ = buf.setString(inner.x, inner.y, "No matching sessions", inner.width, self.meta_style.over(self.style));
            return;
        }

        const sel = @min(self.selected, matches.len - 1);
        const active = @min(self.current, self.sessions.len -| 1);
        const v: Viewport = .{ .total = matches.len, .height = inner.height, .offset = @min(self.offset, matches.len -| inner.height) };
        const offset = v.offset;

        for (0..inner.height) |k| {
            const m_idx = offset + k;
            if (m_idx >= matches.len) break;
            const s_idx = matches[m_idx];
            const row: Rect = .init(inner.x, inner.y + @as(u16, @intCast(k)), inner.width, 1);
            self.renderSession(self.sessions[s_idx], s_idx == active, m_idx == sel, row, buf);
        }
    }

    fn renderSession(self: *const SessionPicker, item: SessionItem, is_active: bool, is_selected: bool, row: Rect, buf: *Buffer) void {
        const base = if (is_selected and self.focused) self.selected_style.over(self.style) else self.style;
        buf.fill(row, " ", base);

        const mark: []const u8 = if (is_active) "● " else if (item.pinned) "★ " else "○ ";
        const mark_st = if (is_active)
            self.badge_style.over(base)
        else if (item.pinned)
            self.pin_style.over(base)
        else
            self.meta_style.over(base);
        const x = buf.setString(row.x, row.y, mark, row.width, mark_st);

        var right = row.right();
        const min_left = x +| @min(text.width(item.title), 5);

        if (item.age.len > 0) {
            const aw = text.width(item.age);
            if (aw > 0 and min_left +| aw +| 1 <= right) {
                right -= aw;
                _ = buf.setString(right, row.y, item.age, aw, self.meta_style.over(base));
                right -= 1;
            }
        }

        if (self.show_tokens and item.tokens > 0) {
            var tok_buf: [32]u8 = undefined;
            const tok = format.compact(@floatFromInt(item.tokens), &tok_buf);
            const tw = text.width(tok);
            if (tw > 0 and min_left +| tw +| 1 <= right) {
                right -= tw;
                _ = buf.setString(right, row.y, tok, tw, self.meta_style.over(base));
                right -= 1;
            }
        }

        if (item.messages > 0) {
            var msg_num: [32]u8 = undefined;
            var msg_buf: [40]u8 = undefined;
            const msg = std.fmt.bufPrint(&msg_buf, "{s}m", .{format.compact(@floatFromInt(item.messages), &msg_num)}) catch "";
            const mw = text.width(msg);
            if (mw > 0 and min_left +| mw +| 1 <= right) {
                right -= mw;
                _ = buf.setString(right, row.y, msg, mw, self.meta_style.over(base));
                right -= 1;
            }
        }

        if (item.branch.len > 0) {
            var br_buf: [48]u8 = undefined;
            const br = std.fmt.bufPrint(&br_buf, "[{s}]", .{item.branch}) catch item.branch;
            const bw = text.width(br);
            if (bw > 0 and min_left +| bw +| 1 <= right) {
                right -= bw;
                _ = buf.setString(right, row.y, br, bw, self.badge_style.over(base));
                right -= 1;
            }
        }

        if (right > x) {
            (Content{ .text = item.title }).draw(.init(x, row.y, right - x, 1), buf, self.title_style.over(base), .left, "…");
        }
    }
};

const testing = std.testing;

test "session picker filters and selects conversations" {
    var picker: SessionPicker = .{
        .focused = true,
        .query = "ord",
        .sessions = &.{
            .{ .title = "Menu layout polish", .branch = "ui", .messages = 8, .tokens = 12_000, .age = "2h" },
            .{ .title = "Fix late orders", .branch = "orders", .messages = 14, .tokens = 48_000, .age = "5m", .pinned = true },
        },
    };
    try testing.expectEqual(1, picker.matchCount());
    const area: Rect = .init(0, 0, 44, 5);
    try testing.expect(picker.handleKey(.{ .code = .enter }, area));
    try testing.expectEqual(@as(?usize, 1), picker.takeChosen());
    try testing.expectEqual(@as(?usize, null), picker.takeChosen());
}

test "session picker renders safely at small sizes" {
    const picker: SessionPicker = .{
        .focused = true,
        .sessions = &.{
            .{ .title = "Fix late orders", .branch = "main", .messages = 14, .tokens = 48_000, .age = "5m", .pinned = true },
        },
    };
    for ([_]u16{ 0, 1, 3, 12, 46 }) |w| {
        for ([_]u16{ 0, 1, 2, 5 }) |h| {
            var buf = try Buffer.init(testing.allocator, .init(0, 0, w, h));
            defer buf.deinit();
            picker.render(buf.area, &buf);
        }
    }
}

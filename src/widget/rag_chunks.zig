//! `RagChunks`: passages retrieved for a prompt, with their match score, token
//! weight, and Space to include or drop each one.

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

pub const RagChunk = struct {
    source: []const u8,
    excerpt: []const u8 = "",
    /// Similarity from `0` to `1`.
    score: f64 = 0,
    tokens: u32 = 0,
};

pub const RagChunks = struct {
    chunks: []const RagChunk = &.{},
    /// Which chunks go into the prompt; all of them when empty.
    included: []bool = &.{},
    selected: usize = 0,
    offset: usize = 0,
    opened: ?usize = null,
    bar_width: u16 = 5,
    focused: bool = true,
    style: Style = .{},
    bar_style: Style = Style.default.withFg(.cyan),
    key_style: Style = Style.default.withFg(.green),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// The chunk opened with Enter or a double click, once.
    pub fn takeOpened(self: *RagChunks) ?usize {
        return rows.take(&self.opened);
    }

    fn isOn(self: RagChunks, i: usize) bool {
        if (self.included.len == 0) return true;
        return i < self.included.len and self.included[i];
    }

    /// Tokens across included chunks.
    pub fn activeTokens(self: RagChunks) u64 {
        var sum: u64 = 0;
        for (self.chunks, 0..) |c, i| if (self.isOn(i)) {
            sum += c.tokens;
        };
        return sum;
    }

    /// Space includes or excludes a chunk, and Enter opens it.
    pub fn handleKey(self: *RagChunks, key: Key, area: Rect) bool {
        const n = self.chunks.len;
        if (!self.focused or n == 0) return false;
        const at = @min(self.selected, n - 1);
        if (key.matches(' ', .{})) {
            if (at >= self.included.len) return false;
            self.included[at] = !self.included[at];
        } else if (key.is(.enter)) {
            self.opened = at;
        } else return rows.handleKey(self, key, n, area.height);
        return true;
    }

    /// Clicking the check mark toggles a chunk, a double click opens it, and
    /// the wheel scrolls.
    pub fn handleMouse(self: *RagChunks, event: MouseEvent, area: Rect) bool {
        const hit = rows.handleMouse(self, event, area, self.chunks.len);
        if (hit == .row) {
            if (event.col < area.x +| 3 and hit.row < self.included.len) {
                self.included[hit.row] = !self.included[hit.row];
            } else if (event.clicks == 2) {
                self.opened = hit.row;
            }
        }
        return hit != .none;
    }

    pub fn render(self: RagChunks, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.chunks.len == 0) return;
        buf.fill(area, " ", self.style);
        const sources = rows.widest(self.chunks, "source", area.width / 3);
        const bw = @min(self.bar_width, area.width / 5);
        var it = rows.visible(self, self.chunks.len, area);
        while (it.next()) |row| {
            const c = self.chunks[row.index];
            const on = self.isOn(row.index);
            const base = rows.start(self, row.rect, row.index == @min(self.selected, self.chunks.len - 1), buf);
            const meta = self.meta_style.over(base);
            const text_st = if (on) base else meta;
            const score = if (std.math.isFinite(c.score)) std.math.clamp(c.score, 0, 1) else 0;

            var r = row.rect;
            if (self.included.len > 0) {
                r = rows.left(r, if (on) "[✓] " else "[ ] ", if (on) self.key_style.over(base) else meta, buf);
            }
            if (bw > 0 and r.width > bw + 12) {
                rows.bar(rows.first(r, bw), score, if (on) self.bar_style.over(base) else meta, meta, buf);
                r = rows.skip(r, bw + 1);
            }
            var sc_buf: [16]u8 = undefined;
            const sc = std.fmt.bufPrint(&sc_buf, "{d:.2}", .{score}) catch "";
            r = rows.column(r, sc, 4, if (on) self.bar_style.over(base) else meta, buf);
            r = rows.column(r, c.source, sources, text_st, buf);
            if (c.tokens > 0) r = rows.rightFmt(r, 8, "{d}t", .{c.tokens}, meta, buf);
            rows.cut(r, c.excerpt, meta, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "rag chunks scores, toggles and token total" {
    var on = [_]bool{ true, false };
    var rag: RagChunks = .{
        .included = &on,
        .bar_width = 4,
        .chunks = &.{
            .{ .source = "broth.md:14", .excerpt = "simmer bones six hours", .score = 0.94, .tokens = 180 },
            .{ .source = "wine.md:3", .excerpt = "chilled house white", .score = 0.52, .tokens = 95 },
        },
    };
    try testing.expectEqual(@as(u64, 180), rag.activeTokens());
    try expectRender(testing.allocator, 52, 2, rag,
        \\[✓] ━━━━ 0.94 broth.md:14 simmer bones six hou… 180t
        \\[ ] ━━── 0.52 wine.md:3   chilled house white    95t
    );
    const area: Rect = .init(0, 0, 52, 2);
    try testing.expect(rag.handleKey(.{ .code = .down }, area));
    try testing.expect(rag.handleKey(.{ .code = .{ .char = ' ' } }, area));
    try testing.expectEqual(@as(u64, 275), rag.activeTokens());
    try expectRender(testing.allocator, 0, 0, rag, "");
    try expectRender(testing.allocator, 1, 1, rag, "[");
}

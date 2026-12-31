//! `PeekView`: inline VS Code-style peek definition and peek references split
//! box showing a numbered code preview alongside selectable target locations.

const std = @import("std");
const block = @import("block.zig");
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

pub const PeekLocation = struct {
    file: []const u8,
    line: u32 = 1,
    col: u32 = 1,
    symbol: []const u8 = "",
    /// First 1-based line number of `snippet`.
    start_line: u32 = 1,
    /// Lines of source code surrounding `line`.
    snippet: []const []const u8 = &.{},
};

pub const PeekView = struct {
    title: []const u8 = "Peek References",
    locations: []const PeekLocation = &.{},
    selected: usize = 0,
    offset: usize = 0,
    is_open: bool = true,
    jumped: ?usize = null,
    show_line_numbers: bool = true,
    list_width: u16 = 22,
    borders: block.BorderSet = .plain,
    empty_text: []const u8 = "No references found",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withFg(.cyan).withBold(),
    border_style: Style = Style.default.withFg(.blue),
    gutter_style: Style = Style.default.withDim(),
    code_style: Style = .{},
    highlight_style: Style = Style.default.withFg(.yellow).withBold(),
    selected_style: Style = Style.default.withReverse(),
    path_style: Style = Style.default.withFg(.cyan),
    meta_style: Style = Style.default.withDim(),

    /// Returns the index of the location jumped to, once.
    pub fn takeJump(self: *PeekView) ?usize {
        return rows.take(&self.jumped);
    }

    fn splitBody(self: PeekView, area: Rect) struct { preview: Rect, divider_x: ?u16, list: Rect } {
        const inner = (block.Block{ .borders = self.borders }).inner(area);
        const body = rows.below(inner, if (inner.height > 1) 1 else 0);
        if (body.isEmpty()) return .{ .preview = body, .divider_x = null, .list = .init(body.x, body.y, 0, 0) };
        if (self.locations.len > 1 and body.width >= 26) {
            const lw = @min(self.list_width, body.width / 2);
            const pw = body.width - lw - 1;
            return .{
                .preview = .init(body.x, body.y, pw, body.height),
                .divider_x = body.x + pw,
                .list = .init(body.x + pw + 1, body.y, lw, body.height),
            };
        }
        return .{ .preview = body, .divider_x = null, .list = .init(body.x, body.y, 0, 0) };
    }

    pub fn handleKey(self: *PeekView, key: Key, area: Rect) bool {
        if (!self.is_open or !self.focused) return false;
        if (key.is(.escape)) {
            self.is_open = false;
            return true;
        }
        const n = self.locations.len;
        if (n == 0) return false;
        const cur = @min(self.selected, n - 1);
        const panes = self.splitBody(area);
        const h = if (panes.list.height > 0) panes.list.height else panes.preview.height;

        if (key.is(.enter)) {
            self.jumped = cur;
            self.is_open = false;
            return true;
        }
        if (key.matches('k', .{})) {
            self.selected = cur -| 1;
            self.offset = rows.viewport(self, n, h).reveal(self.selected);
            return true;
        }
        if (key.matches('j', .{})) {
            self.selected = @min(cur + 1, n - 1);
            self.offset = rows.viewport(self, n, h).reveal(self.selected);
            return true;
        }
        return rows.handleKey(self, key, n, h);
    }

    pub fn handleMouse(self: *PeekView, event: MouseEvent, area: Rect) bool {
        if (!self.is_open or self.locations.len == 0 or area.isEmpty() or !area.contains(event.position())) return false;
        const panes = self.splitBody(area);
        if (!panes.list.isEmpty() and panes.list.contains(event.position())) {
            const hit = rows.handleMouse(self, event, panes.list, self.locations.len);
            if (hit == .row and event.clicks >= 2) {
                self.jumped = hit.row;
                self.is_open = false;
            }
            return hit != .none;
        }
        const n = self.locations.len;
        const cur = @min(self.selected, n - 1);
        if (event.action == .scroll_up) {
            self.selected = cur -| 1;
            return true;
        }
        if (event.action == .scroll_down) {
            self.selected = @min(cur + 1, n - 1);
            return true;
        }
        return false;
    }

    pub fn render(self: PeekView, area: Rect, buf: *Buffer) void {
        if (!self.is_open or area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const frame: block.Block = .{
            .borders = self.borders,
            .border_style = self.border_style.over(self.style),
            .style = self.style,
        };
        frame.render(area, buf);

        const inner = frame.inner(area);
        if (inner.isEmpty()) return;

        const meta = self.meta_style.over(self.style);
        const n = self.locations.len;
        if (n == 0) {
            rows.cut(rows.rowRect(inner, 0), self.empty_text, meta, buf);
            return;
        }

        const sel = @min(self.selected, n - 1);
        const loc = self.locations[sel];

        // Header line.
        if (inner.height > 1) {
            var hdr = rows.rowRect(inner, 0);
            hdr = rows.rightFmt(hdr, 6, "{d}/{d}", .{ sel + 1, n }, meta, buf);
            if (loc.symbol.len > 0) {
                hdr = rows.leftFmt(hdr, "{s}:{d} · {s}", .{ loc.file, loc.line, loc.symbol }, self.header_style.over(self.style), buf);
            } else {
                hdr = rows.leftFmt(hdr, "{s}:{d}", .{ loc.file, loc.line }, self.header_style.over(self.style), buf);
            }
            if (!hdr.isEmpty() and self.title.len > 0) {
                hdr = rows.left(hdr, " — ", meta, buf);
                rows.cut(hdr, self.title, meta, buf);
            }
        }

        const panes = self.splitBody(area);

        // Code preview pane.
        if (!panes.preview.isEmpty()) {
            const code_st = self.code_style.over(self.style);
            const gut_st = self.gutter_style.over(self.style);
            const hi_st = self.highlight_style.over(self.style);

            var r: u16 = 0;
            while (r < panes.preview.height and r < loc.snippet.len) : (r += 1) {
                const line_no = loc.start_line + r;
                const is_target = (line_no == loc.line);
                var row = rows.rowRect(panes.preview, r);
                if (self.show_line_numbers and row.width > 6) {
                    row = rows.leftFmt(
                        row,
                        "{s}{d:>3} ",
                        .{ if (is_target) "▸" else " ", line_no },
                        if (is_target) hi_st else gut_st,
                        buf,
                    );
                }
                rows.cut(row, loc.snippet[r], if (is_target) hi_st else code_st, buf);
            }
        }

        // Divider.
        if (panes.divider_x) |dx| {
            const div_st = self.border_style.over(self.style);
            var y = panes.preview.y;
            while (y < panes.preview.bottom()) : (y += 1) {
                _ = buf.setCell(dx, y, "│", div_st);
            }
        }

        // Location list pane.
        if (!panes.list.isEmpty()) {
            var vis = rows.visible(&self, n, panes.list);
            while (vis.next()) |r| {
                const item = self.locations[r.index];
                const is_sel = (r.index == sel);
                const base = rows.start(&self, r.rect, is_sel, buf);
                var rem = r.rect;
                rem = rows.rightFmt(rem, 4, ":{d}", .{item.line}, self.meta_style.over(base), buf);
                rows.cut(rem, item.file, if (is_sel and self.focused) base else self.path_style.over(base), buf);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "peek view switches locations, previews target line, and jumps on enter" {
    const snippet_a = [_][]const u8{
        "pub fn parse(src: []const u8) !Ast {",
        "    return try Parser.init(src).run();",
        "}",
    };
    const snippet_b = [_][]const u8{
        "const ast = try parse(input);",
    };
    var pv: PeekView = .{
        .locations = &.{
            .{ .file = "src/parser.zig", .line = 42, .symbol = "parse", .start_line = 41, .snippet = &snippet_a },
            .{ .file = "src/main.zig", .line = 18, .symbol = "main", .start_line = 18, .snippet = &snippet_b },
        },
    };
    const area = Rect.init(0, 0, 60, 7);

    try testing.expect(pv.handleKey(.{ .code = .down }, area));
    try testing.expectEqual(@as(usize, 1), pv.selected);

    try testing.expect(pv.handleKey(.{ .code = .enter }, area));
    try testing.expectEqual(@as(?usize, 1), pv.takeJump());
    try testing.expect(!pv.is_open);

    pv.is_open = true;
    try testing.expect(pv.handleMouse(.{ .col = 45, .row = 2, .button = .left, .action = .press }, area));
    try testing.expectEqual(@as(usize, 0), pv.selected);

    // Wide UTF-8 preview line renders cleanly.
    const wide_snip = [_][]const u8{"const msg = \"日本語テスト\";"};
    const wide_pv: PeekView = .{
        .locations = &.{.{ .file = "日本語.zig", .line = 1, .start_line = 1, .snippet = &wide_snip }},
    };
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 48, 5));
    defer buf.deinit();
    wide_pv.render(buf.area, &buf);

    try expectRender(testing.allocator, 0, 0, pv, "");
    try expectRender(testing.allocator, 1, 1, PeekView{}, "┌");
}

//! `LineLogView`: `git log -L` evolution viewer tracing how a selected
//! function or line range changed commit by commit.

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

pub const LineEvolutionCommit = struct {
    sha: []const u8,
    summary: []const u8,
    range_label: []const u8 = "L1-10",
    old_snippet: []const u8 = "",
    new_snippet: []const u8 = "",
};

pub const LineLogView = struct {
    symbol_name: []const u8 = "fn()",
    file_path: []const u8 = "",
    commits: []const LineEvolutionCommit = &.{},
    selected: usize = 0,
    open_requested: ?usize = null,
    show_snippets: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No line range evolution",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    sha_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    range_info_style: Style = Style.default.withFg(.cyan),
    old_danger_style: Style = Style.default.withFg(.red),
    new_success_style: Style = Style.default.withFg(.green).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn takeOpen(self: *LineLogView) ?usize {
        const o = self.open_requested;
        self.open_requested = null;
        return o;
    }

    pub fn handleKey(self: *LineLogView, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('s', .{})) {
            self.show_snippets = !self.show_snippets;
            return true;
        }
        const n = self.commits.len;
        if (n == 0) return false;
        const cur: usize = @min(self.selected, n - 1);
        if (key.is(.up) or key.matches('k', .{})) {
            self.selected = cur -| 1;
            return true;
        }
        if (key.is(.down) or key.matches('j', .{})) {
            self.selected = @min(cur + 1, n - 1);
            return true;
        }
        if (key.is(.enter) or key.matches('o', .{})) {
            self.open_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *LineLogView, event: MouseEvent, area: Rect) bool {
        const n = self.commits.len;
        if (n == 0 or area.isEmpty() or !area.contains(event.position())) return false;
        const cur: usize = @min(self.selected, n - 1);
        if (event.action == .scroll_up) {
            self.selected = cur -| 1;
            return true;
        }
        if (event.action == .scroll_down) {
            self.selected = @min(cur + 1, n - 1);
            return true;
        }
        if (event.isLeft(.press)) {
            const has_hdr = self.show_header and area.height > 1;
            const body = rows.below(area, @intFromBool(has_hdr));
            if (body.isEmpty() or !body.contains(event.position())) return false;
            const vis: usize = body.height;
            const top: usize = if (cur >= vis) cur - vis + 1 else 0;
            const next = @min(top + (event.row - body.y), n - 1);
            if (next == cur) self.open_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: LineLogView, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.commits.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const sha_st = self.sha_accent_style.over(self.style);
        const rng_st = self.range_info_style.over(self.style);
        const old_st = self.old_danger_style.over(self.style);
        const new_st = self.new_success_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(hdr, 6, "{d} evolutions", .{n}, rng_st, buf);
            var hbuf: [64]u8 = undefined;
            const htxt = if (self.file_path.len > 0)
                std.fmt.bufPrint(&hbuf, "-L :{s}:{s}", .{ self.symbol_name, self.file_path }) catch self.symbol_name
            else
                self.symbol_name;
            rows.cut(hdr, htxt, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const cm = self.commits[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            rem = rows.left(rem, cm.sha, sha_st, buf);

            var rbuf: [16]u8 = undefined;
            const rtxt = std.fmt.bufPrint(&rbuf, " [{s}] ", .{cm.range_label}) catch " ";
            rem = rows.left(rem, rtxt, rng_st, buf);

            if (self.show_snippets and (cm.old_snippet.len > 0 or cm.new_snippet.len > 0)) {
                if (cm.old_snippet.len > 0) {
                    rem = rows.left(rem, "-", old_st, buf);
                    rem = rows.left(rem, cm.old_snippet, old_st, buf);
                    rem = rows.left(rem, " ", meta, buf);
                }
                if (cm.new_snippet.len > 0) {
                    rem = rows.left(rem, "+", new_st, buf);
                    rows.cut(
                        rem,
                        cm.new_snippet,
                        if (is_sel) self.selected_style.over(self.style) else new_st,
                        buf,
                    );
                }
            } else {
                rows.cut(
                    rem,
                    cm.summary,
                    if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                    buf,
                );
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "line log view steps function line range evolution and toggles diff snippets" {
    var ll: LineLogView = .{
        .symbol_name = "whiskEmulsion",
        .file_path = "sauce.zig",
        .commits = &.{
            .{ .sha = "c401a8e", .summary = "Clamp max temp", .range_label = "L42-56", .old_snippet = "72.0", .new_snippet = "68.5" },
            .{ .sha = "91f20b3", .summary = "Initial ratio", .range_label = "L38-49", .new_snippet = "yolk * 3.0" },
        },
    };
    try testing.expect(ll.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), ll.selected);
    try testing.expect(ll.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), ll.takeOpen());
    try testing.expect(ll.handleKey(.{ .code = .{ .char = 's' } }));
    try testing.expect(!ll.show_snippets);
    try testing.expect(ll.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), ll.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    ll.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, ll, "");
    try expectRender(testing.allocator, 1, 1, LineLogView{}, "N");
}

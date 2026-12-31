//! `TokenStreamView`: live token-chunk inspector revealing token boundaries,
//! vocabulary IDs, visible byte escapes, and generation cadence (`tok/s`).

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const format = @import("../format.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const StreamToken = struct {
    id: u32,
    piece: []const u8,
    latency_ms: f64 = 0,
    special: bool = false,
};

pub const TokenStreamView = struct {
    title: []const u8 = "Token Stream",
    tokens_per_sec: f64 = 0,
    tokens: []const StreamToken = &.{},
    selected: usize = 0,
    show_ids: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No streamed tokens",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    boundary_accent_style: Style = Style.default.withFg(.cyan),
    special_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    fast_success_style: Style = Style.default.withFg(.green),
    border_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn escapePiece(piece: []const u8, out: []u8) []const u8 {
        var pos: usize = 0;
        for (piece) |b| {
            if (b == '\n') {
                if (pos + 2 > out.len) break;
                out[pos] = '\\';
                out[pos + 1] = 'n';
                pos += 2;
            } else if (b == '\t') {
                if (pos + 2 > out.len) break;
                out[pos] = '\\';
                out[pos + 1] = 't';
                pos += 2;
            } else if (b == ' ') {
                if (pos + "·".len > out.len) break;
                @memcpy(out[pos .. pos + "·".len], "·");
                pos += "·".len;
            } else if (b >= 0x21 and b < 0x7f) {
                if (pos + 1 > out.len) break;
                out[pos] = b;
                pos += 1;
            } else {
                const hex = std.fmt.bufPrint(out[pos..], "\\x{X:0>2}", .{b}) catch break;
                pos += hex.len;
            }
        }
        return out[0..pos];
    }

    pub fn handleKey(self: *TokenStreamView, key: Key) bool {
        const n = self.tokens.len;
        if (!self.focused) return false;
        if (key.matches('i', .{})) {
            self.show_ids = !self.show_ids;
            return true;
        }
        if (n == 0) return false;
        const cur: usize = @min(self.selected, n - 1);
        if (key.is(.left) or key.is(.up) or key.matches('h', .{}) or key.matches('k', .{})) {
            self.selected = cur -| 1;
            return true;
        }
        if (key.is(.right) or key.is(.down) or key.matches('l', .{}) or key.matches('j', .{})) {
            self.selected = @min(cur + 1, n - 1);
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *TokenStreamView, event: MouseEvent, area: Rect) bool {
        const n = self.tokens.len;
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
            if (event.row == body.y and body.width > 0) {
                self.selected = @min((@as(usize, event.col - body.x) * n) / @as(usize, body.width), n - 1);
                return true;
            }
            const list_area = rows.below(body, 1);
            if (list_area.contains(event.position())) {
                const vis: usize = list_area.height;
                const top: usize = if (cur >= vis) cur - vis + 1 else 0;
                self.selected = @min(top + (event.row - list_area.y), n - 1);
                return true;
            }
        }
        return false;
    }

    pub fn render(self: TokenStreamView, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.tokens.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const tps = if (std.math.isFinite(self.tokens_per_sec)) std.math.clamp(self.tokens_per_sec, 0, 99_999) else 0;

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var rbuf: [16]u8 = undefined;
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d}tok @ {s} tok/s",
                .{ n, format.compact(tps, &rbuf) },
                self.fast_success_style.over(self.style),
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        // Row 0 of body: token boundary ribbon (`│piece│`).
        var strip = rows.rowRect(body, 0);
        const start_idx: usize = if (sel > 3) sel - 3 else 0;
        const brd_st = self.border_style.over(self.style);
        var idx: usize = start_idx;
        while (idx < n and strip.width > 2) : (idx += 1) {
            const tok = self.tokens[idx];
            const is_sel = idx == sel;
            var ebuf: [32]u8 = undefined;
            const esc = escapePiece(tok.piece, &ebuf);
            var cbuf: [48]u8 = undefined;
            const pill = if (is_sel and self.focused)
                std.fmt.bufPrint(&cbuf, "◆[{s}]", .{esc}) catch esc
            else
                std.fmt.bufPrint(&cbuf, "│{s}", .{esc}) catch esc;
            const st = if (is_sel and self.focused)
                self.selected_style.over(self.style)
            else if (tok.special)
                self.special_warning_style.over(self.style)
            else if (idx % 2 == 0)
                self.boundary_accent_style.over(self.style)
            else
                self.label_style.over(self.style);
            strip = rows.left(strip, pill, st, buf);
        }
        if (strip.width > 0) {
            _ = rows.left(strip, "│", brd_st, buf);
        }

        const list_area = rows.below(body, 1);
        if (list_area.isEmpty()) return;

        const vis: usize = list_area.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < list_area.height and top + r < n) : (r += 1) {
            const tidx = top + r;
            const tok = self.tokens[tidx];
            const is_sel = (tidx == sel) and self.focused;
            const y = list_area.y + r;

            _ = buf.setCell(
                list_area.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (list_area.width <= 2) continue;

            var rem: Rect = .init(list_area.x + 2, y, list_area.width - 2, 1);
            const lat = if (std.math.isFinite(tok.latency_ms)) std.math.clamp(tok.latency_ms, 0, 99_999) else 0;
            var lbuf: [16]u8 = undefined;
            rem = rows.rightFmt(
                rem,
                4,
                "{d}B +{s}ms",
                .{ tok.piece.len, format.compact(lat, &lbuf) },
                meta,
                buf,
            );

            if (self.show_ids) {
                var ibuf: [20]u8 = undefined;
                const id_txt = std.fmt.bufPrint(&ibuf, "#{d:<5} ", .{tok.id}) catch "";
                rem = rows.left(rem, id_txt, meta, buf);
            }

            var ebuf: [40]u8 = undefined;
            const esc = escapePiece(tok.piece, &ebuf);
            const p_st = if (is_sel)
                self.selected_style.over(self.style)
            else if (tok.special)
                self.special_warning_style.over(self.style)
            else
                self.boundary_accent_style.over(self.style);
            rows.cut(rem, esc, p_st, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "token stream view escapes byte pieces and toggles token ids" {
    var ebuf: [32]u8 = undefined;
    try testing.expectEqualStrings("·simmer\\n", TokenStreamView.escapePiece(" simmer\n", &ebuf));

    var tsv: TokenStreamView = .{
        .title = "Token Stream",
        .tokens_per_sec = 84.5,
        .tokens = &.{
            .{ .id = 128000, .piece = "<|bos|>", .latency_ms = 18.2, .special = true },
            .{ .id = 9412, .piece = "Whisk", .latency_ms = 11.4 },
            .{ .id = 3180, .piece = " egg", .latency_ms = 11.1 },
            .{ .id = 198, .piece = "\n", .latency_ms = 10.8 },
        },
    };
    try testing.expect(tsv.handleKey(.{ .code = .right }));
    try testing.expectEqual(@as(usize, 1), tsv.selected);
    try testing.expect(tsv.handleKey(.{ .code = .{ .char = 'i' } }));
    try testing.expect(!tsv.show_ids);
    try testing.expect(tsv.handleMouse(.{ .col = 8, .row = 3, .button = .left, .action = .press }, .init(0, 0, 50, 6)));
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 50, 6));
    defer buf.deinit();
    tsv.render(.init(0, 0, 50, 6), &buf);
    try expectRender(testing.allocator, 0, 0, tsv, "");
    try expectRender(testing.allocator, 1, 1, TokenStreamView{}, "N");
}

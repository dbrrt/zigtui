//! `CsvView`: delimited-text viewer with inferred column widths, sticky header,
//! right-aligned numbers, and horizontal/vertical scrolling without allocating.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");
const text = @import("../text.zig");

const Buffer = buffer_mod.Buffer;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const CsvDelimiter = enum {
    comma,
    tab,
    semicolon,
    pipe,

    pub fn byte(self: CsvDelimiter) u8 {
        return switch (self) {
            .comma => ',',
            .tab => '\t',
            .semicolon => ';',
            .pipe => '|',
        };
    }
};

pub const CsvView = struct {
    source: []const u8 = "",
    delimiter: CsvDelimiter = .comma,
    show_header: bool = true,
    show_row_numbers: bool = true,
    selected: usize = 0,
    offset: usize = 0,
    col_offset: usize = 0,
    picked: ?usize = null,
    empty_text: []const u8 = "No rows",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    accent_style: Style = Style.default.withFg(.cyan),
    gutter_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const max_columns = 16;
    const max_col_width: u16 = 22;

    const Layout = struct {
        total_lines: usize = 0,
        col_count: usize = 0,
        widths: [max_columns]u16 = @splat(0),
    };

    /// Data row index chosen with Enter or double-click, once.
    pub fn takePicked(self: *CsvView) ?usize {
        return rows.take(&self.picked);
    }

    fn nextLine(rest: *[]const u8) ?[]const u8 {
        if (rest.len == 0) return null;
        const nl = std.mem.indexOfScalar(u8, rest.*, '\n');
        const raw = if (nl) |idx| blk: {
            const slice = rest.*[0..idx];
            rest.* = rest.*[idx + 1 ..];
            break :blk slice;
        } else blk: {
            const slice = rest.*;
            rest.* = "";
            break :blk slice;
        };
        return std.mem.trimEnd(u8, raw, "\r");
    }

    fn nextField(line: *[]const u8, done: *bool, sep: u8, unescaped: *[64]u8) []const u8 {
        if (done.*) return "";
        const s = line.*;
        if (s.len > 0 and s[0] == '"') {
            var i: usize = 1;
            var out_len: usize = 0;
            while (i < s.len) {
                if (s[i] == '"') {
                    if (i + 1 < s.len and s[i + 1] == '"') {
                        if (out_len < unescaped.len) {
                            unescaped[out_len] = '"';
                            out_len += 1;
                        }
                        i += 2;
                        continue;
                    }
                    i += 1;
                    break;
                }
                if (out_len < unescaped.len) {
                    unescaped[out_len] = s[i];
                    out_len += 1;
                }
                i += 1;
            }
            while (i < s.len and s[i] != sep) : (i += 1) {}
            if (i < s.len and s[i] == sep) {
                line.* = s[i + 1 ..];
            } else {
                line.* = "";
                done.* = true;
            }
            return unescaped[0..out_len];
        }
        if (std.mem.indexOfScalar(u8, s, sep)) |idx| {
            line.* = s[idx + 1 ..];
            return std.mem.trim(u8, s[0..idx], " ");
        }
        line.* = "";
        done.* = true;
        return std.mem.trim(u8, s, " ");
    }

    fn isNumeric(cell: []const u8) bool {
        if (cell.len == 0) return false;
        var has_digit = false;
        for (cell, 0..) |c, i| {
            if (std.ascii.isDigit(c)) {
                has_digit = true;
            } else if ((c == '-' or c == '+' or c == '$') and i == 0) {
                continue;
            } else if (c == '.' or c == ',') {
                continue;
            } else if (c == '%' and i + 1 == cell.len) {
                continue;
            } else {
                return false;
            }
        }
        return has_digit;
    }

    fn scan(self: CsvView) Layout {
        var out: Layout = .{};
        var rest = self.source;
        const sep = self.delimiter.byte();
        while (nextLine(&rest)) |line_raw| {
            if (line_raw.len == 0 and rest.len == 0) break;
            if (out.total_lines < 128) {
                var line = line_raw;
                var done = false;
                var col: usize = 0;
                var scratch: [64]u8 = undefined;
                while (!done and col < max_columns) : (col += 1) {
                    const cell = nextField(&line, &done, sep, &scratch);
                    const w = @min(max_col_width, @max(@as(u16, 2), text.width(cell)));
                    out.widths[col] = @max(out.widths[col], w);
                }
                out.col_count = @max(out.col_count, col);
            }
            out.total_lines += 1;
        }
        return out;
    }

    fn dataCount(self: CsvView, layout: Layout) usize {
        if (layout.total_lines == 0) return 0;
        return if (self.show_header) layout.total_lines - 1 else layout.total_lines;
    }

    fn bodyArea(self: CsvView, area: Rect, layout: Layout) Rect {
        const has_head = self.show_header and layout.total_lines > 0 and area.height > 1;
        return rows.below(area, @intFromBool(has_head));
    }

    pub fn handleKey(self: *CsvView, key: Key, area: Rect) bool {
        if (!self.focused) return false;
        const layout = self.scan();
        if (key.is(.left) or key.matches('h', .{})) {
            if (self.col_offset == 0) return false;
            self.col_offset -= 1;
            return true;
        }
        if (key.is(.right) or key.matches('l', .{})) {
            const start_col = @min(self.col_offset, layout.col_count -| 1);
            if (start_col + 1 >= layout.col_count) return false;
            self.col_offset = start_col + 1;
            return true;
        }
        const count = self.dataCount(layout);
        const body = self.bodyArea(area, layout);
        return rows.pickKey(self, key, "picked", count, body.height);
    }

    pub fn handleMouse(self: *CsvView, event: MouseEvent, area: Rect) bool {
        const layout = self.scan();
        const count = self.dataCount(layout);
        const body = self.bodyArea(area, layout);
        return rows.pickMouse(self, event, "picked", body, count);
    }

    fn drawCsvRow(
        self: CsvView,
        row: Rect,
        line_raw: []const u8,
        layout: Layout,
        start_col: usize,
        is_header: bool,
        row_num: ?usize,
        gutter_w: u16,
        base: Style,
        buf: *Buffer,
    ) void {
        var rest = row;
        if (gutter_w > 0) {
            if (row_num) |num| {
                var n_buf: [16]u8 = undefined;
                const n_str = std.fmt.bufPrint(&n_buf, "{d}", .{num}) catch "";
                rest = rows.number(rest, n_str, gutter_w, self.gutter_style.over(base), buf);
            } else {
                rest = rows.column(rest, "#", gutter_w, self.gutter_style.over(base), buf);
            }
        }

        var line = line_raw;
        var done = false;
        const sep = self.delimiter.byte();
        var col: usize = 0;
        var scratch: [64]u8 = undefined;
        while (!done and col < layout.col_count and !rest.isEmpty()) : (col += 1) {
            const cell = nextField(&line, &done, sep, &scratch);
            if (col < start_col) continue;
            const w = layout.widths[col];
            if (is_header) {
                rest = rows.column(rest, cell, w, self.header_style.over(base), buf);
            } else if (isNumeric(cell)) {
                rest = rows.number(rest, cell, w, self.accent_style.over(base), buf);
            } else {
                rest = rows.column(rest, cell, w, base, buf);
            }
        }
    }

    pub fn render(self: CsvView, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const layout = self.scan();
        if (layout.total_lines == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, self.meta_style.over(self.style), buf);
            return;
        }

        const count = self.dataCount(layout);
        const start_col = if (layout.col_count == 0) 0 else @min(self.col_offset, layout.col_count - 1);
        var num_buf: [16]u8 = undefined;
        const max_num_str = std.fmt.bufPrint(&num_buf, "{d}", .{@max(count, 1)}) catch "1";
        const gutter_w: u16 = if (self.show_row_numbers) @intCast(@max(1, max_num_str.len)) else 0;

        var rest_src = self.source;
        const has_head = self.show_header and area.height > 1;
        if (self.show_header) {
            const head_line = nextLine(&rest_src) orelse "";
            if (has_head) {
                const top = rows.rowRect(area, 0);
                buf.fill(top, " ", self.style);
                self.drawCsvRow(top, head_line, layout, start_col, true, null, gutter_w, self.style, buf);
            } else if (count == 0) {
                self.drawCsvRow(rows.rowRect(area, 0), head_line, layout, start_col, true, null, gutter_w, self.style, buf);
                return;
            }
        }

        if (count == 0) return;
        const body = self.bodyArea(area, layout);
        if (body.isEmpty()) return;
        const vp = rows.viewport(self, count, body.height);

        var idx: usize = 0;
        while (idx < vp.offset) : (idx += 1) {
            _ = nextLine(&rest_src) orelse return;
        }

        var k: usize = 0;
        while (k < body.height and idx < count) : ({
            k += 1;
            idx += 1;
        }) {
            const data_line = nextLine(&rest_src) orelse break;
            const rect = rows.rowRect(body, k);
            const current = idx == @min(self.selected, count - 1);
            const base = rows.start(self, rect, current, buf);
            self.drawCsvRow(rect, data_line, layout, start_col, false, idx + 1, gutter_w, base, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "csv view infers widths, aligns numbers and scrolls columns" {
    var csv: CsvView = .{
        .source = "dish,qty,price\nramen,14,15.50\ngyoza,8,7.00\n",
    };
    try expectRender(testing.allocator, 24, 3, csv,
        \\# dish  qty price
        \\1 ramen  14 15.50
        \\2 gyoza   8  7.00
    );
    const area: Rect = .init(0, 0, 24, 3);
    try testing.expect(csv.handleKey(.{ .code = .right }, area));
    try expectRender(testing.allocator, 24, 3, csv,
        \\# qty price
        \\1  14 15.50
        \\2   8  7.00
    );
    try testing.expect(csv.handleKey(.{ .code = .enter }, area));
    try testing.expectEqual(@as(usize, 0), csv.takePicked().?);
    try expectRender(testing.allocator, 0, 0, csv, "");
    try expectRender(testing.allocator, 1, 1, CsvView{}, "N");
}

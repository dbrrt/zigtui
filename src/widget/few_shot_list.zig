//! `FewShotList`: curated input/output prompt examples with enable toggles,
//! token counts, active-token rollup, and inline pair preview.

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

pub const FewShotExample = struct {
    label: []const u8 = "",
    input: []const u8,
    output: []const u8,
    tokens: u32 = 0,
    enabled: bool = true,
};

pub const FewShotList = struct {
    examples: []const FewShotExample = &.{},
    show_header: bool = true,
    show_preview: bool = true,
    selected: usize = 0,
    offset: usize = 0,
    toggled: ?usize = null,
    empty_text: []const u8 = "No few-shot examples",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    on_success_style: Style = Style.default.withFg(.green),
    input_accent_style: Style = Style.default.withFg(.cyan),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Example index toggled with Space/Enter or double-click, once.
    pub fn takeToggled(self: *FewShotList) ?usize {
        return rows.take(&self.toggled);
    }

    fn previewRows(self: FewShotList, area: Rect) usize {
        if (!self.show_preview or self.examples.len == 0) return 0;
        const hdr: usize = @intFromBool(self.show_header and area.height > 1);
        return if (area.height >= hdr + 4) 2 else 0;
    }

    fn listArea(self: FewShotList, area: Rect) Rect {
        const hdr: usize = @intFromBool(self.show_header and area.height > 1);
        const prev = self.previewRows(area);
        const below_hdr = rows.below(area, hdr);
        return .init(below_hdr.x, below_hdr.y, below_hdr.width, below_hdr.height -| @as(u16, @intCast(prev)));
    }

    pub fn handleKey(self: *FewShotList, key: Key, area: Rect) bool {
        const n = self.examples.len;
        if (!self.focused or n == 0) return false;
        if (key.matches(' ', .{}) or key.is(.enter)) {
            self.toggled = @min(self.selected, n - 1);
            return true;
        }
        return rows.handleKey(self, key, n, self.listArea(area).height);
    }

    pub fn handleMouse(self: *FewShotList, event: MouseEvent, area: Rect) bool {
        const list = self.listArea(area);
        const hit = rows.handleMouse(self, event, list, self.examples.len);
        if (hit == .row and (event.clicks == 2 or event.col < list.x +| 4)) {
            self.toggled = hit.row;
        }
        return hit != .none;
    }

    pub fn render(self: FewShotList, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        var active_count: usize = 0;
        var active_tokens: u64 = 0;
        for (self.examples) |ex| {
            if (ex.enabled) {
                active_count += 1;
                active_tokens +|= @min(ex.tokens, 10_000_000);
            }
        }

        if (self.show_header and area.height > 1) {
            var tbuf: [32]u8 = undefined;
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                8,
                "{d}/{d} · {s} tok",
                .{ active_count, self.examples.len, format.compact(@floatFromInt(active_tokens), &tbuf) },
                meta,
                buf,
            );
            rows.cut(hdr, "few-shot examples", self.header_style.over(self.style), buf);
        }

        const list = self.listArea(area);
        if (list.isEmpty()) return;
        if (self.examples.len == 0) {
            rows.cut(rows.rowRect(list, 0), self.empty_text, meta, buf);
            return;
        }

        const sel = @min(self.selected, self.examples.len - 1);
        var it = rows.visible(self, self.examples.len, list);
        while (it.next()) |row| {
            const ex = self.examples[row.index];
            const current = row.index == sel;
            const base = rows.start(self, row.rect, current, buf);
            const row_meta = self.meta_style.over(base);

            const box: []const u8 = if (ex.enabled) "[x] " else "[ ] ";
            const box_st = if (ex.enabled) self.on_success_style.over(base) else row_meta;
            var rest = rows.left(row.rect, box, box_st, buf);

            var tbuf: [32]u8 = undefined;
            const tok_txt = format.compact(@floatFromInt(@min(ex.tokens, 10_000_000)), &tbuf);
            rest = rows.rightFmt(rest, 6, "{s}t", .{tok_txt}, row_meta, buf);

            const summary = if (ex.label.len > 0) ex.label else ex.input;
            const txt_st = if (ex.enabled) base else row_meta;
            rows.cut(rest, summary, txt_st, buf);
        }

        if (self.previewRows(area) == 2) {
            const ex = self.examples[sel];
            var r_in = rows.rowRect(area, area.height - 2);
            r_in = rows.left(r_in, "in:  ", self.input_accent_style.over(self.style), buf);
            rows.cut(r_in, ex.input, meta, buf);

            var r_out = rows.rowRect(area, area.height - 1);
            r_out = rows.left(r_out, "out: ", self.on_success_style.over(self.style), buf);
            rows.cut(r_out, ex.output, meta, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "few shot list renders toggles, token rollup, pair preview and toggles selection" {
    var fs: FewShotList = .{
        .examples = &.{
            .{ .label = "allergy check", .input = "table 4 no sesame", .output = "hold rayu, sub negi", .tokens = 42, .enabled = true },
            .{ .label = "split check", .input = "split 3 ways", .output = "3 equal seats", .tokens = 28, .enabled = false },
        },
    };
    try expectRender(
        testing.allocator,
        42,
        5,
        fs,
        \\few-shot examples             1/2 · 42 tok
        \\[x] allergy check                      42t
        \\[ ] split check                        28t
        \\in:  table 4 no sesame
        \\out: hold rayu, sub negi
        ,
    );
    const area: Rect = .init(0, 0, 42, 5);
    try testing.expect(fs.handleKey(.{ .code = .{ .char = ' ' } }, area));
    try testing.expectEqual(@as(usize, 0), fs.takeToggled().?);
    try expectRender(testing.allocator, 0, 0, fs, "");
    try expectRender(testing.allocator, 1, 1, FewShotList{}, "N");
}

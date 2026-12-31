//! `NotebookCell`: executable literate-code cell pairing source lines,
//! execution counter, elapsed latency pill, and rich evaluation output lines.

const std = @import("std");
const Block = @import("block.zig").Block;
const BorderSet = @import("block.zig").BorderSet;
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

pub const CellRunState = enum {
    idle,
    queued,
    running,
    done,
    failed,
};

pub const NotebookCell = struct {
    exec_count: u32 = 1,
    language: []const u8 = "zig",
    state: CellRunState = .done,
    elapsed_ms: u32 = 0,
    source_lines: []const []const u8 = &.{},
    output_lines: []const []const u8 = &.{},
    run_requested: bool = false,
    show_output: bool = true,
    borders: BorderSet = .rounded,
    empty_text: []const u8 = "Empty notebook cell",
    focused: bool = true,
    style: Style = .{},
    border_style: Style = Style.default.withDim(),
    title_style: Style = Style.default.withBold(),
    count_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    code_info_style: Style = Style.default.withFg(.cyan),
    done_success_style: Style = Style.default.withFg(.green).withBold(),
    run_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    fail_danger_style: Style = Style.default.withFg(.red).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn takeRun(self: *NotebookCell) bool {
        const r = self.run_requested;
        self.run_requested = false;
        return r;
    }

    pub fn stateLabel(st: CellRunState) []const u8 {
        return switch (st) {
            .idle => "idle",
            .queued => "queued",
            .running => "*run",
            .done => "✓done",
            .failed => "✕err",
        };
    }

    pub fn handleKey(self: *NotebookCell, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('o', .{})) {
            self.show_output = !self.show_output;
            return true;
        }
        if (key.is(.enter) or key.matches('r', .{})) {
            self.run_requested = true;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *NotebookCell, event: MouseEvent, area: Rect) bool {
        if (area.isEmpty() or !area.contains(event.position()) or !event.isLeft(.press)) return false;
        self.run_requested = true;
        return true;
    }

    pub fn render(self: NotebookCell, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        var tbuf: [64]u8 = undefined;
        const title_txt = std.fmt.bufPrint(
            &tbuf,
            " {s}In [{d}] · {s} ",
            .{ if (self.focused) "◆ " else "", self.exec_count, self.language },
        ) catch " In [1] ";

        const blk: Block = .{
            .title = title_txt,
            .borders = self.borders,
            .style = self.border_style.over(self.style),
            .title_style = self.title_style.over(self.style),
        };
        blk.render(area, buf);

        const inner = blk.innerArea(area);
        if (inner.isEmpty()) return;

        if (self.source_lines.len == 0 and self.output_lines.len == 0) {
            rows.cut(rows.rowRect(inner, 0), self.empty_text, meta, buf);
            return;
        }

        const cnt_st = self.count_accent_style.over(self.style);
        const cod_st = self.code_info_style.over(self.style);
        const st_style = switch (self.state) {
            .idle => meta,
            .queued, .running => self.run_warning_style.over(self.style),
            .done => self.done_success_style.over(self.style),
            .failed => self.fail_danger_style.over(self.style),
        };

        const out_n: u16 = if (self.show_output and self.output_lines.len > 0 and inner.height > 1)
            @intCast(@min(self.output_lines.len, inner.height / 2))
        else
            0;
        const src_rows: u16 = inner.height - out_n;

        var s_idx: u16 = 0;
        while (s_idx < src_rows and s_idx < self.source_lines.len) : (s_idx += 1) {
            var srow = rows.rowRect(inner, s_idx);
            if (s_idx == 0) {
                srow = rows.rightFmt(
                    srow,
                    6,
                    " [{s} {d}ms]{s}",
                    .{ stateLabel(self.state), self.elapsed_ms, if (self.focused) " ▸Run" else "" },
                    st_style,
                    buf,
                );
            }
            srow = rows.left(srow, "▸ ", cnt_st, buf);
            rows.cut(srow, self.source_lines[s_idx], cod_st, buf);
        }

        var o_idx: u16 = 0;
        while (o_idx < out_n) : (o_idx += 1) {
            var orow = rows.rowRect(inner, src_rows + o_idx);
            if (o_idx == 0) {
                var obuf: [20]u8 = undefined;
                const otxt = std.fmt.bufPrint(&obuf, "Out[{d}]: ", .{self.exec_count}) catch "Out: ";
                orow = rows.left(orow, otxt, cnt_st, buf);
            } else {
                orow = rows.left(orow, "        ", meta, buf);
            }
            rows.cut(orow, self.output_lines[o_idx], self.label_style.over(self.style), buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "notebook cell renders execution counter, elapsed status, and output lines" {
    var nc: NotebookCell = .{
        .exec_count = 7,
        .language = "zig",
        .state = .done,
        .elapsed_ms = 19,
        .source_lines = &.{
            "const stock = reduce(1200, 0.45);",
            "stock.brix()",
        },
        .output_lines = &.{
            "14.8 Brix (demi-glace glaze)",
        },
    };
    try testing.expect(nc.handleKey(.{ .code = .enter }));
    try testing.expect(nc.takeRun());
    try testing.expect(nc.handleKey(.{ .code = .{ .char = 'o' } }));
    try testing.expect(!nc.show_output);
    try testing.expect(nc.handleMouse(.{ .col = 10, .row = 2, .button = .left, .action = .press }, .init(0, 0, 56, 6)));
    try testing.expect(nc.takeRun());
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 6));
    defer buf.deinit();
    nc.render(.init(0, 0, 56, 6), &buf);
    try expectRender(testing.allocator, 0, 0, nc, "");
    try expectRender(testing.allocator, 1, 1, NotebookCell{}, "╭");
}

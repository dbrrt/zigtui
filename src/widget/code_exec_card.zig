//! `CodeExecCard`: sandboxed code-interpreter cell displaying language tag,
//! optional stdin line, stdout/stderr stream lines, exit code, and runtime.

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

pub const ExecStreamLine = struct {
    is_stderr: bool = false,
    text: []const u8,
};

pub const CodeExecCard = struct {
    title: []const u8 = "Sandbox Exec",
    language: []const u8 = "python",
    stdin_preview: []const u8 = "",
    output: []const ExecStreamLine = &.{},
    exit_code: i32 = 0,
    runtime_ms: u32 = 0,
    memory_mb: u32 = 0,
    selected: usize = 0,
    show_stderr_only: bool = false,
    show_header: bool = true,
    empty_text: []const u8 = "No execution output",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    lang_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    ok_success_style: Style = Style.default.withFg(.green).withBold(),
    err_danger_style: Style = Style.default.withFg(.red).withBold(),
    stdin_info_style: Style = Style.default.withFg(.magenta),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn stderrCount(self: CodeExecCard) usize {
        var count: usize = 0;
        for (self.output) |ln| {
            if (ln.is_stderr) count += 1;
        }
        return count;
    }

    fn visibleCount(self: CodeExecCard) usize {
        return if (self.show_stderr_only) self.stderrCount() else self.output.len;
    }

    fn nthVisible(self: CodeExecCard, target: usize) ?ExecStreamLine {
        var seen: usize = 0;
        for (self.output) |ln| {
            if (self.show_stderr_only and !ln.is_stderr) continue;
            if (seen == target) return ln;
            seen += 1;
        }
        return null;
    }

    pub fn handleKey(self: *CodeExecCard, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('e', .{})) {
            self.show_stderr_only = !self.show_stderr_only;
            self.selected = 0;
            return true;
        }
        const n = self.visibleCount();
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
        return false;
    }

    pub fn handleMouse(self: *CodeExecCard, event: MouseEvent, area: Rect) bool {
        if (area.isEmpty() or !area.contains(event.position())) return false;
        const n = self.visibleCount();
        if (event.action == .scroll_up and n > 0) {
            const cur: usize = @min(self.selected, n - 1);
            self.selected = cur -| 1;
            return true;
        }
        if (event.action == .scroll_down and n > 0) {
            const cur: usize = @min(self.selected, n - 1);
            self.selected = @min(cur + 1, n - 1);
            return true;
        }
        if (event.isLeft(.press)) {
            const has_hdr = self.show_header and area.height > 1;
            if (has_hdr and event.row == area.y) {
                self.show_stderr_only = !self.show_stderr_only;
                self.selected = 0;
                return true;
            }
            const body = rows.below(area, @intFromBool(has_hdr));
            if (body.isEmpty() or !body.contains(event.position()) or n == 0) return false;
            const stdin_rows: u16 = @intFromBool(self.stdin_preview.len > 0 and body.height > 1);
            const list_area = rows.below(body, stdin_rows);
            if (!list_area.contains(event.position())) return false;
            const cur: usize = @min(self.selected, n - 1);
            const vis: usize = list_area.height;
            const top: usize = if (cur >= vis) cur - vis + 1 else 0;
            self.selected = @min(top + (event.row - list_area.y), n - 1);
            return true;
        }
        return false;
    }

    pub fn render(self: CodeExecCard, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);
        const exit_st = if (self.exit_code == 0)
            self.ok_success_style.over(self.style)
        else
            self.err_danger_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{s} exit:{d} {d}ms {d}MB{s}",
                .{
                    if (self.exit_code == 0) "✓" else "✕",
                    self.exit_code,
                    self.runtime_ms,
                    self.memory_mb,
                    if (self.show_stderr_only) " [ERR]" else "",
                },
                exit_st,
                buf,
            );
            var tbuf: [56]u8 = undefined;
            const full_t = std.fmt.bufPrint(&tbuf, "{s} [{s}]", .{ self.title, self.language }) catch self.title;
            rows.cut(hdr, full_t, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        var row_off: u16 = 0;
        if (self.stdin_preview.len > 0 and body.height > 1) {
            var in_row = rows.rowRect(body, 0);
            in_row = rows.left(in_row, "  in < ", self.stdin_info_style.over(self.style), buf);
            rows.cut(in_row, self.stdin_preview, meta, buf);
            row_off = 1;
        }

        const list_area = rows.below(body, row_off);
        if (list_area.isEmpty()) return;

        const n = self.visibleCount();
        if (n == 0) {
            const msg = if (self.show_stderr_only) "No stderr lines" else self.empty_text;
            rows.cut(rows.rowRect(list_area, 0), msg, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const vis: usize = list_area.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;
        const err_st = self.err_danger_style.over(self.style);
        const out_st = self.lang_accent_style.over(self.style);

        var r: u16 = 0;
        while (r < list_area.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const ln = self.nthVisible(idx) orelse break;
            const is_sel = (idx == sel) and self.focused;
            const y = list_area.y + r;

            _ = buf.setCell(
                list_area.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (list_area.width <= 2) continue;

            var rem: Rect = .init(list_area.x + 2, y, list_area.width - 2, 1);
            rem = rows.left(
                rem,
                if (ln.is_stderr) "err│ " else "out│ ",
                if (ln.is_stderr) err_st else out_st,
                buf,
            );
            rows.cut(
                rem,
                ln.text,
                if (is_sel) self.selected_style.over(self.style) else if (ln.is_stderr) err_st else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "code exec card renders stdout and stderr tails and filters stderr" {
    var cec: CodeExecCard = .{
        .title = "Recipe Solver",
        .language = "python3",
        .stdin_preview = "hydration(flour_g=1000, water_g=720)",
        .exit_code = 0,
        .runtime_ms = 64,
        .memory_mb = 38,
        .output = &.{
            .{ .text = "dough_mass = 1742g (2.2% salt)" },
            .{ .is_stderr = true, .text = "warn: starter activity assumed 100%" },
            .{ .text = "bulk_ferment = 4.5h @ 24C" },
        },
    };
    try testing.expectEqual(@as(usize, 1), cec.stderrCount());
    try testing.expect(cec.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), cec.selected);
    try testing.expect(cec.handleKey(.{ .code = .{ .char = 'e' } }));
    try testing.expect(cec.show_stderr_only);
    try testing.expect(cec.handleMouse(.{ .col = 6, .row = 0, .button = .left, .action = .press }, .init(0, 0, 52, 6)));
    try testing.expect(!cec.show_stderr_only);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 52, 6));
    defer buf.deinit();
    cec.render(.init(0, 0, 52, 6), &buf);
    try expectRender(testing.allocator, 0, 0, cec, "");
    try expectRender(testing.allocator, 1, 1, CodeExecCard{}, "N");
}

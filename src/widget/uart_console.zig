//! `UartConsole`: serial port monitor pairing baud/parity status bar,
//! timestamped `RX`/`TX` hex+ASCII frame split, and line-ending selector.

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

pub const UartDirection = enum {
    rx,
    tx,
};

pub const UartLineEnding = enum(u8) {
    crlf = 0,
    lf = 1,
    cr = 2,
    raw_hex = 3,
};

pub const UartFrameRow = struct {
    timestamp_ms: u32 = 0,
    dir: UartDirection = .rx,
    ascii_payload: []const u8,
    hex_bytes: []const u8 = "",
    framing_err: bool = false,
};

pub const UartConsole = struct {
    port_spec: []const u8 = "/dev/ttyUSB0 115200 8N1",
    line_ending: UartLineEnding = .crlf,
    frames: []const UartFrameRow = &.{},
    selected: usize = 0,
    line_ending_changed: ?UartLineEnding = null,
    show_hex: bool = true,
    show_timestamps: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No UART serial frames captured",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    rx_success_style: Style = Style.default.withFg(.green).withBold(),
    tx_info_style: Style = Style.default.withFg(.cyan).withBold(),
    err_danger_style: Style = Style.default.withFg(.red).withBold(),
    hex_accent_style: Style = Style.default.withFg(.yellow),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn endingBadge(le: UartLineEnding) []const u8 {
        return switch (le) {
            .crlf => "CRLF",
            .lf => "LF",
            .cr => "CR",
            .raw_hex => "RAW",
        };
    }

    pub fn dirTag(d: UartDirection) []const u8 {
        return switch (d) {
            .rx => "RX◂",
            .tx => "TX▸",
        };
    }

    pub fn errorCount(self: UartConsole) usize {
        var count: usize = 0;
        for (self.frames) |f| {
            if (f.framing_err) count += 1;
        }
        return count;
    }

    pub fn takeLineEndingChange(self: *UartConsole) ?UartLineEnding {
        const req = self.line_ending_changed;
        self.line_ending_changed = null;
        return req;
    }

    fn cycleLineEnding(self: *UartConsole) void {
        const next_idx: u8 = (@as(u8, @intFromEnum(self.line_ending)) + 1) % 4;
        self.line_ending = @enumFromInt(next_idx);
        self.line_ending_changed = self.line_ending;
    }

    pub fn handleKey(self: *UartConsole, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('h', .{})) {
            self.show_hex = !self.show_hex;
            return true;
        }
        if (key.matches('t', .{})) {
            self.show_timestamps = !self.show_timestamps;
            return true;
        }
        if (key.matches('e', .{})) {
            self.cycleLineEnding();
            return true;
        }
        const n = self.frames.len;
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
        if (key.is(.enter)) {
            self.cycleLineEnding();
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *UartConsole, event: MouseEvent, area: Rect) bool {
        const n = self.frames.len;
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
            if (has_hdr and event.row == area.y) {
                self.cycleLineEnding();
                return true;
            }
            const body = rows.below(area, @intFromBool(has_hdr));
            if (body.isEmpty() or !body.contains(event.position())) return false;
            const vis: usize = body.height;
            const top: usize = if (cur >= vis) cur - vis + 1 else 0;
            const next = @min(top + (event.row - body.y), n - 1);
            if (next == cur) self.cycleLineEnding();
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: UartConsole, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.frames.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const rx_st = self.rx_success_style.over(self.style);
        const tx_st = self.tx_info_style.over(self.style);
        const err_st = self.err_danger_style.over(self.style);
        const hex_st = self.hex_accent_style.over(self.style);
        const errs = self.errorCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "[{s}] {d} ferr",
                .{ endingBadge(self.line_ending), errs },
                if (errs > 0) err_st else rx_st,
                buf,
            );
            rows.cut(hdr, self.port_spec, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const f = self.frames[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const d_st = if (f.framing_err) err_st else switch (f.dir) {
                .rx => rx_st,
                .tx => tx_st,
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);

            if (f.framing_err) {
                rem = rows.right(rem, " [FERR]", 4, err_st, buf);
            }
            if (self.show_hex and f.hex_bytes.len > 0) {
                rem = rows.rightFmt(rem, 6, " |{s}|", .{f.hex_bytes}, hex_st, buf);
            }

            if (self.show_timestamps) {
                var ts_buf: [16]u8 = undefined;
                const ts = std.fmt.bufPrint(&ts_buf, "{d}ms ", .{f.timestamp_ms}) catch "";
                rem = rows.left(rem, ts, meta, buf);
            }

            rem = rows.left(rem, dirTag(f.dir), d_st, buf);
            rem = rows.left(rem, " ", meta, buf);

            rows.cut(
                rem,
                f.ascii_payload,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "uart console cycles line ending and toggles hex and timestamps" {
    var uc: UartConsole = .{
        .frames = &.{
            .{ .timestamp_ms = 104, .dir = .tx, .ascii_payload = "AT+TEMP?", .hex_bytes = "41 54 3F" },
            .{ .timestamp_ms = 112, .dir = .rx, .ascii_payload = "+TEMP:92.4", .hex_bytes = "2B 39 32", .framing_err = true },
        },
    };
    try testing.expectEqual(@as(usize, 1), uc.errorCount());
    try testing.expect(uc.handleKey(.{ .code = .{ .char = 'e' } }));
    try testing.expectEqual(@as(?UartLineEnding, .lf), uc.takeLineEndingChange());
    try testing.expect(uc.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), uc.selected);
    try testing.expect(uc.handleKey(.{ .code = .{ .char = 'h' } }));
    try testing.expect(!uc.show_hex);
    try testing.expect(uc.handleKey(.{ .code = .{ .char = 't' } }));
    try testing.expect(!uc.show_timestamps);
    try testing.expect(uc.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), uc.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    uc.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, uc, "");
    try expectRender(testing.allocator, 1, 1, UartConsole{}, "N");
}

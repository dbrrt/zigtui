//! `ToolchainPicker`: installed compiler and SDK versions list (`0.16.0`,
//! `nightly`, cross targets) with active pin and SHA-256 digest prefix.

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

pub const ToolchainEntry = struct {
    version: []const u8,
    channel: []const u8 = "release",
    target: []const u8 = "native",
    sha256: []const u8 = "",
    active: bool = false,
};

pub const ToolchainPicker = struct {
    title: []const u8 = "Installed Toolchains",
    toolchains: []const ToolchainEntry = &.{},
    selected: usize = 0,
    pin_requested: ?usize = null,
    show_checksum: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No toolchains installed",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    active_success_style: Style = Style.default.withFg(.green).withBold(),
    nightly_warning_style: Style = Style.default.withFg(.yellow),
    target_info_style: Style = Style.default.withFg(.cyan),
    hash_muted_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn activeIndex(self: ToolchainPicker) ?usize {
        for (self.toolchains, 0..) |tc, idx| {
            if (tc.active) return idx;
        }
        return null;
    }

    pub fn takePin(self: *ToolchainPicker) ?usize {
        const p = self.pin_requested;
        self.pin_requested = null;
        return p;
    }

    pub fn handleKey(self: *ToolchainPicker, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('h', .{})) {
            self.show_checksum = !self.show_checksum;
            return true;
        }
        const n = self.toolchains.len;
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
        if (key.is(.enter) or key.matches('p', .{})) {
            self.pin_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *ToolchainPicker, event: MouseEvent, area: Rect) bool {
        const n = self.toolchains.len;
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
            if (next == cur) self.pin_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: ToolchainPicker, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.toolchains.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const act_st = self.active_success_style.over(self.style);
        const ngt_st = self.nightly_warning_style.over(self.style);
        const trg_st = self.target_info_style.over(self.style);
        const hsh_st = self.hash_muted_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            if (self.activeIndex()) |ai| {
                hdr = rows.rightFmt(hdr, 6, "pin: {s}", .{self.toolchains[ai].version}, act_st, buf);
            } else {
                hdr = rows.rightFmt(hdr, 6, "{d} installed", .{n}, meta, buf);
            }
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const tc = self.toolchains[idx];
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
            if (self.show_checksum and tc.sha256.len > 0) {
                rem = rows.rightFmt(rem, 4, " sha:{s}", .{tc.sha256}, hsh_st, buf);
            }

            rem = rows.left(
                rem,
                if (tc.active) "● " else "· ",
                if (tc.active) act_st else meta,
                buf,
            );

            var vbuf: [24]u8 = undefined;
            const vtxt = std.fmt.bufPrint(&vbuf, "{s:<12} ", .{tc.version}) catch tc.version;
            rem = rows.left(
                rem,
                vtxt,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );

            const is_nightly = std.mem.eql(u8, tc.channel, "nightly") or std.mem.eql(u8, tc.channel, "dev");
            var cbuf: [16]u8 = undefined;
            const ctxt = std.fmt.bufPrint(&cbuf, "[{s}] ", .{tc.channel}) catch "";
            rem = rows.left(rem, ctxt, if (is_nightly) ngt_st else act_st, buf);

            rows.cut(rem, tc.target, trg_st, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "toolchain picker identifies active compiler pin and switches checksum view" {
    var tp: ToolchainPicker = .{
        .toolchains = &.{
            .{ .version = "zig-0.16.0", .channel = "release", .target = "aarch64-macos", .sha256 = "9f41c8a", .active = true },
            .{ .version = "zig-0.17.0-dev", .channel = "nightly", .target = "x86_64-linux", .sha256 = "3b8e20d" },
        },
    };
    try testing.expectEqual(@as(?usize, 0), tp.activeIndex());
    try testing.expect(tp.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), tp.selected);
    try testing.expect(tp.handleKey(.{ .code = .{ .char = 'p' } }));
    try testing.expectEqual(@as(?usize, 1), tp.takePin());
    try testing.expect(tp.handleKey(.{ .code = .{ .char = 'h' } }));
    try testing.expect(!tp.show_checksum);
    try testing.expect(tp.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), tp.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    tp.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, tp, "");
    try expectRender(testing.allocator, 1, 1, ToolchainPicker{}, "N");
}

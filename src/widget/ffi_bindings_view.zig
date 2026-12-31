//! `FfiBindingsView`: C header-to-host binding inspector pairing extern
//! declarations, ABI calling conventions, and struct size checks.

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

pub const FfiAbiStatus = enum {
    verified,
    mismatch,
    unchecked,
};

pub const FfiSymbolBinding = struct {
    c_decl: []const u8,
    host_sig: []const u8,
    abi: []const u8 = "C",
    size_bytes: u16 = 0,
    status: FfiAbiStatus = .verified,
};

pub const FfiBindingsView = struct {
    title: []const u8 = "FFI Bindings",
    header_name: []const u8 = "ffi.h",
    bindings: []const FfiSymbolBinding = &.{},
    selected: usize = 0,
    recheck_requested: ?usize = null,
    show_abi: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No extern bindings",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    ok_success_style: Style = Style.default.withFg(.green).withBold(),
    err_danger_style: Style = Style.default.withFg(.red).withBold(),
    warn_warning_style: Style = Style.default.withFg(.yellow),
    c_info_style: Style = Style.default.withFg(.cyan),
    host_accent_style: Style = Style.default.withFg(.magenta),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn mismatchCount(self: FfiBindingsView) usize {
        var count: usize = 0;
        for (self.bindings) |b| {
            if (b.status == .mismatch) count += 1;
        }
        return count;
    }

    pub fn takeRecheck(self: *FfiBindingsView) ?usize {
        const r = self.recheck_requested;
        self.recheck_requested = null;
        return r;
    }

    pub fn statusGlyph(st: FfiAbiStatus) []const u8 {
        return switch (st) {
            .verified => "✓",
            .mismatch => "✕",
            .unchecked => "?",
        };
    }

    pub fn handleKey(self: *FfiBindingsView, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('a', .{})) {
            self.show_abi = !self.show_abi;
            return true;
        }
        const n = self.bindings.len;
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
        if (key.is(.enter) or key.matches('r', .{})) {
            self.recheck_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *FfiBindingsView, event: MouseEvent, area: Rect) bool {
        const n = self.bindings.len;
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
            if (next == cur) self.recheck_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: FfiBindingsView, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.bindings.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const ok_st = self.ok_success_style.over(self.style);
        const err_st = self.err_danger_style.over(self.style);
        const wrn_st = self.warn_warning_style.over(self.style);
        const c_st = self.c_info_style.over(self.style);
        const hst_st = self.host_accent_style.over(self.style);

        const mis = self.mismatchCount();
        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{s} ({d} mismatch)",
                .{ self.header_name, mis },
                if (mis > 0) err_st else ok_st,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const bd = self.bindings[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const s_st = switch (bd.status) {
                .verified => ok_st,
                .mismatch => err_st,
                .unchecked => wrn_st,
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (self.show_abi) {
                if (bd.size_bytes > 0) {
                    rem = rows.rightFmt(rem, 4, " [{s} {d}B]", .{ bd.abi, bd.size_bytes }, meta, buf);
                } else {
                    rem = rows.rightFmt(rem, 4, " [{s}]", .{bd.abi}, meta, buf);
                }
            }

            var sbuf: [8]u8 = undefined;
            const stxt = std.fmt.bufPrint(&sbuf, "[{s}] ", .{statusGlyph(bd.status)}) catch "";
            rem = rows.left(rem, stxt, s_st, buf);

            rem = rows.left(
                rem,
                bd.c_decl,
                if (is_sel) self.selected_style.over(self.style) else c_st,
                buf,
            );
            rem = rows.left(rem, " <=> ", meta, buf);
            rows.cut(rem, bd.host_sig, hst_st, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "ffi bindings view detects ABI size mismatches and triggers layout recheck" {
    var fb: FfiBindingsView = .{
        .header_name = "espresso.h",
        .bindings = &.{
            .{ .c_decl = "struct boiler_t", .host_sig = "extern struct Boiler", .abi = "C", .size_bytes = 24, .status = .verified },
            .{ .c_decl = "pump_bar(float)", .host_sig = "fn(f32) callconv(.c)", .abi = "sysv", .status = .mismatch },
        },
    };
    try testing.expectEqual(@as(usize, 1), fb.mismatchCount());
    try testing.expect(fb.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), fb.selected);
    try testing.expect(fb.handleKey(.{ .code = .{ .char = 'r' } }));
    try testing.expectEqual(@as(?usize, 1), fb.takeRecheck());
    try testing.expect(fb.handleKey(.{ .code = .{ .char = 'a' } }));
    try testing.expect(!fb.show_abi);
    try testing.expect(fb.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), fb.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    fb.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, fb, "");
    try expectRender(testing.allocator, 1, 1, FfiBindingsView{}, "N");
}

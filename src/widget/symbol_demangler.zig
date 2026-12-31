//! `SymbolDemangler`: mangled-to-demangled symbol inspector breaking down
//! namespace, generic arguments, ABI tag, and calling convention.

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

pub const MangledAbiScheme = enum {
    itanium_cxx,
    rust_v0,
    zig_native,
    msvc,
};

pub const SymbolPartRow = struct {
    part_kind: []const u8,
    value: []const u8,
};

pub const SymbolDemangler = struct {
    mangled: []const u8 = "_ZN5sauce9clampTempEf",
    demangled: []const u8 = "sauce::clampTemp(float)",
    scheme: MangledAbiScheme = .itanium_cxx,
    calling_conv: []const u8 = "sysv64",
    parts: []const SymbolPartRow = &.{},
    selected: usize = 0,
    copy_requested: bool = false,
    show_mangled: bool = true,
    show_header: bool = true,
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    demangled_success_style: Style = Style.default.withFg(.green).withBold(),
    abi_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    kind_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn schemeLabel(s: MangledAbiScheme) []const u8 {
        return switch (s) {
            .itanium_cxx => "Itanium C++",
            .rust_v0 => "Rust v0",
            .zig_native => "Zig Native",
            .msvc => "MSVC",
        };
    }

    pub fn takeCopy(self: *SymbolDemangler) bool {
        const c = self.copy_requested;
        self.copy_requested = false;
        return c;
    }

    pub fn handleKey(self: *SymbolDemangler, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('m', .{})) {
            self.show_mangled = !self.show_mangled;
            return true;
        }
        if (key.matches('y', .{}) or key.is(.enter)) {
            self.copy_requested = true;
            return true;
        }
        const n = self.parts.len;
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

    pub fn handleMouse(self: *SymbolDemangler, event: MouseEvent, area: Rect) bool {
        if (area.isEmpty() or !area.contains(event.position())) return false;
        const n = self.parts.len;
        if (n > 0) {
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
                const top_rows: u16 = @min(
                    area.height,
                    @as(u16, @intFromBool(self.show_header)) + @as(u16, @intFromBool(self.show_mangled)) + 1,
                );
                const body = rows.below(area, top_rows);
                if (!body.isEmpty() and body.contains(event.position())) {
                    const vis: usize = body.height;
                    const top: usize = if (cur >= vis) cur - vis + 1 else 0;
                    self.selected = @min(top + (event.row - body.y), n - 1);
                    return true;
                }
            }
        }
        if (event.isLeft(.press)) {
            self.copy_requested = true;
            return true;
        }
        return false;
    }

    pub fn render(self: SymbolDemangler, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);
        const dem_st = self.demangled_success_style.over(self.style);
        const abi_st = self.abi_accent_style.over(self.style);
        const knd_st = self.kind_info_style.over(self.style);

        var cur_y: u16 = 0;
        if (self.show_header and cur_y < area.height) {
            var hdr = rows.rowRect(area, cur_y);
            hdr = rows.rightFmt(hdr, 6, "[{s} · {s}]", .{ schemeLabel(self.scheme), self.calling_conv }, abi_st, buf);
            rows.cut(hdr, "Symbol Demangler", self.header_style.over(self.style), buf);
            cur_y += 1;
        }

        if (self.show_mangled and cur_y < area.height) {
            var mr = rows.rowRect(area, cur_y);
            mr = rows.left(mr, "  Raw: ", meta, buf);
            rows.cut(mr, self.mangled, meta, buf);
            cur_y += 1;
        }

        if (cur_y < area.height) {
            var dr = rows.rowRect(area, cur_y);
            dr = rows.left(dr, "  Sig: ", meta, buf);
            rows.cut(dr, self.demangled, dem_st, buf);
            cur_y += 1;
        }

        const n = self.parts.len;
        if (n == 0 or cur_y >= area.height) return;

        const body = rows.below(area, cur_y);
        const sel: usize = @min(self.selected, n - 1);
        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const pt = self.parts[idx];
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
            var kbuf: [24]u8 = undefined;
            const ktxt = std.fmt.bufPrint(&kbuf, "{s:<12} ", .{pt.part_kind}) catch pt.part_kind;
            rem = rows.left(rem, ktxt, knd_st, buf);
            rows.cut(
                rem,
                pt.value,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "symbol demangler breaks down ABI components and toggles raw symbol row" {
    var sd: SymbolDemangler = .{
        .mangled = "_RNvCs4bistro5sauce9whiskSimd",
        .demangled = "bistro::sauce::whiskSimd<f32, 4>",
        .scheme = .rust_v0,
        .parts = &.{
            .{ .part_kind = "Namespace", .value = "bistro::sauce" },
            .{ .part_kind = "Generics", .value = "<f32, 4>" },
        },
    };
    try testing.expect(sd.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), sd.selected);
    try testing.expect(sd.handleKey(.{ .code = .{ .char = 'y' } }));
    try testing.expect(sd.takeCopy());
    try testing.expect(sd.handleKey(.{ .code = .{ .char = 'm' } }));
    try testing.expect(!sd.show_mangled);
    try testing.expect(sd.handleMouse(.{ .col = 6, .row = 2, .button = .left, .action = .press }, .init(0, 0, 56, 6)));
    try testing.expectEqual(@as(usize, 0), sd.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 6));
    defer buf.deinit();
    sd.render(.init(0, 0, 56, 6), &buf);
    try expectRender(testing.allocator, 0, 0, sd, "");
    try expectRender(testing.allocator, 1, 1, SymbolDemangler{}, "S");
}

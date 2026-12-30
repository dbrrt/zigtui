//! `WorkspaceBuffers`: open editor buffer list with pin and unsaved markers,
//! language tags, and keyboard actions to open, pin, or close buffers.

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

pub const BufferAction = enum { open, close, toggle_pin };

pub const BufferEntry = struct {
    path: []const u8,
    language: []const u8 = "",
    lines: u32 = 0,
    dirty: bool = false,
    pinned: bool = false,
};

pub const WorkspaceBuffers = struct {
    buffers: []const BufferEntry = &.{},
    show_language: bool = true,
    show_lines: bool = true,
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    empty_text: []const u8 = "No open buffers",
    focused: bool = true,
    style: Style = .{},
    pinned_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    dirty_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = struct { action: BufferAction, index: usize };

    /// Pending `open`, `close`, or `toggle_pin` action, once.
    pub fn takeRequest(self: *WorkspaceBuffers) ?Request {
        return rows.take(&self.request);
    }

    /// Enter opens; `x`/Delete closes; `p` toggles pin on the selected buffer.
    pub fn handleKey(self: *WorkspaceBuffers, key: Key, area: Rect) bool {
        if (!self.focused or self.buffers.len == 0) return false;
        const cur = @min(self.selected, self.buffers.len - 1);
        if (key.is(.enter)) {
            self.request = .{ .action = .open, .index = cur };
            return true;
        }
        if (key.matches('x', .{}) or key.is(.delete)) {
            self.request = .{ .action = .close, .index = cur };
            return true;
        }
        if (key.matches('p', .{})) {
            self.request = .{ .action = .toggle_pin, .index = cur };
            return true;
        }
        return rows.handleKey(self, key, self.buffers.len, area.height);
    }

    pub fn handleMouse(self: *WorkspaceBuffers, event: MouseEvent, area: Rect) bool {
        const hit = rows.handleMouse(self, event, area, self.buffers.len);
        if (hit == .row and event.clicks == 2) {
            self.request = .{ .action = .open, .index = hit.row };
        }
        return hit != .none;
    }

    pub fn render(self: WorkspaceBuffers, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        if (self.buffers.len == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, self.meta_style.over(self.style), buf);
            return;
        }

        var it = rows.visible(self, self.buffers.len, area);
        while (it.next()) |row| {
            const entry = self.buffers[row.index];
            const current = row.index == @min(self.selected, self.buffers.len - 1);
            const base = rows.start(self, row.rect, current, buf);
            const meta = self.meta_style.over(base);

            const pin_glyph: []const u8 = if (entry.pinned) "◆ " else "  ";
            const pin_st = if (entry.pinned) self.pinned_accent_style.over(base) else meta;
            var rest = rows.left(row.rect, pin_glyph, pin_st, buf);

            const dirty_glyph: []const u8 = if (entry.dirty) "● " else "  ";
            const dirty_st = if (entry.dirty) self.dirty_warning_style.over(base) else meta;
            rest = rows.left(rest, dirty_glyph, dirty_st, buf);

            if (self.show_lines and entry.lines > 0) {
                rest = rows.rightFmt(rest, 10, "{d}L", .{entry.lines}, meta, buf);
            }
            if (self.show_language and entry.language.len > 0) {
                rest = rows.rightFmt(rest, 8, "[{s}]", .{entry.language}, meta, buf);
            }
            rows.cut(rest, entry.path, base, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "workspace buffers renders pin and dirty markers, language and lines" {
    var wb: WorkspaceBuffers = .{
        .buffers = &.{
            .{ .path = "src/oven.zig", .language = "zig", .lines = 240, .pinned = true, .dirty = true },
            .{ .path = "menu.toml", .language = "toml", .lines = 84 },
        },
    };
    try expectRender(
        testing.allocator,
        36,
        2,
        wb,
        \\◆ ● src/oven.zig          [zig] 240L
        \\    menu.toml             [toml] 84L
        ,
    );
    const area: Rect = .init(0, 0, 36, 2);
    try testing.expect(wb.handleKey(.{ .code = .{ .char = 'x' } }, area));
    const req = wb.takeRequest().?;
    try testing.expectEqual(BufferAction.close, req.action);
    try expectRender(testing.allocator, 0, 0, wb, "");
    try expectRender(testing.allocator, 1, 1, WorkspaceBuffers{}, "N");
}

//! `LfsObjects`: Git LFS tracked-blobs table displaying pointer OID, hydrated
//! state, file lock owner, and local cache size.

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

pub const LfsBlobEntry = struct {
    path: []const u8,
    oid: []const u8,
    hydrated: bool = true,
    lock_owner: []const u8 = "",
    size_kb: u32 = 0,
};

pub const LfsObjects = struct {
    title: []const u8 = "Git LFS Objects",
    objects: []const LfsBlobEntry = &.{},
    selected: usize = 0,
    pull_requested: ?usize = null,
    show_locks: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No LFS tracked objects",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    hydrated_success_style: Style = Style.default.withFg(.green).withBold(),
    pointer_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    lock_danger_style: Style = Style.default.withFg(.red),
    oid_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn hydratedCount(self: LfsObjects) usize {
        var count: usize = 0;
        for (self.objects) |ob| {
            if (ob.hydrated) count += 1;
        }
        return count;
    }

    pub fn takePull(self: *LfsObjects) ?usize {
        const p = self.pull_requested;
        self.pull_requested = null;
        return p;
    }

    pub fn handleKey(self: *LfsObjects, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('l', .{})) {
            self.show_locks = !self.show_locks;
            return true;
        }
        const n = self.objects.len;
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
            self.pull_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *LfsObjects, event: MouseEvent, area: Rect) bool {
        const n = self.objects.len;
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
            if (next == cur) self.pull_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: LfsObjects, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.objects.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const hyd_st = self.hydrated_success_style.over(self.style);
        const ptr_st = self.pointer_warning_style.over(self.style);
        const lck_st = self.lock_danger_style.over(self.style);
        const oid_st = self.oid_info_style.over(self.style);

        const hyd = self.hydratedCount();
        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d}/{d} hydrated",
                .{ hyd, n },
                if (hyd == n) hyd_st else ptr_st,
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
            const ob = self.objects[idx];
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
            rem = rows.rightFmt(rem, 4, " {d}KB", .{ob.size_kb}, meta, buf);
            if (self.show_locks and ob.lock_owner.len > 0) {
                rem = rows.rightFmt(rem, 4, " @{s}", .{ob.lock_owner}, lck_st, buf);
            }

            rem = rows.left(
                rem,
                if (ob.hydrated) "[BLOB] " else "[PTR ] ",
                if (ob.hydrated) hyd_st else ptr_st,
                buf,
            );

            rem = rows.left(rem, ob.oid, oid_st, buf);
            rem = rows.left(rem, " ", meta, buf);
            rows.cut(
                rem,
                ob.path,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "lfs objects counts hydrated blobs and requests pointer pull" {
    var lo: LfsObjects = .{
        .objects = &.{
            .{ .path = "assets/plating_4k.png", .oid = "7f12a8c", .hydrated = true, .lock_owner = "chef", .size_kb = 4820 },
            .{ .path = "models/aroma.safetensors", .oid = "b901e4d", .hydrated = false, .size_kb = 98400 },
        },
    };
    try testing.expectEqual(@as(usize, 1), lo.hydratedCount());
    try testing.expect(lo.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), lo.selected);
    try testing.expect(lo.handleKey(.{ .code = .{ .char = 'p' } }));
    try testing.expectEqual(@as(?usize, 1), lo.takePull());
    try testing.expect(lo.handleKey(.{ .code = .{ .char = 'l' } }));
    try testing.expect(!lo.show_locks);
    try testing.expect(lo.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), lo.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    lo.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, lo, "");
    try expectRender(testing.allocator, 1, 1, LfsObjects{}, "N");
}

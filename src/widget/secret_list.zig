//! `SecretList`: stored API keys and credentials with masked fingerprints,
//! expiry warnings, and keys to rotate, copy, or revoke them.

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

pub const SecretEntry = struct {
    name: []const u8,
    /// Trailing characters or short key digest, such as `7f2a`.
    tail: []const u8 = "",
    scope: []const u8 = "",
    state: enum { active, expiring, expired } = .active,
    rotated_ms: u64 = 0,
};

pub const SecretList = struct {
    secrets: []const SecretEntry = &.{},
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    empty_text: []const u8 = "No secrets",
    focused: bool = true,
    style: Style = .{},
    ok_style: Style = Style.default.withFg(.green),
    warning_style: Style = Style.default.withFg(.yellow),
    danger_style: Style = Style.default.withFg(.red),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = union(enum) { copy: usize, rotate: usize, create, revoke: usize };

    /// What the user asked to do, once.
    pub fn takeRequest(self: *SecretList) ?Request {
        return rows.take(&self.request);
    }

    /// Enter or `c` copies a secret, `r` rotates it, `n` adds one, and `x` or
    /// Delete revokes it.
    pub fn handleKey(self: *SecretList, key: Key, area: Rect) bool {
        if (!self.focused) return false;
        if (key.matches('n', .{})) {
            self.request = .create;
            return true;
        }
        const n = self.secrets.len;
        if (n == 0) return false;
        const at = @min(self.selected, n - 1);
        if (key.is(.enter) or key.matches('c', .{})) {
            self.request = .{ .copy = at };
        } else if (key.matches('r', .{})) {
            self.request = .{ .rotate = at };
        } else if (key.matches('x', .{}) or key.is(.delete)) {
            self.request = .{ .revoke = at };
        } else return rows.handleKey(self, key, n, area.height);
        return true;
    }

    /// A click selects, a double click copies, and the wheel scrolls.
    pub fn handleMouse(self: *SecretList, event: MouseEvent, area: Rect) bool {
        const hit = rows.handleMouse(self, event, area, self.secrets.len);
        if (hit == .row and event.clicks == 2) self.request = .{ .copy = hit.row };
        return hit != .none;
    }

    pub fn render(self: SecretList, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        if (self.secrets.len == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, self.meta_style.over(self.style), buf);
            return;
        }
        const names = rows.widest(self.secrets, "name", area.width / 3);
        var it = rows.visible(self, self.secrets.len, area);
        while (it.next()) |row| {
            const sec = self.secrets[row.index];
            const base = rows.start(self, row.rect, row.index == @min(self.selected, self.secrets.len - 1), buf);
            const meta = self.meta_style.over(base);
            const mark, const mark_st = switch (sec.state) {
                .active => .{ "● ", self.ok_style.over(base) },
                .expiring => .{ "! ", self.warning_style.over(base) },
                .expired => .{ "✗ ", self.danger_style.over(base) },
            };
            var rest = rows.left(row.rect, mark, mark_st, buf);
            rest = rows.column(rest, sec.name, names, base, buf);
            var mask_buf: [32]u8 = undefined;
            const mask = if (sec.tail.len > 0)
                std.fmt.bufPrint(&mask_buf, "••••{s}", .{sec.tail}) catch "••••••••"
            else
                "••••••••";
            rest = rows.column(rest, mask, 8, meta, buf);
            if (sec.state == .expired) {
                rest = rows.right(rest, "expired", 6, self.danger_style.over(base), buf);
            } else if (sec.rotated_ms > 0) {
                var age_buf: [32]u8 = undefined;
                rest = rows.right(rest, format.duration(sec.rotated_ms, &age_buf), 6, if (sec.state == .expiring) self.warning_style.over(base) else meta, buf);
            }
            rows.cut(rest, sec.scope, meta, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "secret masks, expiry warnings and rotation" {
    var list: SecretList = .{ .secrets = &.{
        .{ .name = "STRIPE_KEY", .tail = "7f2a", .scope = "payments", .rotated_ms = 86_400_000 * 12 },
        .{ .name = "SUPPLIER_TOKEN", .tail = "91bc", .scope = "orders", .state = .expiring, .rotated_ms = 86_400_000 * 85 },
        .{ .name = "OLD_PRINTER", .scope = "lan", .state = .expired },
    } };
    try expectRender(testing.allocator, 48, 3, list,
        \\● STRIPE_KEY     ••••7f2a payments       12d 00h
        \\! SUPPLIER_TOKEN ••••91bc orders         85d 00h
        \\✗ OLD_PRINTER    •••••••• lan            expired
    );
    const area: Rect = .init(0, 0, 48, 3);
    try testing.expect(list.handleKey(.{ .code = .{ .char = 'r' } }, area));
    try testing.expectEqual(SecretList.Request{ .rotate = 0 }, list.takeRequest().?);
    try testing.expect(list.handleKey(.{ .code = .down }, area));
    try testing.expect(list.handleKey(.{ .code = .{ .char = 'c' } }, area));
    try testing.expectEqual(SecretList.Request{ .copy = 1 }, list.takeRequest().?);
    try expectRender(testing.allocator, 0, 0, list, "");
    try expectRender(testing.allocator, 1, 1, SecretList{}, "N");
}

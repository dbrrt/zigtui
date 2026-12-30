//! `AuditLog`: security and administrative audit trail with outcome marker,
//! actor, action, target resource, and age.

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

pub const AuditEntry = struct {
    actor: []const u8,
    action: []const u8,
    target: []const u8 = "",
    outcome: enum { allowed, elevated, denied } = .allowed,
    age_ms: u64 = 0,
};

pub const AuditLog = struct {
    entries: []const AuditEntry = &.{},
    selected: usize = 0,
    offset: usize = 0,
    picked: ?usize = null,
    empty_text: []const u8 = "No audit events",
    focused: bool = true,
    style: Style = .{},
    ok_style: Style = Style.default.withFg(.green),
    warning_style: Style = Style.default.withFg(.yellow),
    danger_style: Style = Style.default.withFg(.red).withBold(),
    actor_style: Style = Style.default.withFg(.cyan),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Event the user asked to inspect, once.
    pub fn takePicked(self: *AuditLog) ?usize {
        return rows.take(&self.picked);
    }

    pub fn handleKey(self: *AuditLog, key: Key, area: Rect) bool {
        return rows.pickKey(self, key, "picked", self.entries.len, area.height);
    }

    pub fn handleMouse(self: *AuditLog, event: MouseEvent, area: Rect) bool {
        return rows.pickMouse(self, event, "picked", area, self.entries.len);
    }

    pub fn render(self: AuditLog, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        if (self.entries.len == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, self.meta_style.over(self.style), buf);
            return;
        }
        const actors = rows.widest(self.entries, "actor", area.width / 4);
        const actions = rows.widest(self.entries, "action", area.width / 3);
        var it = rows.visible(self, self.entries.len, area);
        while (it.next()) |row| {
            const entry = self.entries[row.index];
            const base = rows.start(self, row.rect, row.index == @min(self.selected, self.entries.len - 1), buf);
            const meta = self.meta_style.over(base);
            const mark, const mark_st = switch (entry.outcome) {
                .allowed => .{ "✓ ", self.ok_style.over(base) },
                .elevated => .{ "! ", self.warning_style.over(base) },
                .denied => .{ "✗ ", self.danger_style.over(base) },
            };
            var rest = rows.left(row.rect, mark, mark_st, buf);
            rest = rows.column(rest, entry.actor, actors, self.actor_style.over(base), buf);
            rest = rows.column(rest, entry.action, actions, if (entry.outcome == .denied) mark_st else base, buf);
            if (entry.age_ms > 0) {
                var age_buf: [32]u8 = undefined;
                rest = rows.right(rest, format.duration(entry.age_ms, &age_buf), 6, meta, buf);
            }
            rows.cut(rest, entry.target, meta, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "audit trail outcomes, columns and event picking" {
    var log: AuditLog = .{ .entries = &.{
        .{ .actor = "ken", .action = "secret.read", .target = "pos/stripe-key", .outcome = .elevated, .age_ms = 30_000 },
        .{ .actor = "guest", .action = "role.grant", .target = "admin", .outcome = .denied, .age_ms = 300_000 },
    } };
    try expectRender(testing.allocator, 48, 2, log,
        \\! ken   secret.read pos/stripe-key           30s
        \\✗ guest role.grant  admin                 5m 00s
    );
    const area: Rect = .init(0, 0, 48, 2);
    try testing.expect(log.handleKey(.{ .code = .enter }, area));
    try testing.expectEqual(@as(usize, 0), log.takePicked().?);
    try expectRender(testing.allocator, 0, 0, log, "");
    try expectRender(testing.allocator, 1, 1, AuditLog{}, "N");
}

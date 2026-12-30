//! `DnsRecords`: records of a domain zone, with their type, time to live and
//! whether they answer as expected.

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

pub const DnsRecord = struct {
    kind: enum { a, aaaa, cname, mx, txt, srv, ns } = .a,
    name: []const u8,
    value: []const u8,
    ttl_s: u32 = 300,
    priority: ?u16 = null,
    status: enum { verified, pending, mismatch } = .verified,
};

pub const DnsRecords = struct {
    records: []const DnsRecord = &.{},
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    focused: bool = true,
    style: Style = .{},
    key_style: Style = Style.default.withFg(.cyan).withBold(),
    success_style: Style = Style.default.withFg(.green),
    warning_style: Style = Style.default.withFg(.yellow),
    danger_style: Style = Style.default.withFg(.red),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = union(enum) { edit: usize, refresh };

    /// What the user asked for, once.
    pub fn takeRequest(self: *DnsRecords) ?Request {
        return rows.take(&self.request);
    }

    /// Enter edits a record, and `r` asks to check the zone again.
    pub fn handleKey(self: *DnsRecords, key: Key, area: Rect) bool {
        if (!self.focused) return false;
        if (key.matches('r', .{})) {
            self.request = .refresh;
            return true;
        }
        const n = self.records.len;
        if (n == 0) return false;
        if (key.is(.enter)) {
            self.request = .{ .edit = @min(self.selected, n - 1) };
            return true;
        }
        return rows.handleKey(self, key, n, area.height);
    }

    /// A click selects, a double click edits, and the wheel scrolls.
    pub fn handleMouse(self: *DnsRecords, event: MouseEvent, area: Rect) bool {
        const hit = rows.handleMouse(self, event, area, self.records.len);
        if (hit == .row and event.clicks == 2) self.request = .{ .edit = hit.row };
        return hit != .none;
    }

    fn kindName(kind: @FieldType(DnsRecord, "kind")) []const u8 {
        return switch (kind) {
            .a => "A",
            .aaaa => "AAAA",
            .cname => "CNAME",
            .mx => "MX",
            .txt => "TXT",
            .srv => "SRV",
            .ns => "NS",
        };
    }

    pub fn render(self: DnsRecords, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.records.len == 0) return;
        buf.fill(area, " ", self.style);
        const names = rows.widest(self.records, "name", area.width / 4);
        var it = rows.visible(self, self.records.len, area);
        while (it.next()) |row| {
            const rec = self.records[row.index];
            const base = rows.start(self, row.rect, row.index == @min(self.selected, self.records.len - 1), buf);
            const meta = self.meta_style.over(base);
            const sign, const sign_st = switch (rec.status) {
                .verified => .{ "✓ ", self.success_style.over(base) },
                .pending => .{ "… ", self.warning_style.over(base) },
                .mismatch => .{ "! ", self.danger_style.over(base) },
            };
            var rest = rows.left(row.rect, sign, sign_st, buf);
            rest = rows.column(rest, kindName(rec.kind), 5, self.key_style.over(base), buf);
            rest = rows.column(rest, rec.name, names, base, buf);
            var ttl_buf: [32]u8 = undefined;
            rest = rows.right(rest, format.duration(@as(u64, rec.ttl_s) * 1000, &ttl_buf), 8, meta, buf);
            if (rec.priority) |prio| rest = rows.leftFmt(rest, "{d} ", .{prio}, meta, buf);
            rows.cut(rest, rec.value, base, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "dns record types, priority and status" {
    var dns: DnsRecords = .{ .records = &.{
        .{ .kind = .a, .name = "@", .value = "203.0.113.10", .ttl_s = 300 },
        .{ .kind = .mx, .name = "@", .value = "mail.kitchen.test", .priority = 10, .ttl_s = 3600, .status = .pending },
        .{ .kind = .txt, .name = "_dmarc", .value = "v=DMARC1; p=reject", .ttl_s = 60, .status = .mismatch },
    } };
    try expectRender(testing.allocator, 48, 3, dns,
        \\✓ A     @      203.0.113.10               5m 00s
        \\… MX    @      10 mail.kitchen.test       1h 00m
        \\! TXT   _dmarc v=DMARC1; p=reject         1m 00s
    );
    const area: Rect = .init(0, 0, 48, 3);
    try testing.expect(dns.handleKey(.{ .code = .{ .char = 'r' } }, area));
    try testing.expectEqual(DnsRecords.Request.refresh, dns.takeRequest().?);
    try testing.expect(dns.handleKey(.{ .code = .enter }, area));
    try testing.expectEqual(DnsRecords.Request{ .edit = 0 }, dns.takeRequest().?);
    try expectRender(testing.allocator, 0, 0, dns, "");
    try expectRender(testing.allocator, 1, 1, dns, "✓");
}

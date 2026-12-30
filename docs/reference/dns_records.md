# DnsRecords

`DnsRecords`: records of a domain zone, with their type, time to live and
whether they answer as expected.

![DnsRecords](../screenshots/dns_records.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawDnsRecords(s: *Stage) !void {
    try s.widget(zui.net.DnsRecords{
        .selected = 3,
        .records = &.{
            .{ .kind = .a, .name = "@", .value = "203.0.113.10", .ttl_s = 300 },
            .{ .kind = .aaaa, .name = "@", .value = "2001:db8::10", .ttl_s = 300 },
            .{ .kind = .cname, .name = "menu", .value = "kitchen.example", .ttl_s = 900 },
            .{ .kind = .mx, .name = "@", .value = "mail.kitchen.example", .priority = 10, .ttl_s = 3600, .status = .pending },
            .{ .kind = .txt, .name = "_dmarc", .value = "v=DMARC1; p=reject", .ttl_s = 600, .status = .mismatch },
        },
    });
}
```

## Reference

From [`src/widget/dns_records.zig`](../../src/widget/dns_records.zig).

```zig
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
    pub fn takeRequest(self: *DnsRecords) ?Request;

    /// Enter edits a record, and `r` asks to check the zone again.
    pub fn handleKey(self: *DnsRecords, key: Key, area: Rect) bool;

    /// A click selects, a double click edits, and the wheel scrolls.
    pub fn handleMouse(self: *DnsRecords, event: MouseEvent, area: Rect) bool;

    pub fn render(self: DnsRecords, area: Rect, buf: *Buffer) void;
};

pub const DnsRecord = struct {
    kind: enum { a, aaaa, cname, mx, txt, srv, ns } = .a,
    name: []const u8,
    value: []const u8,
    ttl_s: u32 = 300,
    priority: ?u16 = null,
    status: enum { verified, pending, mismatch } = .verified,
};
```

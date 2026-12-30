# JwtInspector

`JwtInspector`: decoded JSON Web Token card with signature verification
badge, algorithm, expiry countdown, and scrollable claim rows.

![JwtInspector](../screenshots/jwt_inspector.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawJwtInspector(s: *Stage) !void {
    try s.widget(zui.net.JwtInspector{
        .title = " pos-bearer ",
        .algorithm = "ES256",
        .signature = .verified,
        .ttl_seconds = 1_420,
        .focused = true,
        .claims = &.{
            .{ .key = "iss", .value = "auth.ramen.house" },
            .{ .key = "sub", .value = "staff:ken" },
            .{ .key = "role", .value = "expediter" },
            .{ .key = "scope", .value = "orders:write comp:approve" },
        },
    });
}
```

## Reference

From [`src/widget/jwt_inspector.zig`](../../src/widget/jwt_inspector.zig).

```zig
pub const JwtInspector = struct {
    title: []const u8 = "JWT",
    algorithm: []const u8 = "RS256",
    signature: JwtSignature = .verified,
    /// Seconds until `exp`; negative once expired.
    ttl_seconds: i64 = 3600,
    claims: []const JwtClaim = &.{},
    show_ttl: bool = true,
    selected: usize = 0,
    offset: usize = 0,
    picked: ?usize = null,
    focused: bool = false,
    borders: BorderSet = .rounded,
    style: Style = .{},
    title_style: Style = Style.default.withBold(),
    key_style: Style = Style.default.withFg(.cyan),
    success_style: Style = Style.default.withFg(.green),
    warning_style: Style = Style.default.withFg(.yellow),
    danger_style: Style = Style.default.withFg(.red).withBold(),
    meta_style: Style = Style.default.withDim(),
    border_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Claim index chosen with Enter or double-click, once.
    pub fn takePicked(self: *JwtInspector) ?usize;

    pub fn handleKey(self: *JwtInspector, key: Key, area: Rect) bool;

    pub fn handleMouse(self: *JwtInspector, event: MouseEvent, area: Rect) bool;

    pub fn render(self: JwtInspector, area: Rect, buf: *Buffer) void;
};

pub const JwtSignature = enum { verified, invalid, unsigned };

pub const JwtClaim = struct {
    key: []const u8,
    value: []const u8,
};
```

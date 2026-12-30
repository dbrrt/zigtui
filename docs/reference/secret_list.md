# SecretList

`SecretList`: stored API keys and credentials with masked fingerprints,
expiry warnings, and keys to rotate, copy, or revoke them.

![SecretList](../screenshots/secret_list.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawSecretList(s: *Stage) !void {
    try s.widget(zui.ops.SecretList{
        .selected = 1,
        .secrets = &.{
            .{ .name = "STRIPE_LIVE_KEY", .tail = "7f2a", .scope = "payments", .rotated_ms = 86_400_000 * 14 },
            .{ .name = "SUPPLIER_API_KEY", .tail = "91bc", .scope = "pantry", .state = .expiring, .rotated_ms = 86_400_000 * 84 },
            .{ .name = "RESERVATION_HMAC", .tail = "04e1", .scope = "webhooks", .rotated_ms = 86_400_000 * 31 },
            .{ .name = "LEGACY_POS_TOKEN", .tail = "c3d9", .scope = "counter", .state = .expired },
        },
    });
}
```

## Reference

From [`src/widget/secret_list.zig`](../../src/widget/secret_list.zig).

```zig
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
    pub fn takeRequest(self: *SecretList) ?Request;

    /// Enter or `c` copies a secret, `r` rotates it, `n` adds one, and `x` or
    /// Delete revokes it.
    pub fn handleKey(self: *SecretList, key: Key, area: Rect) bool;

    /// A click selects, a double click copies, and the wheel scrolls.
    pub fn handleMouse(self: *SecretList, event: MouseEvent, area: Rect) bool;

    pub fn render(self: SecretList, area: Rect, buf: *Buffer) void;
};

pub const SecretEntry = struct {
    name: []const u8,
    /// Trailing characters or short key digest, such as `7f2a`.
    tail: []const u8 = "",
    scope: []const u8 = "",
    state: enum { active, expiring, expired } = .active,
    rotated_ms: u64 = 0,
};
```

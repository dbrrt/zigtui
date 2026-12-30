# KeyBrowser

`KeyBrowser`: the keys of a key-value store, with their types, how long
they live and how big they are. What a key shares with the one above it
is dim.

![KeyBrowser](../screenshots/key_browser.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawKeyBrowser(s: *Stage) !void {
    try s.widget(zui.db.KeyBrowser{
        .selected = 2,
        .keys = &.{
            .{ .name = "menu:today", .type = "json", .ttl_ms = 41_000_000, .bytes = 18_400 },
            .{ .name = "menu:wine", .type = "json", .bytes = 52_000 },
            .{ .name = "order:214:items", .type = "list", .ttl_ms = 5_400_000, .bytes = 640 },
            .{ .name = "order:214:lock", .type = "string", .ttl_ms = 12_000, .bytes = 36 },
            .{ .name = "order:215:items", .type = "list", .ttl_ms = 7_100_000, .bytes = 410 },
            .{ .name = "waiters:online", .type = "set", .bytes = 220 },
        },
    });
}
```

## Reference

From [`src/widget/key_browser.zig`](../../src/widget/key_browser.zig).

```zig
pub const KeyBrowser = struct {
    keys: []const StoredKey = &.{},
    /// Ends a part of a key.
    separator: u8 = ':',
    selected: usize = 0,
    offset: usize = 0,
    picked: ?usize = null,
    /// Keys that live no longer than this are marked.
    soon_ms: u64 = 60_000,
    focused: bool = true,
    style: Style = .{},
    type_style: Style = Style.default.withFg(.cyan),
    soon_style: Style = Style.default.withFg(.yellow),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn takePicked(self: *KeyBrowser) ?usize;

    /// Enter opens a key, and the left and right keys go to the previous and
    /// next group.
    pub fn handleKey(self: *KeyBrowser, key: Key, area: Rect) bool;

    /// A double click opens a key, and the wheel scrolls.
    pub fn handleMouse(self: *KeyBrowser, event: MouseEvent, area: Rect) bool;

    pub fn render(self: KeyBrowser, area: Rect, buf: *Buffer) void;
};

pub const StoredKey = struct {
    name: []const u8,
    /// Such as `hash` or `list`.
    type: []const u8 = "string",
    /// Time left, or null when it stays.
    ttl_ms: ?u64 = null,
    bytes: ?u64 = null,
};
```

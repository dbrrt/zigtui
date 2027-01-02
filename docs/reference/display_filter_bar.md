# DisplayFilterBar

`DisplayFilterBar`: Wireshark display-filter input bar with live syntax
validity badge (`[FILTER]` / `[CHECK…]` / `[VALID]` / `[SYNTAX!]`), field
completion chip, and matched-packet counter.

![DisplayFilterBar](../screenshots/display_filter_bar.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawDisplayFilterBar(s: *Stage) !void {
    const bar = try s.keep(zui.net.DisplayFilterBar{
        .validity = .valid,
        .suggestion = "tcp.dstport == 443",
        .matched_packets = 18,
        .total_packets = 240,
    });
    if (s.first) bar.setText("ip.addr == 10.0.0.10 && tcp");
    try s.show(bar, s.area);
}
```

## Reference

From [`src/widget/display_filter_bar.zig`](../../src/widget/display_filter_bar.zig).

```zig
pub const DisplayFilterBar = struct {
    query: Filter = .{},
    placeholder: []const u8 = "Apply display filter… e.g. tcp.port == 443 and tls",
    validity: FilterValidity = .empty,
    /// Next completion candidate accepted on `Tab` (e.g. `"tcp.dstport"`).
    suggestion: []const u8 = "",
    /// Optional diagnostic from `tshark` when `validity == .invalid`.
    error_hint: []const u8 = "",
    matched_packets: usize = 0,
    total_packets: usize = 0,
    show_suggestions: bool = true,
    show_counts: bool = true,
    focused: bool = true,
    pending: ?DisplayFilterAction = null,
    style: Style = .{},
    valid_success_style: Style = Style.default.withFg(.black).withBg(.green).withBold(),
    invalid_danger_style: Style = Style.default.withFg(.bright_white).withBg(.red).withBold(),
    checking_warning_style: Style = Style.default.withFg(.black).withBg(.yellow).withBold(),
    idle_badge_style: Style = Style.default.withDim(),
    active_style: Style = Style.default.withFg(.cyan).withBold(),
    suggestion_style: Style = Style.default.withDim(),
    placeholder_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),

    pub fn validityBadge(v: FilterValidity) []const u8;

    /// Current UTF-8 filter expression slice.
    pub fn text(self: *const DisplayFilterBar) []const u8;

    /// Replaces the inline filter buffer with `value` (truncated to 64 bytes at UTF-8 boundary).
    pub fn setText(self: *DisplayFilterBar, value: []const u8) void;

    /// Returns the last user action (`changed`, `apply`, `clear`, `complete`), once.
    pub fn takeAction(self: *DisplayFilterBar) ?DisplayFilterAction;

    /// Replaces the trailing identifier token in `query` with `suggestion`.
    pub fn acceptSuggestion(self: *DisplayFilterBar) bool;

    pub fn handleKey(self: *DisplayFilterBar, key: Key) bool;

    pub fn handleMouse(self: *DisplayFilterBar, event: MouseEvent, area: Rect) bool;

    pub fn render(self: DisplayFilterBar, area: Rect, buf: *Buffer) void;
};

/// Live validation state of the display filter expression.
pub const FilterValidity = enum {
    empty,
    checking,
    valid,
    invalid,
};

/// User intent emitted by `DisplayFilterBar`.
pub const DisplayFilterAction = enum {
    changed,
    apply,
    clear,
    complete,
};
```

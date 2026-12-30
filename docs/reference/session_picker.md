# SessionPicker

`SessionPicker`: browse and filter saved agent conversations by title,
branch, message count and token usage.

![SessionPicker](../screenshots/session_picker.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawSessionPicker(s: *Stage) !void {
    try s.widget(zui.ai.SessionPicker{
        .focused = true,
        .current = 0,
        .selected = 1,
        .sessions = &.{
            .{ .title = "Fix late soup orders", .branch = "orders", .messages = 18, .tokens = 48_000, .age = "4m", .pinned = true },
            .{ .title = "Add ramen spice levels", .branch = "menu", .messages = 11, .tokens = 22_000, .age = "2h", .pinned = true },
            .{ .title = "POS timeout retry", .branch = "payments", .messages = 9, .tokens = 19_500, .age = "1d" },
            .{ .title = "Split terminal layout", .branch = "main", .messages = 26, .tokens = 64_000, .age = "3d" },
        },
    });
}
```

## Reference

From [`src/widget/session_picker.zig`](../../src/widget/session_picker.zig).

```zig
pub const SessionPicker = struct {
    title: []const u8 = "Sessions",
    sessions: []const SessionItem = &.{},
    /// Optional fuzzy filter applied to session titles and branch names.
    query: []const u8 = "",
    /// Index of the currently active session (`●`).
    current: usize = 0,
    /// Cursor position within the filtered list.
    selected: usize = 0,
    offset: usize = 0,
    chosen: ?usize = null,
    show_tokens: bool = true,
    focused: bool = false,
    borders: BorderSet = .rounded,
    style: Style = .{},
    title_style: Style = Style.default.withBold(),
    meta_style: Style = Style.default.withDim(),
    pin_style: Style = Style.default.withFg(.yellow).withBold(),
    badge_style: Style = Style.default.withFg(.cyan),
    border_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Returns the chosen session index (into `sessions`), once.
    pub fn takeChosen(self: *SessionPicker) ?usize;

    pub fn matchCount(self: SessionPicker) usize;

    /// Arrow/page keys move the cursor; Enter and Space open the selected
    /// session.
    pub fn handleKey(self: *SessionPicker, key: Key, area: Rect) bool;

    /// Clicking a row selects and opens that session; the wheel scrolls.
    pub fn handleMouse(self: *SessionPicker, event: MouseEvent, area: Rect) bool;

    pub fn render(self: SessionPicker, area: Rect, buf: *Buffer) void;
};

pub const SessionItem = struct {
    title: []const u8,
    branch: []const u8 = "",
    messages: u32 = 0,
    tokens: u64 = 0,
    /// Short age label such as `"4m"`, `"2h"` or `"yesterday"`.
    age: []const u8 = "",
    pinned: bool = false,
};

pub const max_matches = 128;
```

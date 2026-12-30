# ChipList

`ChipList`: wrapping filter pills that can be selected, toggled, and
removed by keyboard or mouse.

![ChipList](../screenshots/chip_list.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawChipList(s: *Stage) !void {
    try s.widget(zui.ChipList{
        .selected = 1,
        .chips = &.{
            .{ .label = "spicy", .active = true, .removable = true },
            .{ .label = "rich broth", .active = true, .removable = true },
            .{ .label = "gluten-free", .active = false },
            .{ .label = "extra chashu", .active = true, .removable = true },
            .{ .label = "patio", .active = false },
        },
    });
}
```

## Reference

From [`src/widget/chip_list.zig`](../../src/widget/chip_list.zig).

```zig
pub const ChipList = struct {
    chips: []const Chip = &.{},
    selected: usize = 0,
    gap: u16 = 1,
    show_check: bool = true,
    request: ?Request = null,
    empty_text: []const u8 = "No filters",
    focused: bool = true,
    style: Style = .{},
    active_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = union(enum) {
        toggle: usize,
        remove: usize,
    };

    /// Pending toggle or remove request, once.
    pub fn takeRequest(self: *ChipList) ?Request;

    /// Left/Right moves between chips; Space/Enter toggles; Delete/`x` removes.
    pub fn handleKey(self: *ChipList, key: Key) bool;

    /// Clicking a chip selects and toggles it; clicking its `×` removes it.
    pub fn handleMouse(self: *ChipList, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ChipList, area: Rect, buf: *Buffer) void;
};

pub const Chip = struct {
    label: []const u8,
    active: bool = false,
    removable: bool = false,
};
```

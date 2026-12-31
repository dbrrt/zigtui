# ToolchainPicker

`ToolchainPicker`: installed compiler and SDK versions list (`0.16.0`,
`nightly`, cross targets) with active pin and SHA-256 digest prefix.

![ToolchainPicker](../screenshots/toolchain_picker.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawToolchainPicker(s: *Stage) !void {
    try s.widget(zui.code.ToolchainPicker{
        .title = "Installed Toolchains",
        .toolchains = &.{
            .{ .version = "zig-0.16.0", .channel = "release", .target = "aarch64-macos", .sha256 = "9f41c8a", .active = true },
            .{ .version = "zig-0.17.0-dev", .channel = "nightly", .target = "x86_64-linux", .sha256 = "3b8e20d" },
            .{ .version = "wasi-sdk-24", .channel = "release", .target = "wasm32-wasi", .sha256 = "7c10a4f" },
            .{ .version = "clang-19.1", .channel = "release", .target = "native-gnu", .sha256 = "e25d91b" },
        },
    });
}
```

## Reference

From [`src/widget/toolchain_picker.zig`](../../src/widget/toolchain_picker.zig).

```zig
pub const ToolchainPicker = struct {
    title: []const u8 = "Installed Toolchains",
    toolchains: []const ToolchainEntry = &.{},
    selected: usize = 0,
    pin_requested: ?usize = null,
    show_checksum: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No toolchains installed",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    active_success_style: Style = Style.default.withFg(.green).withBold(),
    nightly_warning_style: Style = Style.default.withFg(.yellow),
    target_info_style: Style = Style.default.withFg(.cyan),
    hash_muted_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn activeIndex(self: ToolchainPicker) ?usize;

    pub fn takePin(self: *ToolchainPicker) ?usize;

    pub fn handleKey(self: *ToolchainPicker, key: Key) bool;

    pub fn handleMouse(self: *ToolchainPicker, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ToolchainPicker, area: Rect, buf: *Buffer) void;
};

pub const ToolchainEntry = struct {
    version: []const u8,
    channel: []const u8 = "release",
    target: []const u8 = "native",
    sha256: []const u8 = "",
    active: bool = false,
};
```

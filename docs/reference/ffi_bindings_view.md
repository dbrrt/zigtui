# FfiBindingsView

`FfiBindingsView`: C header-to-host binding inspector pairing extern
declarations, ABI calling conventions, and struct size checks.

![FfiBindingsView](../screenshots/ffi_bindings_view.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawFfiBindingsView(s: *Stage) !void {
    try s.widget(zui.code.FfiBindingsView{
        .title = "FFI Bindings",
        .header_name = "espresso.h",
        .bindings = &.{
            .{ .c_decl = "boiler_t", .host_sig = "extern struct Boiler", .abi = "C", .size_bytes = 24, .status = .verified },
            .{ .c_decl = "pump_bar", .host_sig = "fn(f32) c_int", .abi = "sysv", .status = .mismatch },
            .{ .c_decl = "shot_cfg", .host_sig = "extern struct ShotCfg", .abi = "C", .size_bytes = 16, .status = .verified },
            .{ .c_decl = "steam_cb", .host_sig = "?*const fn() void", .abi = "C", .size_bytes = 8, .status = .unchecked },
        },
    });
}
```

## Reference

From [`src/widget/ffi_bindings_view.zig`](../../src/widget/ffi_bindings_view.zig).

```zig
pub const FfiBindingsView = struct {
    title: []const u8 = "FFI Bindings",
    header_name: []const u8 = "ffi.h",
    bindings: []const FfiSymbolBinding = &.{},
    selected: usize = 0,
    recheck_requested: ?usize = null,
    show_abi: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No extern bindings",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    ok_success_style: Style = Style.default.withFg(.green).withBold(),
    err_danger_style: Style = Style.default.withFg(.red).withBold(),
    warn_warning_style: Style = Style.default.withFg(.yellow),
    c_info_style: Style = Style.default.withFg(.cyan),
    host_accent_style: Style = Style.default.withFg(.magenta),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn mismatchCount(self: FfiBindingsView) usize;

    pub fn takeRecheck(self: *FfiBindingsView) ?usize;

    pub fn statusGlyph(st: FfiAbiStatus) []const u8;

    pub fn handleKey(self: *FfiBindingsView, key: Key) bool;

    pub fn handleMouse(self: *FfiBindingsView, event: MouseEvent, area: Rect) bool;

    pub fn render(self: FfiBindingsView, area: Rect, buf: *Buffer) void;
};

pub const FfiAbiStatus = enum {
    verified,
    mismatch,
    unchecked,
};

pub const FfiSymbolBinding = struct {
    c_decl: []const u8,
    host_sig: []const u8,
    abi: []const u8 = "C",
    size_bytes: u16 = 0,
    status: FfiAbiStatus = .verified,
};
```

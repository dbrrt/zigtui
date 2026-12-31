# SymbolDemangler

`SymbolDemangler`: mangled-to-demangled symbol inspector breaking down
namespace, generic arguments, ABI tag, and calling convention.

![SymbolDemangler](../screenshots/symbol_demangler.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawSymbolDemangler(s: *Stage) !void {
    try s.widget(zui.dev.SymbolDemangler{
        .mangled = "_RNvCs6bistro5sauce9whiskSimd",
        .demangled = "fn bistro::sauce::whiskSimd<f32, 4>(*[4]f32)",
        .scheme = .rust_v0,
        .calling_conv = "aapcs64",
        .parts = &.{
            .{ .part_kind = "Namespace", .value = "bistro::sauce" },
            .{ .part_kind = "Generics", .value = "<T=f32, LANES=4>" },
            .{ .part_kind = "ABI / Link", .value = "Rust v0 · weak_odr" },
        },
    });
}
```

## Reference

From [`src/widget/symbol_demangler.zig`](../../src/widget/symbol_demangler.zig).

```zig
pub const SymbolDemangler = struct {
    mangled: []const u8 = "_ZN5sauce9clampTempEf",
    demangled: []const u8 = "sauce::clampTemp(float)",
    scheme: MangledAbiScheme = .itanium_cxx,
    calling_conv: []const u8 = "sysv64",
    parts: []const SymbolPartRow = &.{},
    selected: usize = 0,
    copy_requested: bool = false,
    show_mangled: bool = true,
    show_header: bool = true,
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    demangled_success_style: Style = Style.default.withFg(.green).withBold(),
    abi_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    kind_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn schemeLabel(s: MangledAbiScheme) []const u8;

    pub fn takeCopy(self: *SymbolDemangler) bool;

    pub fn handleKey(self: *SymbolDemangler, key: Key) bool;

    pub fn handleMouse(self: *SymbolDemangler, event: MouseEvent, area: Rect) bool;

    pub fn render(self: SymbolDemangler, area: Rect, buf: *Buffer) void;
};

pub const MangledAbiScheme = enum {
    itanium_cxx,
    rust_v0,
    zig_native,
    msvc,
};

pub const SymbolPartRow = struct {
    part_kind: []const u8,
    value: []const u8,
};
```

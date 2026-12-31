# KernelModules

`KernelModules`: loaded kernel modules (`lsmod` / `kextstat`) table showing
resident size `KiB`, live refcount, reverse dependents, and kernel taint flag.

![KernelModules](../screenshots/kernel_modules.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawKernelModules(s: *Stage) !void {
    try s.widget(zui.sys.KernelModules{
        .kernel_title = "Kernel Modules: 6.12.8-bistro",
        .modules = &.{
            .{ .module_name = "wireguard", .size_kib = 112, .ref_count = 2, .used_by = "udp_tun", .taint = .intree_signed },
            .{ .module_name = "nft_chain_nat", .size_kib = 28, .ref_count = 4, .used_by = "nf_nat", .taint = .intree_signed },
            .{ .module_name = "zfs", .size_kib = 4680, .ref_count = 6, .used_by = "spl", .taint = .out_of_tree },
        },
    });
}
```

## Reference

From [`src/widget/kernel_modules.zig`](../../src/widget/kernel_modules.zig).

```zig
pub const KernelModules = struct {
    kernel_title: []const u8 = "Kernel Modules: 6.12.8-zui",
    modules: []const KernelModuleRow = &.{},
    selected: usize = 0,
    unload_requested: ?usize = null,
    show_used_by: bool = true,
    show_taint: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No loadable kernel modules",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    signed_success_style: Style = Style.default.withFg(.green).withBold(),
    oot_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    unsigned_danger_style: Style = Style.default.withFg(.red).withBold(),
    size_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn taintBadge(tk: KmodTaintKind) []const u8;

    pub fn taintedCount(self: KernelModules) usize;

    pub fn takeUnload(self: *KernelModules) ?usize;

    pub fn handleKey(self: *KernelModules, key: Key) bool;

    pub fn handleMouse(self: *KernelModules, event: MouseEvent, area: Rect) bool;

    pub fn render(self: KernelModules, area: Rect, buf: *Buffer) void;
};

pub const KmodTaintKind = enum {
    intree_signed,
    out_of_tree,
    proprietary_unsigned,
};

pub const KernelModuleRow = struct {
    module_name: []const u8,
    size_kib: u32 = 64,
    ref_count: u16 = 1,
    used_by: []const u8 = "-",
    taint: KmodTaintKind = .intree_signed,
};
```

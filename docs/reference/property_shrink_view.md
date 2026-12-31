# PropertyShrinkView

`PropertyShrinkView`: property-test counterexample shrink trail stepping
from initial failing random input down to minimal reproducer.

![PropertyShrinkView](../screenshots/property_shrink_view.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawPropertyShrinkView(s: *Stage) !void {
    try s.widget(zui.dev.PropertyShrinkView{
        .property_name = "prop_brine_equilibrium",
        .seed = 0xcafe9e37,
        .steps = &.{
            .{ .step_no = 0, .input_repr = "[8402, 0, 192, 44]", .outcome = .failed_shrunk, .complexity = 98 },
            .{ .step_no = 3, .input_repr = "[120, 0, 12]", .outcome = .failed_shrunk, .complexity = 24 },
            .{ .step_no = 5, .input_repr = "[0, 1]", .outcome = .passed_discarded, .complexity = 2 },
            .{ .step_no = 7, .input_repr = "[1, 0]", .outcome = .minimal_repro, .complexity = 2 },
        },
    });
}
```

## Reference

From [`src/widget/property_shrink_view.zig`](../../src/widget/property_shrink_view.zig).

```zig
pub const PropertyShrinkView = struct {
    property_name: []const u8 = "prop_invariant",
    seed: u64 = 0x9e3779b9,
    steps: []const ShrinkTrailStep = &.{},
    selected: usize = 0,
    replay_requested: ?usize = null,
    show_complexity: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No counterexample shrink steps",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    repro_danger_style: Style = Style.default.withFg(.red).withBold(),
    shrink_warning_style: Style = Style.default.withFg(.yellow),
    pass_muted_style: Style = Style.default.withDim(),
    seed_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn outcomeBadge(o: ShrinkStepOutcome) []const u8;

    pub fn takeReplay(self: *PropertyShrinkView) ?usize;

    pub fn handleKey(self: *PropertyShrinkView, key: Key) bool;

    pub fn handleMouse(self: *PropertyShrinkView, event: MouseEvent, area: Rect) bool;

    pub fn render(self: PropertyShrinkView, area: Rect, buf: *Buffer) void;
};

pub const ShrinkStepOutcome = enum {
    failed_shrunk,
    passed_discarded,
    minimal_repro,
};

pub const ShrinkTrailStep = struct {
    step_no: u16,
    input_repr: []const u8,
    outcome: ShrinkStepOutcome = .failed_shrunk,
    complexity: u16 = 0,
};
```

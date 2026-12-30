# SignatureHelp

`SignatureHelp`: the parameters of the function that is being called,
with the one at the cursor marked.

![SignatureHelp](../screenshots/signature_help.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawSignatureHelp(s: *Stage) !void {
    try s.widget(zui.code.SignatureHelp{
        .parameter = 1,
        .signatures = &.{
            .{ .name = "carry", .result = "!void", .parameters = &.{
                .{ .label = "dish: Dish" },
                .{ .label = "table: u8", .documentation = "Counted from the door, starting at 1." },
            } },
            .{ .name = "carryAll", .result = "!void", .parameters = &.{.{ .label = "dishes: []const Dish" }} },
        },
    });
}
```

## Reference

From [`src/widget/signature_help.zig`](../../src/widget/signature_help.zig).

```zig
pub const SignatureHelp = struct {
    /// More than one for an overloaded function.
    signatures: []const Signature = &.{},
    selected: usize = 0,
    /// The parameter at the cursor, or null for none.
    parameter: ?usize = null,
    focused: bool = true,
    style: Style = .{},
    name_style: Style = Style.default.withFg(.blue),
    parameter_style: Style = Style.default.withBold().withUnderline(),
    meta_style: Style = Style.default.withDim(),

    /// Up and Down go through the signatures when there are several.
    pub fn handleKey(self: *SignatureHelp, key: Key) bool;

    pub fn render(self: SignatureHelp, area: Rect, buf: *Buffer) void;
};

pub const Signature = struct {
    /// With what comes before the parenthesis, such as `fn add`.
    name: []const u8,
    parameters: []const Parameter = &.{},
    /// What follows the parenthesis.
    result: []const u8 = "",

    pub const Parameter = struct {
        label: []const u8,
        documentation: []const u8 = "",
    };
};
```

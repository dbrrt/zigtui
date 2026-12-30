# EnvEditor

`EnvEditor`: environment variables with where each came from, secret
masking, and a row to add another.

![EnvEditor](../screenshots/env_editor.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawEnvEditor(s: *Stage) !void {
    try s.widget(zui.dev.EnvEditor{
        .selected = 2,
        .vars = &.{
            .{ .name = "KITCHEN_PORT", .value = "8080", .source = .file },
            .{ .name = "PRINTER_HOST", .value = "10.0.0.14:9100", .source = .shell },
            .{ .name = "STRIPE_SECRET", .value = "sk_live_miso", .source = .override, .secret = true },
            .{ .name = "TZ", .value = "Asia/Tokyo", .source = .file },
        },
    });
}
```

## Reference

From [`src/widget/env_editor.zig`](../../src/widget/env_editor.zig).

```zig
pub const EnvEditor = struct {
    vars: []const EnvVar = &.{},
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    /// Shows the secret on the selected row.
    revealed: bool = false,
    focused: bool = true,
    style: Style = .{},
    key_style: Style = Style.default.withFg(.cyan),
    accent_style: Style = Style.default.withFg(.blue),
    warning_style: Style = Style.default.withFg(.yellow),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = union(enum) { edit: usize, add, unset: usize };

    /// What the user asked to change, once.
    pub fn takeRequest(self: *EnvEditor) ?Request;

    /// Enter edits a variable or adds one on the last row, `x` or Delete
    /// unsets it, and `v` reveals a secret.
    pub fn handleKey(self: *EnvEditor, key: Key, area: Rect) bool;

    /// A click selects (or adds on the last row), a double click edits, and
    /// the wheel scrolls.
    pub fn handleMouse(self: *EnvEditor, event: MouseEvent, area: Rect) bool;

    pub fn render(self: EnvEditor, area: Rect, buf: *Buffer) void;
};

pub const EnvVar = struct {
    name: []const u8,
    value: []const u8 = "",
    source: enum { shell, file, override } = .shell,
    /// Drawn as dots unless revealed.
    secret: bool = false,
};
```

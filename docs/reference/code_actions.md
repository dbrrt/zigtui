# CodeActions

`CodeActions`: quick fixes and refactorings offered at the cursor, with
number keys to pick one right away.

![CodeActions](../screenshots/code_actions.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawCodeActions(s: *Stage) !void {
    try s.widget(zui.code.CodeActions{
        .selected = 0,
        .actions = &.{
            .{ .title = "add missing .dessert switch prong", .kind = .fix, .preferred = true, .code = "switch" },
            .{ .title = "extract helper formatYen", .kind = .extract },
            .{ .title = "inline local subtotal", .kind = .refactor },
            .{ .title = "sort imports in menu.zig", .kind = .source },
        },
    });
}
```

## Reference

From [`src/widget/code_actions.zig`](../../src/widget/code_actions.zig).

```zig
pub const CodeActions = struct {
    actions: []const CodeAction = &.{},
    selected: usize = 0,
    offset: usize = 0,
    decision: ?Decision = null,
    focused: bool = true,
    style: Style = .{},
    preferred_style: Style = Style.default.withFg(.yellow).withBold(),
    kind_style: Style = Style.default.withFg(.cyan),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Decision = union(enum) { apply: usize, cancel };

    /// What the user chose, once.
    pub fn takeDecision(self: *CodeActions) ?Decision;

    /// `1` through `9` apply an action straight away, Enter applies the
    /// selected one, and Escape dismisses the list.
    pub fn handleKey(self: *CodeActions, key: Key, area: Rect) bool;

    /// A click selects, a double click applies, and the wheel scrolls.
    pub fn handleMouse(self: *CodeActions, event: MouseEvent, area: Rect) bool;

    pub fn render(self: CodeActions, area: Rect, buf: *Buffer) void;
};

pub const CodeAction = struct {
    title: []const u8,
    kind: enum { fix, refactor, extract, source } = .fix,
    preferred: bool = false,
    code: []const u8 = "",
};
```

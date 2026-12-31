# LintRuleBrowser

`LintRuleBrowser`: searchable linter rules catalog displaying rule ID,
category, severity selector, and side-by-side fail/pass snippet examples.

![LintRuleBrowser](../screenshots/lint_rule_browser.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawLintRuleBrowser(s: *Stage) !void {
    try s.widget(zui.code.LintRuleBrowser{
        .title = "Lint Rules",
        .query = "clamp",
        .selected = 0,
        .rules = &.{
            .{
                .id = "Z014",
                .category = "compat",
                .severity = .deny,
                .summary = "prefer std.math.clamp",
                .bad_example = "@clamp(t, 0, 100)",
                .good_example = "std.math.clamp(t, 0, 100)",
            },
            .{
                .id = "S008",
                .category = "naming",
                .severity = .warn,
                .summary = "avoid shadowing int types",
                .bad_example = "const i0 = 0;",
                .good_example = "const idx = 0;",
            },
            .{
                .id = "F003",
                .category = "style",
                .severity = .hint,
                .summary = "explicit usize on @min",
                .bad_example = "const c = @min(n, 3);",
                .good_example = "const c: usize = @min(n, 3);",
            },
        },
    });
}
```

## Reference

From [`src/widget/lint_rule_browser.zig`](../../src/widget/lint_rule_browser.zig).

```zig
pub const LintRuleBrowser = struct {
    title: []const u8 = "Lint Rules",
    query: []const u8 = "",
    rules: []const LintRuleEntry = &.{},
    selected: usize = 0,
    cycle_severity_requested: ?usize = null,
    show_examples: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No lint rules configured",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    deny_danger_style: Style = Style.default.withFg(.red).withBold(),
    warn_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    hint_info_style: Style = Style.default.withFg(.cyan),
    good_success_style: Style = Style.default.withFg(.green),
    cat_accent_style: Style = Style.default.withFg(.magenta),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn activeCount(self: LintRuleBrowser) usize;

    pub fn takeCycleSeverity(self: *LintRuleBrowser) ?usize;

    pub fn severityBadge(s: LintSeverity) []const u8;

    pub fn handleKey(self: *LintRuleBrowser, key: Key) bool;

    pub fn handleMouse(self: *LintRuleBrowser, event: MouseEvent, area: Rect) bool;

    pub fn render(self: LintRuleBrowser, area: Rect, buf: *Buffer) void;
};

pub const LintSeverity = enum {
    off,
    hint,
    warn,
    deny,
};

pub const LintRuleEntry = struct {
    id: []const u8,
    category: []const u8 = "style",
    severity: LintSeverity = .warn,
    summary: []const u8 = "",
    bad_example: []const u8 = "",
    good_example: []const u8 = "",
};
```

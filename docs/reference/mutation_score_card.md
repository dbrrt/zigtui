# MutationScoreCard

`MutationScoreCard`: mutation testing summary listing killed, survived, and
timed-out mutants with mutation operator tags and unguarded diff preview.

![MutationScoreCard](../screenshots/mutation_score_card.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawMutationScoreCard(s: *Stage) !void {
    try s.widget(zui.dev.MutationScoreCard{
        .target_module = "Mutations: sauce.zig",
        .mutants = &.{
            .{ .location = "sauce.zig:42", .operator = "boundary", .diff_preview = "brix < 65 -> <=", .outcome = .survived },
            .{ .location = "sauce.zig:58", .operator = "arith", .diff_preview = "ppm + dx -> -", .outcome = .killed },
            .{ .location = "sauce.zig:71", .operator = "negate", .diff_preview = "== .boil -> !=", .outcome = .killed },
            .{ .location = "sauce.zig:94", .operator = "step", .diff_preview = "tick += 1 -> 0", .outcome = .timed_out },
        },
    });
}
```

## Reference

From [`src/widget/mutation_score_card.zig`](../../src/widget/mutation_score_card.zig).

```zig
pub const MutationScoreCard = struct {
    target_module: []const u8 = "src/module.zig",
    mutants: []const MutantEntry = &.{},
    selected: usize = 0,
    open_requested: ?usize = null,
    show_diffs: bool = true,
    show_operators: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No mutants evaluated",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    killed_success_style: Style = Style.default.withFg(.green).withBold(),
    survived_danger_style: Style = Style.default.withFg(.red).withBold(),
    timeout_warning_style: Style = Style.default.withFg(.yellow),
    op_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn outcomeBadge(o: MutantOutcome) []const u8;

    pub fn survivedCount(self: MutationScoreCard) usize;

    pub fn scorePct(self: MutationScoreCard) u8;

    pub fn takeOpen(self: *MutationScoreCard) ?usize;

    pub fn handleKey(self: *MutationScoreCard, key: Key) bool;

    pub fn handleMouse(self: *MutationScoreCard, event: MouseEvent, area: Rect) bool;

    pub fn render(self: MutationScoreCard, area: Rect, buf: *Buffer) void;
};

pub const MutantOutcome = enum {
    killed,
    survived,
    timed_out,
};

pub const MutantEntry = struct {
    location: []const u8,
    operator: []const u8,
    diff_preview: []const u8 = "",
    outcome: MutantOutcome = .killed,
};
```

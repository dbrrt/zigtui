# DiffPatchCard

`DiffPatchCard`: a proposed patch to one file, with an accept or reject
choice on each hunk.

![DiffPatchCard](../screenshots/diff_patch_card.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawDiffPatchCard(s: *Stage) !void {
    const decisions = try s.once([_]zui.ai.PatchDecision{ .accepted, .pending });
    try s.widget(zui.ai.DiffPatchCard{
        .path = "src/orders.zig",
        .decisions = decisions,
        .current = 1,
        .focused = true,
        .hunks = &.{
            .{ .header = "@@ -14,2 +14,2 @@", .lines = "-const grace_ms = 0;\n+const grace_ms = 30_000;" },
            .{ .header = "@@ -42,2 +42,3 @@", .lines = " if (!order.paid) {\n+    log.warn(\"unpaid table\", .{});\n }" },
        },
    });
}
```

## Reference

From [`src/widget/diff_patch_card.zig`](../../src/widget/diff_patch_card.zig).

```zig
pub const DiffPatchCard = struct {
    path: []const u8,
    hunks: []const PatchHunk = &.{},
    /// Caller-owned decisions, one per hunk.
    decisions: []PatchDecision = &.{},
    /// Selected hunk index.
    current: usize = 0,
    /// First visible body line.
    scroll: usize = 0,
    focused: bool = false,
    borders: BorderSet = .rounded,
    style: Style = .{},
    title_style: Style = Style.default.withBold(),
    hunk_style: Style = Style.default.withFg(.cyan),
    added_style: Style = Style.default.withFg(.green),
    removed_style: Style = Style.default.withFg(.red),
    meta_style: Style = Style.default.withDim(),
    border_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Counts = struct { added: usize = 0, removed: usize = 0 };

    /// Added and removed line totals across all hunks.
    pub fn counts(self: DiffPatchCard) Counts;

    pub fn acceptAll(self: *DiffPatchCard) void;

    pub fn rejectAll(self: *DiffPatchCard) void;

    /// Up/Down move between hunks, `y` accepts, `n` rejects, `a` accepts all,
    /// Space/Enter cycles the active hunk, and PageUp/PageDown scroll.
    pub fn handleKey(self: *DiffPatchCard, key: Key, area: Rect) bool;

    /// Clicking a hunk selects it; clicking its `[?]` badge cycles its
    /// decision, and the wheel scrolls.
    pub fn handleMouse(self: *DiffPatchCard, event: MouseEvent, area: Rect) bool;

    pub fn render(self: DiffPatchCard, area: Rect, buf: *Buffer) void;
};

pub const PatchDecision = enum {
    pending,
    accepted,
    rejected,

    pub fn badge(self: PatchDecision) []const u8;
};

pub const PatchHunk = struct {
    /// Optional `@@ -1,3 +1,4 @@` heading.
    header: []const u8 = "",
    /// Unified diff lines (`+`, `-`, ` `).
    lines: []const u8,
};
```

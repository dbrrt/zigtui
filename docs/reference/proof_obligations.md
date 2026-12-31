# ProofObligations

`ProofObligations`: formal verification assertions table (`precondition`,
`loop invariant`, `bounds`) with SMT solver verdict and runtime.

![ProofObligations](../screenshots/proof_obligations.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawProofObligations(s: *Stage) !void {
    try s.widget(zui.dev.ProofObligations{
        .title = "Proof Obligations: sauce.zig",
        .obligations = &.{
            .{ .kind = "precond", .goal = "batch.len > 0", .solver = "z3", .verdict = .proven, .solve_ms = 9 },
            .{ .kind = "inv", .goal = "brix_sum <= MAX_BRIX", .solver = "z3", .verdict = .proven, .solve_ms = 24 },
            .{ .kind = "bounds", .goal = "lane_idx < 16", .solver = "cvc5", .verdict = .counterexample, .solve_ms = 41 },
            .{ .kind = "no-ovf", .goal = "temp_c * gain < 32767", .solver = "cvc5", .verdict = .timeout, .solve_ms = 500 },
        },
    });
}
```

## Reference

From [`src/widget/proof_obligations.zig`](../../src/widget/proof_obligations.zig).

```zig
pub const ProofObligations = struct {
    title: []const u8 = "Proof Obligations",
    obligations: []const ProofObligationRow = &.{},
    selected: usize = 0,
    prove_requested: ?usize = null,
    show_solver_times: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No proof obligations generated",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    proven_success_style: Style = Style.default.withFg(.green).withBold(),
    cex_danger_style: Style = Style.default.withFg(.red).withBold(),
    timeout_warning_style: Style = Style.default.withFg(.yellow),
    kind_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn verdictBadge(v: SolverVerdict) []const u8;

    pub fn provenCount(self: ProofObligations) usize;

    pub fn takeProve(self: *ProofObligations) ?usize;

    pub fn handleKey(self: *ProofObligations, key: Key) bool;

    pub fn handleMouse(self: *ProofObligations, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ProofObligations, area: Rect, buf: *Buffer) void;
};

pub const SolverVerdict = enum {
    proven,
    counterexample,
    timeout,
};

pub const ProofObligationRow = struct {
    kind: []const u8,
    goal: []const u8,
    solver: []const u8 = "z3",
    verdict: SolverVerdict = .proven,
    solve_ms: u32 = 0,
};
```

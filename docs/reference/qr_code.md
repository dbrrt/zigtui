# QrCode

`QrCode`: text as a QR code, small enough for a terminal.

It makes codes of versions 1 to 10, for up to 271 bytes.

![QrCode](../screenshots/qr_code.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawQrCode(s: *Stage) !void {
    (try zui.QrCode.init("https://github.com/dbrrt/zigtui", .low)).render(s.area, s.buf);
}
```

## Reference

From [`src/widget/qr_code.zig`](../../src/widget/qr_code.zig).

```zig
pub const QrCode = struct {
    /// Side length in modules, without the margin.
    size: u16,
    modules: Bits = .initEmpty(),
    /// Light modules around it. Scanners like 4, but 2 mostly do.
    margin: u16 = 2,

    /// How much of the code can be damaged: about 7, 15, 25 or 30 percent.
    pub const Level = enum { low, medium, quartile, high };

    /// Works out the code. Do it when the text changes, not on every frame.
    pub fn init(content: []const u8, level: Level) error{TextTooLong}!QrCode;

    pub fn isDark(self: *const QrCode, x: usize, y: usize) bool;

    /// Columns it takes. It is half as many rows.
    pub fn width(self: QrCode) u16;

    pub fn height(self: QrCode) u16;

    /// Draws the code in the middle of the area, always dark on light. A part
    /// of a code cannot be read, so nothing is drawn where it does not fit.
    pub fn render(self: QrCode, area: Rect, buf: *Buffer) void;
};
```

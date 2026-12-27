default: test

# Run the interactive demo app (needs a real terminal)
demo:
    zig build run

# Render one demo frame as text, no terminal needed: just screenshot order
screenshot tab="menu":
    @zig build
    @./zig-out/bin/zui --screenshot {{tab}}

# Render each widget to docs/screenshots. Needs Python Pillow.
screenshots:
    @zig build screenshots > /tmp/zui-widget-shots.ndjson
    @python3 tools/render_shots.py /tmp/zui-widget-shots.ndjson docs/screenshots

# Run the test suite
test:
    zig build test --summary all

# Build the demo binary into zig-out/bin
build:
    zig build

# Build in release mode
release:
    zig build -Doptimize=ReleaseFast

# Check formatting without modifying files
fmt-check:
    zig fmt --check build.zig src tools

# Format all sources in place
fmt:
    zig fmt build.zig src tools

# Remove build artifacts and the local cache
clean:
    rm -rf zig-out .zig-cache

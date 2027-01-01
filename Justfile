default: test

# Browse every widget (needs a real terminal)
demo:
    zig build run

# Open the VS Code-like terminal editor (needs a real terminal): just code [path]
code *args:
    zig build example-vscode {{ if args == "" { "" } else { "-- " + args } }}

# Render the gallery at one widget as text, no terminal needed: just screenshot Table
screenshot widget="List":
    @zig build
    @./zig-out/bin/zui --screenshot {{widget}}

# Render each widget to docs/screenshots. Needs Python Pillow.
screenshots:
    @zig build screenshots > /tmp/zui-widget-shots.ndjson
    @python3 tools/render_shots.py /tmp/zui-widget-shots.ndjson docs/screenshots

# Write docs/reference again
reference:
    zig build reference

# Build the website and serve it on http://localhost:8000. Needs omint.
site:
    zig build site openmint
    omint build zig-out/openmint --out "{{justfile_directory()}}/zig-out/site/docs" --base-path /docs
    python3 -m http.server --bind 127.0.0.1 --directory zig-out/site 8000

# Preview the docs with OpenMint on http://localhost:3000. Needs omint.
docs:
    zig build openmint
    omint dev zig-out/openmint

# Run the test suite
test:
    zig build test --summary all

# Build the gallery into zig-out/bin
build:
    zig build

# Build in release mode
release:
    zig build -Doptimize=ReleaseFast

# Check formatting without modifying files
fmt-check:
    zig fmt --check build.zig src samples tools examples

# Format all sources in place
fmt:
    zig fmt build.zig src samples tools examples

# Remove build artifacts and the local cache
clean:
    rm -rf zig-out .zig-cache

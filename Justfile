default: test

# Run the interactive demo app (needs a real terminal)
demo:
    zig build run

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
    zig fmt --check build.zig src

# Format all sources in place
fmt:
    zig fmt build.zig src

# Remove build artifacts and the local cache
clean:
    rm -rf zig-out .zig-cache

#!/bin/sh
set -eu
# Run after assemble.sh, from the repository root.
cargo run --frozen --quiet -- pack target/pattern-0.bin > target/PatternB
cargo run --frozen --quiet -- inspect target/PatternB 131072
sha256sum target/PatternB
cargo run --manifest-path replay/Cargo.toml --release --frozen

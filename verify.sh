#!/bin/sh
set -eu
# Run after assemble.sh, from the repository root.
cargo run --frozen --quiet -- pack target/pattern-0.bin > target/PatternB
cargo run --frozen --quiet -- inspect target/PatternB 131072
sha256sum target/PatternB

cargo run --frozen --quiet -- pack target/weather.bin > target/WeatherBand
cargo run --frozen --quiet -- inspect target/WeatherBand 218624
cargo run --frozen --quiet -- weather target/WeatherBand
sha256sum target/WeatherBand

cargo run --frozen --quiet -- pack target/harbor.bin > target/HarborSurvey
cargo run --frozen --quiet -- inspect target/HarborSurvey 216448
cargo run --frozen --quiet -- harbor target/HarborSurvey
sha256sum target/HarborSurvey

cargo run --frozen --quiet -- pack target/lowwater.bin > target/LowWater
cargo run --frozen --quiet -- inspect target/LowWater 232448
cargo run --frozen --quiet -- lowwater target/LowWater
sha256sum target/LowWater

cargo run --frozen --quiet -- pack target/mixdown.bin > target/AfterHours
cargo run --frozen --quiet -- inspect target/AfterHours 250368
cargo run --frozen --quiet -- mixdown target/AfterHours
sha256sum target/AfterHours

cargo run --manifest-path replay/Cargo.toml --release --frozen

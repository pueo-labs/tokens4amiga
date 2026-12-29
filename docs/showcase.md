# Host Showcase: PAL OCS Amiga Monitor Diorama

Exploratory **host showcase** only for [issue 5](https://github.com/pueo-labs/tokens4amiga/issues/5). Nothing here enters any 68000 Hunk (`PatternB`, `WeatherBand`, `HarborSurvey`), touches Paula audio timing, assumes ECS/AGA features, or claims a WinUAE or physical A500 hardware pass.

## Canonical capture vs shallow monitor diorama

The unadorned PAL OCS radio-dial frame is canonical:

- **Canonical unadorned capture (`docs/showcase/native.svg`, 320x256 PAL OCS at 2x = 640x512):** rendered strictly from the 8-entry 12-bit `$0RGB` Copper palette in the `WeatherBand` hardware shadow after `r, c, a, a, a` (`DIRT` 4-bitplane + Copper, committed `FOG` bulletin, `LAMP + HORN` advisories, warm gold lamp beam at frame 3). Bound via `data-hunk-sha256` to unchanged `target/WeatherBand` (`2,104 B` Hunk, SHA-256 `a79b1abc46662bffdad83660fa273305bc1419b4c2108dc1aa09617dda126dda`). Uses a 100% original 8x8 uppercase host bitmap font (no Kickstart/Topaz ROM bytes) and strictly 12-bit OCS colors (no 24-bit ECS/AGA colors).
- **Three framed monitor diorama views (`docs/showcase/left.svg`, `docs/showcase/fixed.svg`, `docs/showcase/right.svg`, 448x336 at 2x = 896x672):** place a shallow monitor surround and subtle bezel specular highlights around the exact same 320x256 PAL OCS frame at three distinct parallax depths (`rear = 5 * v`, `chassis = -2 * v`, `shine = 8 * v` for `v in {-1, 0, +1}`). The 320x256 screen group stays locked at fixed `(64, 40)` and is painted **last**, outside every surround and glass layer, so all dial frequency labels and advisories stay unobstructed and byte-identical across every view.

## Verification and planted negative controls

Run from the repository root:

~~~sh
cargo fmt --check
cargo clippy --all-targets --frozen -- -D warnings
cargo test --frozen --test diorama
~~~

And after `sh assemble.sh`, `sh verify.sh` executes `target/WeatherBand` on `m68000 0.2.3`, confirms the live 40-byte Chip-RAM OCS shadow and Hunk SHA-256 match `a500::diorama::canonical_showcase_machine()`, and independently reads back every pixel of all four SVGs under `docs/showcase/`.

To regenerate all four SVGs after an intentional change to `WeatherBand`, run `AMIGA_SHOWCASE_REFRESH=1 cargo test --frozen --test diorama`, inspect the diff, then re-run without it.

`tests/diorama.rs` verifies:
1. Strict 12-bit OCS `$0RGB` color compliance across all `320 * 256 = 81,920` pixels and high dial-label luminance contrast.
2. Independent pixel-by-pixel SVG readback across `native.svg`, `left.svg`, `fixed.svg`, and `right.svg` with zero gaps, zero overlaps, and byte-identical `<g shape-rendering="crispEdges">` payload painted last.
3. Bounded keyboard camera stepping (`DioramaCamera`, clamped `-1..=+1`; no webcam tracking or external UI framework).
4. Five planted negative controls that must fail closed: (a) 1-pixel mutation on the radio-dial label row, (b) 1-pixel mutation in the Copper sky band, (c) tampered `WeatherBand` Hunk SHA-256 digest, (d) trailing glass overlay painted after the screen payload, and (e) 1-pixel shift of the `(64, 40)` screen aperture.

## Honest limits

This showcase is rendered on the host from the verified 40-byte `m68000` OCS shadow table with an original 8x8 host font. Replacing it with a recorded WinUAE stock PAL OCS A500 frame (using user-supplied Kickstart/Workbench media) and evaluating dial readability in a blind comparison remain open under [issue 5](https://github.com/pueo-labs/tokens4amiga/issues/5).

# Layered Phosphor-Lighting and Weather Study (`NOCARRIER.BAS`)

This note records the bounded visual-layer study for `NOCARRIER.BAS` (Issue #49) using pure QB64-PE BASIC operations (`_COPYIMAGE` mode 33, `_PUTIMAGE`, `_FREEIMAGE`) with zero external libraries, zero asset files, and zero changes to `QBARRAGE.BAS`, `STARTER.BAS`, `PROOF.BAS`, `NETPLAY.BAS`, or the checksummed magazine listings.

## Visual Layers Studied

Pass `--baseline-art` to `nocarrier` to render the matched baseline (`layerFx = 0`) against the layered presentation (`layerFx = -1`, default):

1. **Deep-night to sunrise skyline silhouettes (`PaintRow`, `BuildTown`):**
   - Grades far and mid skyline silhouettes with depth/horizon haze that lifts from deep night toward sunrise (`Stage 8`), with a light-facing rim bevel oriented toward the active moon or sunrise position.
   - Adds deterministic course-level brick luminance variation and half-pulled window blinds strictly inside already-solid `terImg` building rectangles (`alpha = 255`) using a pure-integer spatial hash (`0` extra `Rand#`/`Pick%` calls and bit-exact `solid(x, y)` collision mask).
2. **Grounded rooftop and crater-rim phosphor bounce (`Repaint`, `GroundSurfaceY%`, `GroundGlow`, `FightDraw`):**
   - Pre-bakes 8 tiny `128 x 48` elliptical half-dome bounce sprites (`bounceHw(0..7)`, `192 KiB` total RGBA) in `Repaint` using the active P1 Green or P3 Amber `Ink~&` ramp and frees them cleanly through `Hard` on every `Recolor` palette switch.
   - Uses read-only `IsSolid%` probing (`GroundSurfaceY%`) so transient impact glows and standing-sysop CRT spill illuminate nearby solid roof and crater ledges without floating in empty sky or altering `solid(x, y)`. Suppressed under `calm` motion.
3. **Cue-preserving weather and particle ordering (`FightDraw`):**
   - Draws `Weathering` (rain, snow, lightning) behind trajectory trails (`trX/trY`), aim dots (`DrawAim`), wind chevron, and HUD panels so duel decision cues remain sharp in both palettes.

## Native Windows x64 Mode-33 Measurements

Measured with QB64-PE `4.8.1` on native Windows x64 (`1280 x 720` mode-33 hardware window, unthrottled per-frame render including `FightDraw`, `_COPYIMAGE(canvas, 33)`, `_PUTIMAGE`, `_DISPLAY`, `_FREEIMAGE`):

- **Cold `Repaint` latency:** `311 ms` (`32` persistent hardware images created; `+8` `128 x 48` bounce sprites = `+192 KiB` VRAM over the ~`27.5 MiB` baseline RGBA surface set).
- **Repeated palette-switch resource recovery (20 consecutive `Recolor` + `DrawTown` toggles between P1 Green and P3 Amber):**
  - Average `936.1 ms`, max `1,013 ms` (dominated by full `1280 x 720` software `terImg` recoloring and sky/row regeneration).
  - Persistent hardware handles before: `36`; after 20 toggles: `36`; peak persistent: `36` (`+1` transient `canvas` upload freed every frame in `Present` = `37` peak concurrent mode-33 handles, `0` leaks).
- **120-frame matched motion duel (fixed seed, active crater, Stage 3 night and Stage 8 sunrise, both palettes):**

| Stage | Palette | Mode | p50 (ms) | p95 (ms) | p99 (ms) | Live / Peak persistent HW images |
| --- | --- | --- | ---: | ---: | ---: | ---: |
| Stage 3 (night, rain) | P1 Green | Baseline (`layerFx=0`) | 3 | 4 | 6 | 36 / 36 |
| Stage 3 (night, rain) | P1 Green | Layered (`layerFx=-1`) | 3 | 4 | 4 | 36 / 36 |
| Stage 3 (night, rain) | P3 Amber | Baseline (`layerFx=0`) | 3 | 4 | 4 | 36 / 36 |
| Stage 3 (night, rain) | P3 Amber | Layered (`layerFx=-1`) | 3 | 3 | 4 | 36 / 36 |
| Stage 8 (sunrise) | P1 Green | Baseline (`layerFx=0`) | 3 | 3 | 4 | 36 / 36 |
| Stage 8 (sunrise) | P1 Green | Layered (`layerFx=-1`) | 3 | 4 | 4 | 36 / 36 |
| Stage 8 (sunrise) | P3 Amber | Baseline (`layerFx=0`) | 2 | 3 | 4 | 36 / 36 |
| Stage 8 (sunrise) | P3 Amber | Layered (`layerFx=-1`) | 3 | 4 | 4 | 36 / 36 |

## Automated Invariance and Legibility Checks

Verified on every build via `test/nocarrier_driver.bas` (`build/test_nocarrier`):

- **Zero RNG drift:** `seed` after `StartFight` and after full `BotFight%` matches bit-for-bit between `layerFx = 0` and `layerFx = -1` on both Stage 3 (night) and Stage 8 (sunrise).
- **Bit-exact terrain and craters:** `solid(x, y)` collision mask rolling hash matches bit-for-bit before and after `Explode` crater carving across both modes.
- **Identical trajectory and duel outcome:** stepped flight coordinates (`sx(1)`, `sy(1)`), `winner`, `turnNo`, `fhp(1..2)`, and `wind` match identically with visual layers toggled.
- **Grounded glow and contrast controls:** `GroundSurfaceY%` returns `-1` in open sky, locks onto solid rooftop ledges without mutating `solid()`, and aim-dot/HUD phosphor contrast remains `>= 200` primary-channel delta over dark HUD strips in both P1 Green and P3 Amber.

## Scope and Limits

- Hardware frame timings above were captured on one Windows x64 host; Linux X11/Xvfb and macOS native visual inspection and human side-by-side readability evaluation remain open under #49.
- `QBARRAGE.BAS`, `STARTER.BAS`, `STEP1..4.BAS`, `PROOF.BAS`, `NETPLAY.BAS`, and all magazine listings are untouched.

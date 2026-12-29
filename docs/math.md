# Math

Two pieces of math hold qbarrage together: the flight of a floppy through wind and gravity, and the proof codes that let a person type 2,000 lines of BASIC without a silent typo. Both are specified here with proofs. Tags: **[derived]** proven on this page; **[design]** a chosen constant, adjustable; **[source]** linked documentation.

## Part 1: ballistics

### 1.1 Model

World coordinates in pixels, x to the right, y **up** (the renderer flips y for the screen). A throw starts at (x0, y0) with speed v and elevation theta, measured from the horizontal toward the opponent (the side sign s = +1 for the left player, -1 for the right one). Gravity g pulls down; wind is a constant horizontal acceleration a_w for the whole round. No drag.

    x(t) = x0 + s v cos(theta) t + (1/2) a_w t^2
    y(t) = y0 + v sin(theta) t - (1/2) g t^2

These are the exact solutions of x'' = a_w, y'' = -g with the given initial conditions **[derived]**.

Constants **[design]**: g = 200 px/s^2. Power p in 1..100 maps to v = v_max p / 100 with v_max = sqrt(640 g) ~= 357.8 px/s, chosen so that a full-power 45 degree throw with no wind travels 640 px on level ground (section 1.4). Wind a_w is drawn each round as an integer in [-W, W] px/s^2 with W = 60, shown as an arrow whose length is proportional to a_w.

### 1.2 Closed form, not step-by-step integration

The simulation evaluates the closed form at t_k = k dt (dt = 1/60 s) instead of integrating velocity step by step. The reason is that step-by-step schemes accumulate error that would make the type-in edition, the network server and a reader's hand calculation disagree.

For constant acceleration a, explicit Euler (position updated with the old velocity) gives after k steps **[derived]**

    x_k = x0 + v0 k dt + a dt^2 k (k - 1) / 2

while the exact value is x0 + v0 k dt + a (k dt)^2 / 2, so the error is

    x_k - x(t_k) = -a dt t_k / 2

which grows linearly in time. Semi-implicit Euler (velocity first) has error +a dt t_k / 2. With g = 200 px/s^2, dt = 1/60 s and a 2.5 s flight, that is about 4.2 px vertically: enough to turn a hit into a miss. Velocity Verlet is exact for constant acceleration, but the closed form is simpler to read in a listing and has no state to drift.

**Floating-point error [derived].** Positions are computed in DOUBLE. Each evaluation is a handful of multiplies and adds of quantities below 10^4 px; with unit roundoff 2^-53 ~= 1.1e-16 the absolute error is below 10^-10 px, far under a pixel. In SINGLE (unit roundoff 2^-24 ~= 6e-8) it would be around 10^-3 px for the same magnitudes, still sub-pixel, but DOUBLE costs nothing here.

**Determinism.** `SIN` and `COS` may differ in the last bits between C++ math libraries on different systems. In network play only the server simulates, so clients never need bit-identical results; they draw what the server reports.

### 1.3 Collision: what the pixel walk guarantees

**Type-in listings.** The starter samples `POINT(INT(x), INT(y))` at 240 steps per simulated second. Only the wall and player colors stop a flight. Each add-on also stops at the lit-window color. A blended edge left by the browser after erasing a disc is passable. The full game below uses a separate solid-pixel table.

Call the unit square centered on integer pixel (i, j) a cell. Each tick the game rounds the exact position to a cell and walks from the previous cell to the new one, testing each cell against the skyline bitmap and both players' boxes. The walk follows the chord between the two cell **centers**, one step in x or one step in y at a time (4-connected). When the chord passes exactly through a corner the walk takes the y step first.

The guarantee is about walls, not about every cell the true arc touches:

1. **No wall can be jumped [derived].** The walk is 4-connected, and a 4-connected path cannot get from one side of a one-pixel wall to the other without landing on it, even when the wall's pixels join only at corners. This holds at any speed. (An 8-connected line could slip between two diagonal pixels, which is why it is not used.)
2. **The walk stays within one pixel of the arc [derived].** For a quadratic path p(t) on an interval of length h, the largest distance between the curve and its chord is |p''| h^2 / 8. With |p''| <= sqrt(g^2 + W^2) ~= 209 px/s^2 and h = 1/60 s, that is at most 0.0073 px. Rounding moves each end of the chord by at most 1/2 px per axis. So every point of the arc is within 0.5073 px per axis of the walked chord, and any cell the arc enters is either walked or directly next to a walked cell.

**What it does not guarantee.** The arc can clip the corner of a cell the walk never tests, so a lone pixel can be missed, or hit one pixel early. The smallest case with a diagonal step: over one tick let x = 60 t and y = -(175/3) t - 100 t^2. The ends are exactly (0, 0) and (1, -1). At t = 1/120 s, x = 1/2 while y = -71/144 is still above -1/2, so the arc then spends about 0.12 ms inside cell (1, 0). The walk goes y first, through (0, -1), and never tests (1, 0).

`test/test_collision.bas` measures the difference. It finds each cell crossing from the exact roots of x(t) = i + 1/2 and y(t) = j + 1/2, and counts a cell only if the arc spends time in its interior; touching an edge or a corner is not a visit. Measured on QB64-PE v4.8.1:

| check | result |
|---|---|
| 4,600 legal throws, 2,888,098 cells entered by the arc | the walk skips 11.07% of them; every skipped cell is next to a walked one |
| 2,976 chords against vertical, horizontal and diagonal one-pixel walls | 0 leaks |
| 377 chords mirrored left to right | same cells, mirrored |
| 4,800 throws at damaged skylines, both rules | same impact pixel 78.0%, within 1 px 98.2%, different outcome (who or what was hit) in 5 throws |

A few grazing throws land far apart (456 px in the worst case), because one rule clips a roof edge that the other clears.

**Decision [design].** The game keeps the discrete walk. It is short enough to type, uses integer cells that a reader can check by hand, treats both players identically, and is the same rule in `QBARRAGE.BAS` and in the server in `NETPLAY.BAS`. An exact quadratic walk would add root finding to the listing and change about one throw in a thousand.

### 1.4 Range on level ground, and the best angle with wind

Landing at the launch height (y(t) = y0) happens at t* = 2 v sin(theta) / g, so the range is **[derived]**

    R(theta) = (v^2 / g) sin(2 theta) + 2 s a_w v^2 sin^2(theta) / g^2

With no wind, R is largest at theta = 45 degrees and equals v^2 / g, which fixes v_max above. With wind, setting dR/dtheta = 0 gives

    cos(2 theta) + (s a_w / g) sin(2 theta) = 0,   so   tan(2 theta) = -g / (s a_w)

A tailwind (s a_w > 0) makes tan(2 theta) negative, so 2 theta lies between 90 and 180 degrees and the best angle is above 45: a higher lob spends longer being pushed. A headwind lowers it. The built-in opponent uses this formula plus an error term that shrinks each turn, which reads as "learning the wind".

### 1.5 Craters

An impact at integer pixel (xc, yc) clears every skyline pixel (x, y) with

    (x - xc)^2 + (y - yc)^2 <= r^2

using integer arithmetic only, so the crater is exactly reproducible on every machine **[derived]**. r = 12 px for a standard 360K floppy **[design]**. A player within r + 4 px of the impact is hit.

### 1.6 Arsenal payloads **[design]**

Classic mode (and protocol v1 default) uses only the `360K` standard floppy. Optional Arsenal mode adds three limited crate payloads that share the exact same closed-form ballistics:

| payload | count per match | crater radius r | notes |
|---|---|---|---|
| `360K` | unlimited | 12 px | Standard floppy; default in all modes |
| `1.44M` | 2 | 18 px | High-density disk; deeper trenching |
| `RAID` | 1 | 8 px each | 3-disk burst at `theta - 4`, `theta`, `theta + 4` deg (clamped to 1..89) |
| `ZIP` | 1 | 14 px | Skipper disk: reflects once elastically (`e = 0.72`) off skyline terrain before detonating on the second impact |

For a `ZIP` bounce at `(xb, yb)` with instantaneous velocity `(vx, vy) = (s v cos(theta) + a_w t, v sin(theta) - g t)`, the collision normal is determined by which axis stepped into the solid pixel during the 4-connected DDA walk: stepping horizontally reflects `vx' = -e vx, vy' = e vy`; stepping vertically reflects `vx' = e vx, vy' = -e vy`. The post-bounce arc then restarts the exact closed form from `(xb, yb)` with `t = 0` and initial velocity `(vx', vy')` **[derived]**.

### 1.7 Exact power solver for target (dx, dy) and AI learning

The type-in game (`QBARRAGE.BAS`) launches at `(pX + 9s, pY + 15)`. Network play (`NETPLAY.BAS`) differs and launches at `(pX + 8s, pY + 14)`; query `RULES` on the server or see the [server hit tests](protocol.md#throw-rules) for the exact launch point, hit box, splash, and physics constants.

Given a launch point `(x0, y0)`, target `(xt, yt)`, side sign `s in {+1, -1}`, horizontal target distance `dx = s (xt - x0) > 0`, height difference `dy = yt - y0`, effective tailwind `a_eff = s a_w`, and candidate elevation `theta in (0, 90)` degrees, eliminate `v t` between the two closed-form equations **[derived]**:

    dx sin(theta) - dy cos(theta) = (1/2) (g cos(theta) + a_eff sin(theta)) t^2

Whenever both numerator `N = dx sin(theta) - dy cos(theta) > 0` and denominator `D = g cos(theta) + a_eff sin(theta) > 0`, the exact flight time and launch speed are:

    t = sqrt(2 N / D)
    v = (dy + (1/2) g t^2) / (t sin(theta))
    p = 100 v / v_max

The built-in opponent starts from the wind-optimal angle of Section 1.4, searches lofted angles up to 82 degrees if a building blocks the path (and checks that `10 <= p <= 100`), then adds a turn-decaying perturbation **[design]**:

    err_k = err_0 * decay^k

with tier parameters:

| tier | name | angle err_0 (deg) | power err_0 | decay per turn | obstacle loft |
|---|---|---|---|---|---|
| 1 | `300 BAUD` | 10.0 | 14.0 | 0.80 | no |
| 2 | `2400 BAUD` | 6.0 | 8.0 | 0.65 | yes |
| 3 | `56K` | 2.5 | 3.5 | 0.50 | yes |

If no angle in the search has a clear arc, an opponent draws a new angle from 30 to 82 degrees each turn and solves the power for it (or uses full power if there is no solution). Its craters then land in different places and dig a way through. A fixed fallback throw does not work here: the aim error shrinks each turn, so the opponent repeats the same blocked throw.

### 1.8 Deterministic PRNG for match seeds **[design]**

To guarantee identical skylines, windows, and wind sequences across Windows, Linux, and macOS (independent of runtime `RND`), qbarrage uses a 32-bit LCG evaluated in 64-bit integer arithmetic (`_INTEGER64`):

    state_{k+1} = (1664525 * state_k + 1013904223) mod 2^32
    next15      = floor(state_{k+1} / 65536) mod 32768

Using the upper 15 bits avoids the low-bit periodicity of power-of-two LCGs. An initial seed `seed > 0` initializes `state_0 = seed mod 2^32`.

In `QBARRAGE.BAS`, round `n` of a match starts from `seed + (n - 1) * 100003`. A round's skyline and wind therefore depend only on the match seed and the round number, not on how many throws came before, so two people who enter the same seed face the same rounds. Decoration such as sparks uses `RND` and never touches this generator. `NETPLAY.BAS` uses the same generator with simpler buildings, so one seed gives different skylines in the two programs; the server sends its skyline to every client.

### 1.9 Arena benchmark: paired rounds and the interval

`netplay --bench` plays every skyline and wind twice with the rooftops swapped. The same rooftop throws first both times, so each side has the first throw once. The two rounds share their skyline and are not independent, so the unit of evidence is the skyline, not the round.

A win counts 1 and an unfinished round 1/2. For `n` skylines and an average score `m`, the printed range is the Wilson interval with `z = 1.96`:

```
center = (m + z^2 / (2n)) / (1 + z^2 / n)
half   = z * sqrt(m (1 - m) / n + z^2 / (4 n^2)) / (1 + z^2 / n)
```

A score between 0 and 1 with mean `m` has variance at most `m (1 - m)`, so this range is usually wider than it has to be. That is deliberate. In a simulation of 4,000 benchmarks for each of 16 cases (four score patterns, 5 to 250 skylines) it held the true score at least 93% of the time. The simpler `m +- z s / sqrt(n)` fell to 22% for a lopsided pairing with 5 skylines, because five equal results look like certainty. The verdict line names a side only when the whole range is on one side of 50%.

Both `--bench` and `--serve --arena K` draw skylines and winds from an isolated skyline PRNG stream seeded from `--seed`, so any two opponents tested on the same seed face the exact same `K` paired skylines regardless of how many throws occurred on earlier pairs.

In `--arena` mode (and in `--ref-rows` floor/ceiling rows), unfinished rounds are excluded from the decisive count `d = wins + losses` with `n = d / 2` skyline units. Interior counts (`0 < wins < d`) use the Wilson 95% interval (`wilson95`). Boundary counts (`wins = 0` or `losses = 0`) use the exact one-sided 95% Clopper-Pearson bound (`clopper_pearson_upper95`): `[0, 1 - 0.05^(1/n)]` at 0% and `[0.05^(1/n), 1]` at 100%.

With `--arena-stop`, each completed skyline pair `p` produces a symmetric pair difference `d_p = (r_1 + r_2) / 2` in `{-1, -0.5, 0, +0.5, +1}` (where `r_i` is `+1` for an agent win, `0` for an unfinished round, and `-1` for an AI win). Under equal opponents with rooftops and first-thrower parity swapped, `E[d_p] = 0`, so for every fixed betting fraction `lambda` in `{0.25, 0.5, 0.75}` the product `M_p(lambda) = prod_{i=1..p} (1 + lambda * d_i)` is a nonnegative martingale with expectation 1 **[derived]**. The averaged positive and negative e-processes `E_p(+) = (1/3) sum M_p(lambda)` and `E_p(-) = (1/3) sum M_p(-lambda)` satisfy Ville's inequality: stopping only on a completed pair when `E_p(+) >= 40` (with `A_stronger`) or `E_p(-) >= 40` (with `B_stronger`) bounds the two-sided false-positive probability across all stopping times by `2 / 40 = 0.05`.

## Part 2: proof codes for the type-in listing

### 2.1 Normalization

The QB64-PE editor reformats keyword case and spacing, so codes are computed on a normalized line:

1. Outside string literals, letters are folded to upper case.
2. Outside string literals, spaces are removed, except that a single space is kept between two characters that are both letters, digits an underscore, a period or one of the type-suffix characters `$ % & ! #`. This keeps `PRINT A` distinct from `PRINTA`, and `IF _KEYDOWN` from `IF_KEYDOWN`, which BASIC reads as different names. Spaces next to other characters, such as in `IF (` or before a closing ` _`, may be left out: the compiler accepts both forms.
3. Inside string literals nothing changes.

Let the normalized line be the character codes c_1, ..., c_n with n <= 250 (listing lines are capped at 72 characters, so this always holds).

### 2.2 The code

    C = (sum_{i=1..n} i c_i) mod 251
    L = n mod 16
    proof code = two hex digits of C followed by one hex digit of L

251 is prime, and every printable ASCII code lies in 32..126.

### 2.3 What it always catches **[derived]**

This holds for mistakes in the normalized line of 2.1. A space that 2.1 ignores is not a mistake: the compiler ignores it too.

1. **Any single wrong character.** Changing c_i to c_i' changes C by i (c_i' - c_i) mod 251. Here 1 <= i <= 250 and 1 <= |c_i' - c_i| <= 94, so neither factor is divisible by the prime 251 and neither is the product. C changes.
2. **Any swap of two different characters at distance d < 251.** Swapping c_i and c_j with j = i + d changes C by i c_j + j c_i - i c_i - j c_j = d (c_i - c_j), again a product of two factors not divisible by 251. Adjacent transpositions, the most common typing error, are the case d = 1.
3. **Any single inserted or dropped character, or any run of 1 to 15.** These change n by 1 to 15, so L changes.

### 2.4 What it can miss

Combinations of errors can cancel. Treating C as uniform on 251 values for an arbitrary combination, a line with multiple errors and an unchanged length passes with probability about 1/251, or 0.4% **[derived]** under that model. A printed note in the magazine tells the reader to retype a line rather than patch it when the code disagrees twice.

### 2.5 The whole-program check

Per-line codes cannot see a missing or swapped line. The proofreader also prints a program code over the sequence of line values C_1, ..., C_m:

    S1 = (sum_k C_k) mod 251,    S2 = (sum_k S1_k) mod 251

where S1_k is the running value of S1 after line k (a Fletcher-style pair). Dropping line k changes S1 unless C_k = 0, and swapping adjacent lines k and k+1 changes S2 by C_k - C_(k+1), which is nonzero whenever the two lines have different codes **[derived]**. The listing's last page prints the expected S1, S2 and the line count.

### 2.6 Finding a dropped or extra line

Codes are compared by position, so one dropped line shifts every later line and most of them then disagree. The proofreader therefore looks for the smallest shift that brings the codes back in step. At the first disagreement, at typed row i and printed line j, it tries every pair (a, b) of skipped rows and lines with max(a, b) = 1, 2, ..., 60 and accepts a pair when the next 4 codes match, or when both sides end together **[design]**.

- a = 0 means b printed lines are missing, b = 0 means a typed rows are extra, a = b means those rows need retyping.
- Dropping line j from a run of lines with equal codes leaves the same code sequence whichever of them went missing **[derived]**. The guide then gives the whole run and says to compare it by eye.
- If two pairs of the same size both fit, the guide says so and gives the region.
- Under the uniform model of section 2.4, a wrong shift matches 4 unrelated codes by chance with probability about (1/251)^4 per pair **[derived]**. Repeated short lines such as `END IF` are the realistic cause of a wrong or unclear reading.

This is advice only. Neither the per-line codes nor S1 and S2 change, and nothing but a full match prints PASS. Page checkpoints (S1 and S2 after every 55 lines) do the same job on paper: the first page whose checkpoint disagrees holds the first mistake, except when errors cancel as in section 2.4.

### 2.7 Bootstrapping the proofreader

`PROOF.BAS` cannot check itself before it works. So its own listing is short, has its codes printed beside every line like any other, and includes a known-answer self-test: it computes the code of the fixed sample line

    10 PRINT "SYSOP READY"

whose normalized form is `10 PRINT"SYSOP READY"` (length `n = 21`, `C = 244 = 0xF4`, `L = 5 = 0x5`, proof code `F45`), and prints `SELFTEST PASS` only if it matches `F45` along with a two-line Fletcher-251 check.

## Part 3: NO CARRIER

The story game has its own scale and its own collision. Nothing in Parts 1 and 2 depends on it.

**Flight.** World units are pixels of a 1280x720 town with y pointing down, g = 340 px/s^2, and full power is v = 760 px/s. Wind w (-95..95) accelerates a disk by 0.6 w px/s^2, or by 0.6 w / (1 + u) with u umbrellas. From (x0, y0) at angle a and power p percent:

    x(t) = x0 + cos(a) (p/100) v t + 0.6 w t^2 / 2
    y(t) = y0 - sin(a) (p/100) v t + g t^2 / 2

The program steps this with h = 1/960 s using x += vx h + ax h^2 / 2, then vx += ax h. For constant acceleration that recurrence reproduces the closed form exactly at every step, apart from rounding **[derived]**, so the step size decides only how finely collisions are sampled, not where a disk goes. The test compares the two.

**Sampling.** A disk is tested once per step. At launch speed it moves at most 760/960 = 0.79 px per step; a fall of 700 px beyond that adds up to sqrt(760^2 + 2 * 340 * 700) = 1027 px/s, or 1.07 px per step **[derived]**. Corners one pixel wide can be missed at the end of the longest falls. No wall in the town is that thin when it is painted.

**Blast.** Damage at distance d from a person's middle is D (1 - 0.65 c), where c = (d - 18) / (R + 26 - 18) held to 0..1 and R is the crater radius. It is zero from d = R + 26. A direct hit (d < 22) adds 8. The thrower takes half of their own blast. If one blast takes both, the thrower wins. Rivals whose throws come in threes do 0.6 of the damage each, and those who throw twice do 0.75.

| disk | R | D |
|---|---|---|
| 360K | 36 | 26 |
| 1.44M | 42 | 38 |
| RAID, each of 3 | 30 | 19 |
| ZIP | 78 | 30 |
| CD-ROM, after 90 steps of drilling | 46 | 36 |
| FREE TRIAL, then 10 a turn for 3 turns | 26 | 8 |

**The rival's aim.** A grid search over angle (24 to 84 degrees, step 3) and power (30 to 100, step 3) with coarse steps, then a fine search over power. The rival adds an error to both, close to normal, with a spread of 10.5 - 0.6 n power points in fight n and 0.35 times that in degrees. The spread shrinks by 18% each turn, down to 1.6.

**Falling.** A drop of f pixels costs (f - 40) / 6 health, between 0 and 30.

**Chance.** s <- 48271 s mod (2^31 - 1). The daily run is seeded from the date, so it is the same everywhere.

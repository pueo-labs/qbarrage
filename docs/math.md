# Math

Two pieces of math hold qbarrage together: the flight of a floppy through wind and gravity, and the proof codes that let a person type 400 lines of BASIC without a silent typo. Both are specified here with proofs. Tags: **[derived]** proven on this page; **[design]** a chosen constant, adjustable; **[source]** linked documentation.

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

### 1.3 Collision without tunneling

Between t_k and t_(k+1) the floppy moves along a short parabolic arc. qbarrage replaces the arc by its chord and walks the chord one pixel at a time, testing each pixel against the skyline bitmap and both players' boxes.

Two bounds make this safe **[derived]**:

1. **Pixel walking cannot skip a pixel.** The walk is 4-connected: each step moves one pixel in x or one pixel in y, choosing whichever boundary the chord crosses next. It therefore visits every pixel the chord passes through, and no one-pixel wall, straight or diagonal, can be jumped no matter how fast the throw. (An 8-connected line could slip between two diagonal pixels, which is why it is not used.)
2. **The chord stays close to the arc.** For a quadratic path p(t) on an interval of length h, the largest distance between the curve and its chord is |p''| h^2 / 8. (Write p(t) - chord(t) = (1/2) p'' t (t - h); its magnitude peaks at t = h/2 with value |p''| h^2 / 8.) With |p''| <= sqrt(g^2 + W^2) ~= 209 px/s^2 and h = 1/60 s, the deviation is at most 0.0073 px.

So the drawn trail, the collision test and the true parabola agree to well under a pixel.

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

Given a launch point `(x0, y0)`, target `(xt, yt)`, side sign `s in {+1, -1}`, horizontal target distance `dx = s (xt - x0) > 0`, height difference `dy = yt - y0`, effective tailwind `a_eff = s a_w`, and candidate elevation `theta in (0, 90)` degrees, eliminate `v t` between the two closed-form equations **[derived]**:

    dx sin(theta) - dy cos(theta) = (1/2) (g cos(theta) + a_eff sin(theta)) t^2

Whenever both numerator `N = dx sin(theta) - dy cos(theta) > 0` and denominator `D = g cos(theta) + a_eff sin(theta) > 0`, the exact flight time and launch speed are:

    t = sqrt(2 N / D)
    v = (dy + (1/2) g t^2) / (t sin(theta))
    p = 100 v / v_max

The built-in opponent starts from the wind-optimal angle of Section 1.4, searches lofted angles up to 80 degrees if a building blocks the path (and checks that `1 <= p <= 100`), then adds a turn-decaying perturbation **[design]**:

    err_k = err_0 * decay^k

with tier parameters:

| tier | name | angle err_0 (deg) | power err_0 | decay per turn | obstacle loft |
|---|---|---|---|---|---|
| 1 | `300 BAUD` | 10.0 | 14.0 | 0.80 | no |
| 2 | `2400 BAUD` | 6.0 | 8.0 | 0.65 | yes |
| 3 | `56K` | 2.5 | 3.5 | 0.50 | yes |

### 1.8 Deterministic PRNG for match seeds **[design]**

To guarantee identical skylines, windows, and wind sequences across Windows, Linux, and macOS (independent of runtime `RND`), qbarrage uses a 32-bit LCG evaluated in 64-bit integer arithmetic (`_INTEGER64`):

    state_{k+1} = (1664525 * state_k + 1013904223) mod 2^32
    next15      = floor(state_{k+1} / 65536) mod 32768

Using the upper 15 bits avoids the low-bit periodicity of power-of-two LCGs. An initial seed `seed > 0` initializes `state_0 = seed mod 2^32`.

## Part 2: proof codes for the type-in listing

### 2.1 Normalization

The QB64-PE editor reformats keyword case and spacing, so codes are computed on a normalized line:

1. Outside string literals, letters are folded to upper case.
2. Outside string literals, spaces are removed, except that a single space is kept between two characters that are both letters, digits or one of the type-suffix characters `$ % & ! #`. This keeps `PRINT A` distinct from `PRINTA`, which BASIC reads as a different name.
3. Inside string literals nothing changes.

Let the normalized line be the character codes c_1, ..., c_n with n <= 250 (listing lines are capped at 72 characters, so this always holds).

### 2.2 The code

    C = (sum_{i=1..n} i c_i) mod 251
    L = n mod 16
    proof code = two hex digits of C followed by one hex digit of L

251 is prime, and every printable ASCII code lies in 32..126.

### 2.3 What it always catches **[derived]**

1. **Any single wrong character.** Changing c_i to c_i' changes C by i (c_i' - c_i) mod 251. Here 1 <= i <= 250 and 1 <= |c_i' - c_i| <= 94, so neither factor is divisible by the prime 251 and neither is the product. C changes.
2. **Any swap of two different characters at distance d < 251.** Swapping c_i and c_j with j = i + d changes C by i c_j + j c_i - i c_i - j c_j = d (c_i - c_j), again a product of two factors not divisible by 251. Adjacent transpositions, the most common typing error, are the case d = 1.
3. **Any single inserted or dropped character, or any run of 1 to 15.** These change n by 1 to 15, so L changes.

### 2.4 What it can miss

Combinations of errors can cancel. Treating C as uniform on 251 values for an arbitrary combination, a line with multiple errors and an unchanged length passes with probability about 1/251, or 0.4% **[derived]** under that model. A printed note in the magazine tells the reader to retype a line rather than patch it when the code disagrees twice.

### 2.5 The whole-program check

Per-line codes cannot see a missing or swapped line. The proofreader also prints a program code over the sequence of line values C_1, ..., C_m:

    S1 = (sum_k C_k) mod 251,    S2 = (sum_k S1_k) mod 251

where S1_k is the running value of S1 after line k (a Fletcher-style pair). Dropping line k changes S1 unless C_k = 0, and swapping adjacent lines k and k+1 changes S2 by C_k - C_(k+1), which is nonzero whenever the two lines have different codes **[derived]**. The listing's last page prints the expected S1, S2 and the line count.

### 2.6 Bootstrapping the proofreader

`PROOF.BAS` cannot check itself before it works. So its own listing is short, has its codes printed beside every line like any other, and includes a known-answer self-test: it computes the code of the fixed sample line

    10 PRINT "SYSOP READY"

whose normalized form is `10 PRINT"SYSOP READY"` (length `n = 21`, `C = 244 = 0xF4`, `L = 5 = 0x5`, proof code `F45`), and prints `SELFTEST PASS` only if it matches `F45` along with a two-line Fletcher-251 check.

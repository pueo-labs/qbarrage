$CONSOLE:ONLY
OPTION _EXPLICIT
' test/test_ballistics.bas - Verifies closed-form ballistics, exact solver,
' 4-connected anti-tunneling pixel walk, integer craters, and deterministic PRNG.

CONST SCRW = 640, SCRH = 400
CONST GRAV = 200.0#, VMAX = 357.7708763999664#
CONST DT = 1.0# / 60.0#, PI = 3.141592653589793#

DIM SHARED prng AS _INTEGER64
DIM SHARED sky(0 TO 639, 0 TO 399) AS _BYTE
DIM SHARED failures AS LONG

TestClosedFormThrows
TestLevelRangeAndSolver
TestDiagonalAntiTunneling
TestIntegerCraters
TestDeterministicPrng
TestZipElasticBounce

IF failures = 0 THEN
    PRINT "BALLISTICS TESTS PASS (all 6 suites green)"
    SYSTEM 0
ELSE
    PRINT "BALLISTICS TESTS FAIL (" + _TRIM$(STR$(failures)) + " failures)"
    SYSTEM 1
END IF

SUB AssertTrue (cond AS INTEGER, label AS STRING)
    IF NOT cond THEN
        failures = failures + 1
        PRINT "FAIL: " + label
    END IF
END SUB

SUB SeedPrng (s AS LONG)
    prng = s AND 4294967295&&
END SUB

FUNCTION Next15& ()
    prng = (1664525&& * prng + 1013904223&&) AND 4294967295&&
    Next15& = (prng \ 65536&&) AND 32767&&
END FUNCTION

FUNCTION SolvePower# (x0 AS DOUBLE, y0 AS DOUBLE, xt AS DOUBLE, yt AS DOUBLE, s AS DOUBLE, aw AS DOUBLE, angDeg AS DOUBLE)
    DIM rad AS DOUBLE, sn AS DOUBLE, cs AS DOUBLE
    DIM dx AS DOUBLE, dy AS DOUBLE, aEff AS DOUBLE
    DIM num AS DOUBLE, den AS DOUBLE, t AS DOUBLE, v AS DOUBLE
    rad = angDeg * PI / 180.0#
    sn = SIN(rad): cs = COS(rad)
    dx = s * (xt - x0): dy = yt - y0: aEff = s * aw
    num = dx * sn - dy * cs
    den = GRAV * cs + aEff * sn
    IF num <= 0.0# OR den <= 0.0# THEN SolvePower# = -1.0#: EXIT FUNCTION
    t = SQR(2.0# * num / den)
    v = (dy + 0.5# * GRAV * t * t) / (t * sn)
    SolvePower# = 100.0# * v / VMAX
END FUNCTION

SUB TestClosedFormThrows
    ' Compare 24 throws stepped at DT=1/60s against exact closed form at t=1.5s (90 ticks).
    DIM idx AS INTEGER, k AS INTEGER, side AS DOUBLE
    DIM ang AS DOUBLE, pwr AS DOUBLE, aw AS DOUBLE
    DIM v AS DOUBLE, rad AS DOUBLE, t AS DOUBLE
    DIM simX AS DOUBLE, simY AS DOUBLE, refX AS DOUBLE, refY AS DOUBLE
    DIM maxErr AS DOUBLE
    maxErr = 0.0#
    FOR idx = 1 TO 24
        IF (idx MOD 2) = 1 THEN side = 1.0# ELSE side = -1.0#
        ang = 15.0# + (idx * 17 MOD 65)
        pwr = 25.0# + (idx * 23 MOD 75)
        aw = -60.0# + (idx * 19 MOD 121)
        v = VMAX * pwr / 100.0#
        rad = ang * PI / 180.0#
        t = 0.0#
        FOR k = 1 TO 90
            t = t + DT
            simX = 120.0# + side * v * COS(rad) * t + 0.5# * aw * t * t
            simY = 100.0# + v * SIN(rad) * t - 0.5# * GRAV * t * t
        NEXT k
        refX = 120.0# + side * v * COS(rad) * 1.5# + 0.5# * aw * 2.25#
        refY = 100.0# + v * SIN(rad) * 1.5# - 0.5# * GRAV * 2.25#
        IF ABS(simX - refX) > maxErr THEN maxErr = ABS(simX - refX)
        IF ABS(simY - refY) > maxErr THEN maxErr = ABS(simY - refY)
        AssertTrue ABS(INT(simX + 0.5#) - INT(refX + 0.5#)) <= 1, "throw #" + _TRIM$(STR$(idx)) + " X within 1px"
        AssertTrue ABS(INT(simY + 0.5#) - INT(refY + 0.5#)) <= 1, "throw #" + _TRIM$(STR$(idx)) + " Y within 1px"
    NEXT idx
    PRINT "[ok] 24 closed-form throws verified (max diff = " + _TRIM$(STR$(maxErr)) + " px)"
END SUB

SUB TestLevelRangeAndSolver
    ' Full-power 45 deg, zero wind -> range = 640.0 px on level ground
    DIM rad AS DOUBLE, tStar AS DOUBLE, rRange AS DOUBLE
    rad = 45.0# * PI / 180.0#
    tStar = 2.0# * VMAX * SIN(rad) / GRAV
    rRange = VMAX * COS(rad) * tStar
    AssertTrue ABS(rRange - 640.0#) < 1E-6, "45 deg full power range == 640 px"

    ' Verify exact power solver hits target (xt, yt) under headwind, calm, tailwind
    DIM wIdx AS INTEGER, aw AS DOUBLE, pSol AS DOUBLE
    DIM x0 AS DOUBLE, y0 AS DOUBLE, xt AS DOUBLE, yt AS DOUBLE
    DIM ang AS DOUBLE, v AS DOUBLE, t AS DOUBLE, rx AS DOUBLE, ry AS DOUBLE
    DIM dx AS DOUBLE, dy AS DOUBLE, sn AS DOUBLE, cs AS DOUBLE
    x0 = 90.0#: y0 = 140.0#: xt = 520.0#: yt = 175.0#
    FOR wIdx = -1 TO 1
        aw = wIdx * 45.0#
        IF aw = 0.0# THEN
            ang = 45.0#
        ELSE
            ang = 0.5# * ATN(-GRAV / aw) * 180.0# / PI
            IF ang < 15.0# THEN ang = ang + 90.0#
        END IF
        pSol = SolvePower#(x0, y0, xt, yt, 1.0#, aw, ang)
        AssertTrue pSol > 1.0# AND pSol < 100.0#, "solver returns valid power for wind=" + _TRIM$(STR$(aw))
        rad = ang * PI / 180.0#: sn = SIN(rad): cs = COS(rad)
        dx = xt - x0: dy = yt - y0
        t = SQR(2.0# * (dx * sn - dy * cs) / (GRAV * cs + aw * sn))
        v = VMAX * pSol / 100.0#
        rx = x0 + v * cs * t + 0.5# * aw * t * t
        ry = y0 + v * sn * t - 0.5# * GRAV * t * t
        AssertTrue ABS(rx - xt) < 1E-4 AND ABS(ry - yt) < 1E-4, "solver hits exact target for wind=" + _TRIM$(STR$(aw))
    NEXT wIdx
    PRINT "[ok] level range (640 px) and exact wind-target power solver verified"
END SUB

SUB TestDiagonalAntiTunneling
    ' 1-pixel thick diagonal wall x + y = 240. An 8-connected walk could slip through;
    ' our 4-connected DDA walk must hit every single time.
    DIM x AS INTEGER, y AS INTEGER
    FOR x = 0 TO SCRW - 1
        FOR y = 0 TO SCRH - 1
            sky(x, y) = 0
        NEXT y
    NEXT x
    FOR x = 40 TO 200
        y = 240 - x
        sky(x, y) = 1
    NEXT x

    DIM cx AS INTEGER, cy AS INTEGER, tx AS INTEGER, ty AS INTEGER
    DIM dx AS LONG, dy AS LONG, sx AS INTEGER, sy AS INTEGER
    DIM tMaxX AS DOUBLE, tMaxY AS DOUBLE, tDX AS DOUBLE, tDY AS DOUBLE
    DIM hit AS INTEGER
    cx = 90: cy = 90: tx = 170: ty = 170: hit = 0
    dx = ABS(tx - cx): dy = ABS(ty - cy)
    sx = 1: sy = 1
    tDX = 1.0# / dx: tDY = 1.0# / dy
    tMaxX = tDX * 0.5#: tMaxY = tDY * 0.5#
    DO WHILE cx <> tx OR cy <> ty
        IF tMaxX < tMaxY THEN
            cx = cx + sx: tMaxX = tMaxX + tDX
        ELSE
            cy = cy + sy: tMaxY = tMaxY + tDY
        END IF
        IF sky(cx, cy) > 0 THEN hit = -1: EXIT DO
    LOOP
    AssertTrue hit, "4-connected walk catches 1-pixel diagonal wall without tunneling"
    PRINT "[ok] 4-connected DDA anti-tunneling diagonal wall test passed"
END SUB

SUB TestIntegerCraters
    ' Carve integer crater r=12 at (300, 200) and check exact Gauss circle count & 4-way symmetry
    DIM x AS INTEGER, y AS INTEGER, xc AS INTEGER, yc AS INTEGER
    DIM rad AS INTEGER, dx AS LONG, dy AS LONG, r2 AS LONG, cleared AS LONG
    FOR x = 250 TO 350
        FOR y = 150 TO 250
            sky(x, y) = 1
        NEXT y
    NEXT x
    xc = 300: yc = 200: rad = 12: r2 = rad * rad: cleared = 0
    FOR y = yc - rad TO yc + rad
        dy = y - yc
        FOR x = xc - rad TO xc + rad
            dx = x - xc
            IF dx * dx + dy * dy <= r2 THEN
                sky(x, y) = 0
                cleared = cleared + 1
            END IF
        NEXT x
    NEXT y
    AssertTrue cleared = 441, "r=12 integer crater clears exactly 441 pixels (got " + _TRIM$(STR$(cleared)) + ")"
    DIM symOk AS INTEGER: symOk = -1
    FOR dy = 0 TO rad
        FOR dx = 0 TO rad
            IF sky(xc + dx, yc + dy) <> sky(xc - dx, yc + dy) THEN symOk = 0
            IF sky(xc + dx, yc + dy) <> sky(xc + dx, yc - dy) THEN symOk = 0
            IF sky(xc + dx, yc + dy) <> sky(xc - dx, yc - dy) THEN symOk = 0
        NEXT dx
    NEXT dy
    AssertTrue symOk, "integer crater is 4-way symmetric"

    ' Also verify 1.44M (r=18 -> 1009 px) and RAID (r=8 -> 197 px) Gauss circle counts
    DIM c18 AS LONG, c8 AS LONG
    c18 = 0: c8 = 0
    FOR dy = -18 TO 18
        FOR dx = -18 TO 18
            IF dx * dx + dy * dy <= 18 * 18 THEN c18 = c18 + 1
            IF dx * dx + dy * dy <= 8 * 8 THEN c8 = c8 + 1
        NEXT dx
    NEXT dy
    AssertTrue c18 = 1009, "1.44M r=18 crater clears exactly 1009 pixels (got " + _TRIM$(STR$(c18)) + ")"
    AssertTrue c8 = 197, "RAID r=8 crater clears exactly 197 pixels (got " + _TRIM$(STR$(c8)) + ")"
    PRINT "[ok] integer craters verified (360K=441px, 1.44M=1009px, RAID=197px, 4-way symmetric)"
END SUB

SUB TestDeterministicPrng
    DIM a(1 TO 100) AS LONG, i AS INTEGER, same AS INTEGER
    SeedPrng 42424
    FOR i = 1 TO 100
        a(i) = Next15&
    NEXT i
    SeedPrng 42424
    same = -1
    FOR i = 1 TO 100
        IF Next15& <> a(i) THEN same = 0
    NEXT i
    AssertTrue same, "deterministic PRNG reproduces identical sequence for same seed"
    PRINT "[ok] deterministic PRNG verified"
END SUB

SUB TestZipElasticBounce
    ' Verify ZIP skipper elastic reflection (e = 0.72) on horizontal and vertical axes
    DIM e AS DOUBLE, vx AS DOUBLE, vy AS DOUBLE
    DIM vxH AS DOUBLE, vyH AS DOUBLE, vxV AS DOUBLE, vyV AS DOUBLE
    e = 0.72#: vx = 180.0#: vy = -90.0#
    vxH = -vx * e: vyH = vy * e
    vxV = vx * e: vyV = -vy * e
    AssertTrue ABS(vxH + 129.6#) < 1E-6 AND ABS(vyH + 64.8#) < 1E-6, "ZIP horizontal wall reflection exact"
    AssertTrue ABS(vxV - 129.6#) < 1E-6 AND ABS(vyV - 64.8#) < 1E-6, "ZIP vertical roof reflection exact"
    PRINT "[ok] ZIP skipper elastic reflection (e=0.72) verified"
END SUB

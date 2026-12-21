$CONSOLE:ONLY
OPTION _EXPLICIT
' test/test_collision.bas - Compares the game's rounded center-chord walk with
' the continuous quadratic path (docs/math.md 1.3).
'
' Cell (i, j) is the unit square centered on integer pixel (i, j). The
' continuous path visits a cell only when it spends time in the open interior:
' touching an edge or a corner does not count. Crossing times are the exact
' roots of x(t) = i + 1/2 and y(t) = j + 1/2.

CONST SCRW = 640, SCRH = 400
CONST GRAV = 200.0#, VMAX = 357.7708763999664#
CONST DT = 1.0# / 60.0#, PI = 3.141592653589793#
CONST CRATER_R = 12, MAXCELL = 64
CONST TIE = 1D-12 ' seconds: shorter visits are corner ties

DIM SHARED failures AS LONG, prng AS _INTEGER64
DIM SHARED sky(0 TO 639, 0 TO 399) AS _BYTE
DIM SHARED pX(1 TO 2) AS INTEGER, pY(1 TO 2) AS INTEGER
' Cells visited in one tick, in order, by each rule
DIM SHARED wN AS INTEGER, wX(1 TO MAXCELL) AS INTEGER, wY(1 TO MAXCELL) AS INTEGER
DIM SHARED cN AS INTEGER, cX(1 TO MAXCELL) AS INTEGER, cY(1 TO MAXCELL) AS INTEGER
DIM SHARED cT(1 TO MAXCELL) AS DOUBLE, cDwell(1 TO MAXCELL) AS DOUBLE

TestNarrowWallWitness
TestCornerTie
TestMirroredTravel
TestReachableThrows
TestWallsCannotBeCrossed
TestOutcomesOnCrateredSkylines

IF failures = 0 THEN
    PRINT "COLLISION TESTS PASS (all 6 suites green)"
    SYSTEM 0
ELSE
    PRINT "COLLISION TESTS FAIL (" + N$(failures) + " failures)"
    SYSTEM 1
END IF

FUNCTION N$ (v AS DOUBLE)
    N$ = _TRIM$(STR$(v))
END FUNCTION

SUB AssertTrue (cond AS INTEGER, label AS STRING)
    IF NOT cond THEN
        failures = failures + 1
        PRINT "FAIL: " + label
    END IF
END SUB

FUNCTION Next15& ()
    prng = (1664525&& * prng + 1013904223&&) AND 4294967295&&
    Next15& = (prng \ 65536&&) AND 32767&&
END FUNCTION

FUNCTION RandRange% (lo AS INTEGER, hi AS INTEGER)
    RandRange% = lo + (Next15& MOD (hi - lo + 1))
END FUNCTION

' --- THE GAME'S RULE: same walk as QBARRAGE.BAS WalkChord4 and NETPLAY.BAS ---

SUB WalkRounded (x0 AS INTEGER, y0 AS INTEGER, tx AS INTEGER, ty AS INTEGER)
    DIM cxp AS INTEGER, cyp AS INTEGER, dx AS LONG, dy AS LONG
    DIM sx AS INTEGER, sy AS INTEGER
    DIM tMaxX AS DOUBLE, tMaxY AS DOUBLE, tDX AS DOUBLE, tDY AS DOUBLE
    wN = 0
    cxp = x0: cyp = y0
    dx = ABS(tx - cxp): dy = ABS(ty - cyp)
    IF tx > cxp THEN sx = 1 ELSE sx = -1
    IF ty > cyp THEN sy = 1 ELSE sy = -1
    IF dx = 0 THEN tDX = 1E9 ELSE tDX = 1.0# / dx
    IF dy = 0 THEN tDY = 1E9 ELSE tDY = 1.0# / dy
    tMaxX = tDX * 0.5#: tMaxY = tDY * 0.5#
    DO WHILE cxp <> tx OR cyp <> ty
        IF tMaxX < tMaxY THEN
            cxp = cxp + sx: tMaxX = tMaxX + tDX
        ELSE
            cyp = cyp + sy: tMaxY = tMaxY + tDY
        END IF
        wN = wN + 1: wX(wN) = cxp: wY(wN) = cyp
    LOOP
END SUB

' --- THE CONTINUOUS PATH: cells with interior dwell over [t0, t1] ---

SUB AddRoots (p0 AS DOUBLE, v AS DOUBLE, a AS DOUBLE, t0 AS DOUBLE, t1 AS DOUBLE, cut() AS DOUBLE, cutN AS INTEGER)
    ' Appends every t in (t0, t1) where p0 + v t + a t^2 / 2 is a cell edge.
    DIM lo AS DOUBLE, hi AS DOUBLE, p AS DOUBLE, tv AS DOUBLE
    DIM k AS LONG, disc AS DOUBLE, q AS DOUBLE, r AS DOUBLE, i AS INTEGER
    lo = p0 + v * t0 + 0.5# * a * t0 * t0
    hi = p0 + v * t1 + 0.5# * a * t1 * t1
    IF lo > hi THEN SWAP lo, hi
    IF a <> 0.0# THEN
        tv = -v / a ' the turning point can reach past both ends
        IF tv > t0 AND tv < t1 THEN
            p = p0 + v * tv + 0.5# * a * tv * tv
            IF p < lo THEN lo = p
            IF p > hi THEN hi = p
        END IF
    END IF
    FOR k = INT(lo - 0.5#) TO INT(hi + 0.5#)
        p = p0 - (k + 0.5#)
        IF a = 0.0# THEN
            IF v <> 0.0# THEN
                r = -p / v
                IF r > t0 AND r < t1 THEN cutN = cutN + 1: cut(cutN) = r
            END IF
        ELSE
            disc = v * v - 2.0# * a * p
            IF disc >= 0.0# THEN
                ' Citardauq form: no cancellation between v and the root
                IF v >= 0.0# THEN q = -(v + SQR(disc)) ELSE q = -(v - SQR(disc))
                FOR i = 1 TO 2
                    r = -1.0#
                    IF i = 1 THEN r = q / a
                    IF i = 2 AND q <> 0.0# THEN r = 2.0# * p / q
                    IF r > t0 AND r < t1 THEN cutN = cutN + 1: cut(cutN) = r
                NEXT i
            END IF
        END IF
    NEXT k
END SUB

SUB WalkContinuous (x0 AS DOUBLE, y0 AS DOUBLE, vx AS DOUBLE, vy AS DOUBLE, ax AS DOUBLE, ay AS DOUBLE, t0 AS DOUBLE, t1 AS DOUBLE)
    DIM cut(0 TO 130) AS DOUBLE, cutN AS INTEGER, i AS INTEGER, j AS INTEGER
    DIM key1 AS DOUBLE, tm AS DOUBLE, gx AS INTEGER, gy AS INTEGER
    cutN = 0
    AddRoots x0, vx, ax, t0, t1, cut(), cutN
    AddRoots y0, vy, ay, t0, t1, cut(), cutN
    cut(0) = t0
    FOR i = 2 TO cutN
        key1 = cut(i): j = i - 1
        DO WHILE j >= 1
            IF cut(j) <= key1 THEN EXIT DO
            cut(j + 1) = cut(j): j = j - 1
        LOOP
        cut(j + 1) = key1
    NEXT i
    cutN = cutN + 1: cut(cutN) = t1
    cN = 0
    FOR i = 1 TO cutN
        IF cut(i) - cut(i - 1) > TIE THEN
            tm = 0.5# * (cut(i) + cut(i - 1))
            gx = INT(x0 + vx * tm + 0.5# * ax * tm * tm + 0.5#)
            gy = INT(y0 + vy * tm + 0.5# * ay * tm * tm + 0.5#)
            cN = cN + 1: cX(cN) = gx: cY(cN) = gy
            cT(cN) = cut(i - 1): cDwell(cN) = cut(i) - cut(i - 1)
        END IF
    NEXT i
END SUB

FUNCTION Walked% (x AS INTEGER, y AS INTEGER, reach AS INTEGER)
    ' True if the rounded walk visited a cell within reach of (x, y).
    DIM i AS INTEGER
    FOR i = 1 TO wN
        IF ABS(wX(i) - x) <= reach AND ABS(wY(i) - y) <= reach THEN Walked% = -1: EXIT FUNCTION
    NEXT i
    Walked% = 0
END FUNCTION

SUB TestNarrowWallWitness
    ' x = 60 t, y = -(175/3) t - 100 t^2 (y up) for one tick, (0,0) to (1,-1).
    ' At half the tick x is exactly 1/2 while y is still above -1/2.
    WalkRounded 0, 0, 1, -1
    WalkContinuous 0.0#, 0.0#, 60.0#, -175.0# / 3.0#, 0.0#, -GRAV, 0.0#, DT
    AssertTrue wN = 2 AND wX(1) = 0 AND wY(1) = -1, "rounded walk goes y first through (0,-1)"
    AssertTrue cN = 3, "continuous path visits three cells"
    AssertTrue cX(2) = 1 AND cY(2) = 0, "continuous path crosses the interior of (1,0)"
    AssertTrue NOT Walked%(1, 0, 0), "rounded walk misses (1,0)"
    PRINT "[ok] narrow-wall witness: the arc enters cell (1,0) at t=" + N$(cT(2)) + " s for " + N$(INT(cDwell(2) * 1E8) / 100) + " us; the walk does not test it"
END SUB

SUB TestCornerTie
    ' Straight diagonal through exact corners: touch only, no interior dwell.
    DIM i AS INTEGER, diag AS INTEGER
    WalkContinuous 0.0#, 0.0#, 180.0#, 180.0#, 0.0#, 0.0#, 0.0#, DT
    diag = -1
    FOR i = 1 TO cN
        IF cX(i) <> i - 1 OR cY(i) <> i - 1 THEN diag = 0
    NEXT i
    AssertTrue cN = 4 AND diag, "corner ties add no interior cell"
    WalkRounded 0, 0, 3, 3
    AssertTrue wN = 6 AND wX(1) = 0 AND wY(1) = 1, "walk resolves a corner tie y first, 4-connected"
    PRINT "[ok] exact corner tie: touch is not a visit; the walk tests the y-side cell as well"
END SUB

SUB TestMirroredTravel
    ' The walk must be the exact mirror image for the right-hand player.
    DIM tx AS INTEGER, ty AS INTEGER, i AS INTEGER, same AS INTEGER, k AS INTEGER
    DIM mx(1 TO MAXCELL) AS INTEGER, my(1 TO MAXCELL) AS INTEGER, mN AS INTEGER
    same = -1
    FOR tx = 0 TO 12
        FOR ty = -14 TO 14
            WalkRounded 0, 0, tx, ty
            mN = wN
            FOR i = 1 TO wN: mx(i) = wX(i): my(i) = wY(i): NEXT i
            WalkRounded 0, 0, -tx, ty
            IF wN <> mN THEN same = 0
            FOR i = 1 TO wN
                IF wX(i) <> -mx(i) OR wY(i) <> my(i) THEN same = 0
            NEXT i
            k = k + 1
        NEXT ty
    NEXT tx
    AssertTrue same, "leftward walk mirrors rightward walk"
    PRINT "[ok] mirrored travel: " + N$(k) + " chords walk the same cells in both directions"
END SUB

SUB TestReachableThrows
    ' Every tick of a grid of legal throws, from a real launch point.
    DIM side AS INTEGER, ang AS INTEGER, pwr AS INTEGER, wnd AS INTEGER
    DIM s AS DOUBLE, x0 AS DOUBLE, y0 AS DOUBLE, vx AS DOUBLE, vy AS DOUBLE, rad AS DOUBLE
    DIM t AS DOUBLE, k AS LONG, px0 AS INTEGER, py0 AS INTEGER, tx AS INTEGER, ty AS INTEGER
    DIM i AS INTEGER, cells AS LONG, missed AS LONG, apexMiss AS LONG, far AS LONG, throws AS LONG
    DIM nx AS DOUBLE, ny AS DOUBLE, worst AS DOUBLE
    DIM firstK AS LONG, firstS AS STRING, tNew AS DOUBLE
    firstK = 1000000
    FOR side = 1 TO 2
        IF side = 1 THEN s = 1.0#: x0 = 88.0# ELSE s = -1.0#: x0 = 552.0#
        y0 = 164.0#
        FOR ang = 1 TO 89 STEP 4
            rad = ang * PI / 180.0#
            FOR pwr = 5 TO 100 STEP 5
                vx = s * VMAX * pwr / 100.0# * COS(rad)
                vy = VMAX * pwr / 100.0# * SIN(rad)
                FOR wnd = -60 TO 60 STEP 30
                    throws = throws + 1
                    px0 = INT(x0 + 0.5#): py0 = INT(y0 + 0.5#): t = 0.0#
                    FOR k = 1 TO 900
                        tNew = k * DT
                        nx = x0 + vx * tNew + 0.5# * wnd * tNew * tNew
                        ny = y0 + vy * tNew - 0.5# * GRAV * tNew * tNew
                        tx = INT(nx + 0.5#): ty = INT(ny + 0.5#)
                        WalkRounded px0, py0, tx, ty
                        wN = wN + 1: wX(wN) = px0: wY(wN) = py0
                        WalkContinuous x0, y0, vx, vy, wnd, -GRAV, t, tNew
                        FOR i = 1 TO cN
                            cells = cells + 1
                            IF NOT Walked%(cX(i), cY(i), 0) THEN
                                missed = missed + 1
                                IF cDwell(i) > worst THEN worst = cDwell(i)
                                IF ABS(vy - GRAV * t) <= GRAV * DT THEN apexMiss = apexMiss + 1
                                IF NOT Walked%(cX(i), cY(i), 1) THEN far = far + 1
                                IF k < firstK THEN
                                    firstK = k
                                    firstS = "side " + N$(side) + " angle " + N$(ang) + " power " + N$(pwr) + " wind " + N$(wnd) + " tick " + N$(k) + ": cell (" + N$(cX(i)) + "," + N$(cY(i)) + ") at t=" + N$(cT(i)) + " s for " + N$(INT(cDwell(i) * 1E6)) + " us"
                                END IF
                            END IF
                        NEXT i
                        px0 = tx: py0 = ty: t = tNew
                        IF nx < 0 OR nx >= SCRW OR ny < 0 THEN EXIT FOR
                    NEXT k
                NEXT wnd
            NEXT pwr
        NEXT ang
    NEXT side
    AssertTrue missed > 0, "reachable throws include cells the walk does not test"
    AssertTrue far = 0, "every missed cell touches a walked cell (got " + N$(far) + " farther)"
    PRINT "[ok] " + N$(throws) + " throws, " + N$(cells) + " interior cells: walk skips " + N$(INT(missed * 10000# / cells) / 100) + "%, every one next to a walked cell; " + N$(apexMiss) + " within a tick of the apex"
    PRINT "     longest skipped visit " + N$(INT(worst * 1E5) / 100) + " ms; earliest: " + firstS
END SUB

SUB TestWallsCannotBeCrossed
    ' One-pixel walls that separate the start from the end always stop the walk,
    ' at every slope and offset, including walls joined only at corners.
    DIM kind AS INTEGER, tx AS INTEGER, ty AS INTEGER, wallAt AS INTEGER, i AS INTEGER
    DIM hit AS INTEGER, leaks AS LONG, tried AS LONG, a AS LONG, b AS LONG
    FOR kind = 1 TO 4
        FOR tx = -9 TO 9
            FOR ty = -9 TO 9
                FOR wallAt = 1 TO 8
                    a = WallSide&(kind, 0, 0, wallAt): b = WallSide&(kind, tx, ty, wallAt)
                    IF a < 0 AND b > 0 THEN
                        tried = tried + 1: hit = 0
                        WalkRounded 0, 0, tx, ty
                        FOR i = 1 TO wN
                            IF WallSide&(kind, wX(i), wY(i), wallAt) = 0 THEN hit = -1
                        NEXT i
                        IF NOT hit THEN leaks = leaks + 1
                    END IF
                NEXT wallAt
            NEXT ty
        NEXT tx
    NEXT kind
    AssertTrue tried > 2000 AND leaks = 0, "no chord crosses a one-pixel wall (" + N$(leaks) + " leaks)"
    PRINT "[ok] " + N$(tried) + " chords against vertical, horizontal and both diagonal one-pixel walls: 0 leaks"
END SUB

FUNCTION WallSide& (kind AS INTEGER, x AS INTEGER, y AS INTEGER, wallAt AS INTEGER)
    ' Zero on the wall, negative before it, positive behind it.
    SELECT CASE kind
        CASE 1: WallSide& = x - wallAt
        CASE 2: WallSide& = y - wallAt
        CASE 3: WallSide& = x + y - wallAt
        CASE 4: WallSide& = x - y - wallAt
    END SELECT
END FUNCTION

SUB BuildSkyline
    DIM bx AS INTEGER, bw AS INTEGER, bh AS INTEGER, x AS INTEGER, y AS INTEGER, cnt AS INTEGER
    DIM ex(1 TO 16) AS INTEGER, ew(1 TO 16) AS INTEGER, eh(1 TO 16) AS INTEGER
    bx = 0: cnt = 0
    DO WHILE bx < SCRW
        bw = RandRange%(44, 68)
        IF SCRW - (bx + bw) < 36 THEN bw = SCRW - bx
        bh = RandRange%(85, 225)
        cnt = cnt + 1: ex(cnt) = bx: ew(cnt) = bw: eh(cnt) = bh
        FOR x = bx TO bx + bw - 1
            FOR y = 0 TO SCRH - 1
                IF y < bh THEN sky(x, y) = 1 ELSE sky(x, y) = 0
            NEXT y
        NEXT x
        bx = bx + bw
    LOOP
    pX(1) = ex(2) + ew(2) \ 2: pY(1) = eh(2)
    pX(2) = ex(cnt - 1) + ew(cnt - 1) \ 2: pY(2) = eh(cnt - 1)
END SUB

SUB Carve (xc AS INTEGER, yc AS INTEGER)
    DIM x AS INTEGER, y AS INTEGER
    FOR y = yc - CRATER_R TO yc + CRATER_R
        FOR x = xc - CRATER_R TO xc + CRATER_R
            IF x >= 0 AND x < SCRW AND y >= 0 AND y < SCRH THEN
                IF (x - xc) * (x - xc) + (y - yc) * (y - yc) <= CRATER_R * CRATER_R THEN sky(x, y) = 0
            END IF
        NEXT x
    NEXT y
END SUB

FUNCTION Outcome% (x AS INTEGER, y AS INTEGER)
    ' 0 = keep flying, 1 or 2 = player down, 3 = wallAt screen, 4 = skyline
    DIM q AS INTEGER, solid AS INTEGER
    IF x < 0 OR x >= SCRW OR y < 0 THEN Outcome% = 3: EXIT FUNCTION
    IF y >= SCRH THEN Outcome% = 0: EXIT FUNCTION
    FOR q = 1 TO 2
        IF ABS(x - pX(q)) <= 6 AND y >= pY(q) AND y <= pY(q) + 16 THEN Outcome% = q: EXIT FUNCTION
    NEXT q
    solid = sky(x, y)
    IF solid = 0 THEN Outcome% = 0: EXIT FUNCTION
    FOR q = 1 TO 2
        IF (pX(q) - x) * (pX(q) - x) + (pY(q) + 8 - y) * (pY(q) + 8 - y) <= (CRATER_R + 4) * (CRATER_R + 4) THEN Outcome% = q: EXIT FUNCTION
    NEXT q
    Outcome% = 4
END FUNCTION

SUB TestOutcomesOnCrateredSkylines
    ' Fire the same throw under both rules at the same damaged skyline.
    DIM rnd1 AS INTEGER, shot AS INTEGER, side AS INTEGER, ang AS INTEGER, pwr AS INTEGER, wnd AS INTEGER
    DIM s AS DOUBLE, x0 AS DOUBLE, y0 AS DOUBLE, vx AS DOUBLE, vy AS DOUBLE, t AS DOUBLE, tNew AS DOUBLE
    DIM k AS LONG, i AS INTEGER, px0 AS INTEGER, py0 AS INTEGER, tx AS INTEGER, ty AS INTEGER
    DIM ro AS INTEGER, co AS INTEGER, rx AS INTEGER, ry AS INTEGER, qx AS INTEGER, qy AS INTEGER
    DIM shots AS LONG, samePix AS LONG, near1 AS LONG, flips AS LONG, d AS INTEGER, worst AS INTEGER
    prng = 42424
    FOR rnd1 = 1 TO 60
        BuildSkyline
        wnd = RandRange%(-60, 60)
        FOR shot = 1 TO 80
            side = 1 + (shot MOD 2)
            IF side = 1 THEN s = 1.0# ELSE s = -1.0#
            ang = RandRange%(20, 80): pwr = RandRange%(30, 100)
            x0 = pX(side) + s * 8.0#: y0 = pY(side) + 14.0#
            vx = s * VMAX * pwr / 100.0# * COS(ang * PI / 180.0#)
            vy = VMAX * pwr / 100.0# * SIN(ang * PI / 180.0#)
            px0 = INT(x0 + 0.5#): py0 = INT(y0 + 0.5#)
            ro = 0: co = 0: t = 0.0#
            FOR k = 1 TO 900
                tNew = k * DT
                tx = INT(x0 + vx * tNew + 0.5# * wnd * tNew * tNew + 0.5#)
                ty = INT(y0 + vy * tNew - 0.5# * GRAV * tNew * tNew + 0.5#)
                IF ro = 0 THEN
                    WalkRounded px0, py0, tx, ty
                    FOR i = 1 TO wN
                        ro = Outcome%(wX(i), wY(i))
                        IF ro > 0 THEN rx = wX(i): ry = wY(i): EXIT FOR
                    NEXT i
                END IF
                IF co = 0 THEN
                    WalkContinuous x0, y0, vx, vy, wnd, -GRAV, t, tNew
                    FOR i = 1 TO cN
                        co = Outcome%(cX(i), cY(i))
                        IF co > 0 THEN qx = cX(i): qy = cY(i): EXIT FOR
                    NEXT i
                END IF
                IF ro > 0 AND co > 0 THEN EXIT FOR
                px0 = tx: py0 = ty: t = tNew
            NEXT k
            shots = shots + 1
            d = ABS(rx - qx): IF ABS(ry - qy) > d THEN d = ABS(ry - qy)
            IF d = 0 THEN samePix = samePix + 1
            IF d <= 1 THEN near1 = near1 + 1
            IF d > worst THEN worst = d
            IF ro <> co THEN flips = flips + 1
            IF ro = 4 THEN Carve rx, ry
        NEXT shot
    NEXT rnd1
    AssertTrue flips * 200 <= shots, "at most 0.5% of throws change outcome (got " + N$(flips) + ")"
    PRINT "[ok] " + N$(shots) + " throws at damaged skylines: same impact pixel " + N$(INT(samePix * 1000# / shots) / 10) + "%, within 1 px " + N$(INT(near1 * 1000# / shots) / 10) + "%, farthest " + N$(worst) + " px, different outcome " + N$(flips)
END SUB

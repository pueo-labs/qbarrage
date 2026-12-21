$CONSOLE:ONLY
OPTION _EXPLICIT
' test/test_ai.bas - Simulates 60 full rounds between a scripted player and
' the built-in 2400 BAUD opponent, verifying balanced wins and error decay.

CONST SCRW = 640, SCRH = 400
CONST GRAV = 200.0#, VMAX = 357.7708763999664#
CONST DT = 1.0# / 60.0#, PI = 3.141592653589793#
CONST MAXWIND = 60, CRATER_R = 12

DIM SHARED prng AS _INTEGER64
DIM SHARED sky(0 TO 639, 0 TO 399) AS _BYTE
DIM SHARED pX(1 TO 2) AS INTEGER, pY(1 TO 2) AS INTEGER
DIM SHARED wind AS INTEGER

SeedPrng 202612

DIM roundIdx AS INTEGER, p1Wins AS INTEGER, p2Wins AS INTEGER
DIM turnIdx AS INTEGER, curP AS INTEGER, aiTurn AS INTEGER, p1Turn AS INTEGER
DIM ang AS INTEGER, pwr AS INTEGER, hitP AS INTEGER
DIM missT1Sum AS DOUBLE, missT1Cnt AS LONG
DIM missT3Sum AS DOUBLE, missT3Cnt AS LONG
DIM lastMiss AS DOUBLE

FOR roundIdx = 1 TO 60
    BuildSkyline
    wind = RandRange%(-MAXWIND, MAXWIND)
    curP = ((roundIdx - 1) MOD 2) + 1
    aiTurn = 0: p1Turn = 0: hitP = 0

    FOR turnIdx = 1 TO 30
        IF curP = 1 THEN
            ComputeScriptedP1 p1Turn, ang, pwr
            p1Turn = p1Turn + 1
            hitP = SimThrow%(1, ang, pwr, lastMiss)
        ELSE
            ComputeAi2400 aiTurn, ang, pwr
            hitP = SimThrow%(2, ang, pwr, lastMiss)
            IF aiTurn = 0 THEN missT1Sum = missT1Sum + lastMiss: missT1Cnt = missT1Cnt + 1
            IF aiTurn = 2 THEN missT3Sum = missT3Sum + lastMiss: missT3Cnt = missT3Cnt + 1
            aiTurn = aiTurn + 1
        END IF

        IF hitP = 1 THEN p2Wins = p2Wins + 1: EXIT FOR
        IF hitP = 2 THEN p1Wins = p1Wins + 1: EXIT FOR
        curP = 3 - curP
    NEXT turnIdx
NEXT roundIdx

DIM avgT1 AS DOUBLE, avgT3 AS DOUBLE
IF missT1Cnt > 0 THEN avgT1 = missT1Sum / missT1Cnt ELSE avgT1 = 0
IF missT3Cnt > 0 THEN avgT3 = missT3Sum / missT3Cnt ELSE avgT3 = 0

PRINT "AI 60-ROUND DUEL: P1 wins=" + _TRIM$(STR$(p1Wins)) + " AI wins=" + _TRIM$(STR$(p2Wins))
PRINT "AI avg miss dist: turn1=" + _TRIM$(STR$(INT(avgT1))) + "px  turn3=" + _TRIM$(STR$(INT(avgT3))) + "px"

IF p1Wins >= 5 AND p2Wins >= 5 AND p1Wins + p2Wins >= 58 AND (missT3Cnt = 0 OR avgT3 < avgT1) THEN
    PRINT "AI TESTS PASS (balanced outcomes, rounds that end, shrinking wind error)"
    SYSTEM 0
ELSE
    PRINT "AI TESTS FAIL"
    SYSTEM 1
END IF

SUB SeedPrng (s AS LONG)
    prng = s AND 4294967295&&
END SUB

FUNCTION Next15& ()
    prng = (1664525&& * prng + 1013904223&&) AND 4294967295&&
    Next15& = (prng \ 65536&&) AND 32767&&
END FUNCTION

FUNCTION RandRange% (lo AS INTEGER, hi AS INTEGER)
    RandRange% = lo + (Next15& MOD (hi - lo + 1))
END FUNCTION

SUB BuildSkyline
    DIM x AS INTEGER, y AS INTEGER, bx AS INTEGER, bw AS INTEGER, bh AS INTEGER
    DIM bCount AS INTEGER, bX(1 TO 14) AS INTEGER, bW(1 TO 14) AS INTEGER, bH(1 TO 14) AS INTEGER
    FOR x = 0 TO SCRW - 1
        FOR y = 0 TO SCRH - 1
            sky(x, y) = 0
        NEXT y
    NEXT x
    bCount = 0: bx = 0
    DO WHILE bx < SCRW AND bCount < 14
        bw = RandRange%(44, 68)
        IF bx + bw > SCRW THEN bw = SCRW - bx
        IF SCRW - (bx + bw) < 36 THEN bw = SCRW - bx
        bh = RandRange%(85, 225)
        bCount = bCount + 1
        bX(bCount) = bx: bW(bCount) = bw: bH(bCount) = bh
        FOR x = bx TO bx + bw - 1
            FOR y = 0 TO bh - 1
                sky(x, y) = 1
            NEXT y
        NEXT x
        bx = bx + bw
    LOOP
    pX(1) = bX(2) + bW(2) \ 2: pY(1) = bH(2)
    pX(2) = bX(bCount - 1) + bW(bCount - 1) \ 2: pY(2) = bH(bCount - 1)
END SUB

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

FUNCTION ArcClearsSky% (x0 AS DOUBLE, y0 AS DOUBLE, s AS DOUBLE, aw AS DOUBLE, angDeg AS DOUBLE, pwr AS DOUBLE, xt AS DOUBLE)
    DIM t AS DOUBLE, v AS DOUBLE, rad AS DOUBLE, x AS DOUBLE, y AS DOUBLE
    DIM ix AS INTEGER, iy AS INTEGER
    v = VMAX * pwr / 100.0#: rad = angDeg * PI / 180.0#
    t = DT
    DO WHILE t < 6.0#
        x = x0 + s * v * COS(rad) * t + 0.5# * aw * t * t
        y = y0 + v * SIN(rad) * t - 0.5# * GRAV * t * t
        ix = INT(x + 0.5#): iy = INT(y + 0.5#)
        IF ABS(x - xt) < 12.0# THEN ArcClearsSky% = -1: EXIT FUNCTION
        IF ix < 0 OR ix >= SCRW OR iy < 0 THEN ArcClearsSky% = 0: EXIT FUNCTION
        IF iy < SCRH THEN
            IF sky(ix, iy) > 0 THEN ArcClearsSky% = 0: EXIT FUNCTION
        END IF
        t = t + DT * 2.0#
    LOOP
    ArcClearsSky% = 0
END FUNCTION

SUB ComputeScriptedP1 (turnNo AS INTEGER, outA AS INTEGER, outP AS INTEGER)
    ' Scripted rival player aiming from left to right with moderate skill
    DIM tryA AS DOUBLE, tryP AS DOUBLE, bestA AS DOUBLE, bestP AS DOUBLE
    DIM x0 AS DOUBLE, y0 AS DOUBLE, xt AS DOUBLE, yt AS DOUBLE, aOff AS INTEGER
    x0 = pX(1) + 8.0#: y0 = pY(1) + 14.0#
    xt = pX(2): yt = pY(2) + 8.0#
    bestA = 55.0#: bestP = 65.0#
    FOR aOff = 45 TO 77 STEP 4
        tryA = aOff
        tryP = SolvePower#(x0, y0, xt, yt, 1.0#, wind, tryA)
        IF tryP >= 10.0# AND tryP <= 100.0# THEN
            IF ArcClearsSky%(x0, y0, 1.0#, wind, tryA, tryP, xt) THEN
                bestA = tryA: bestP = tryP: EXIT FOR
            END IF
        END IF
    NEXT aOff
    DIM sc AS DOUBLE: sc = 0.72# ^ turnNo
    outA = INT(bestA + ((Next15& / 16383.5#) - 1.0#) * 6.5# * sc + 0.5#)
    outP = INT(bestP + ((Next15& / 16383.5#) - 1.0#) * 8.5# * sc + 0.5#)
    IF outA < 5 THEN outA = 5
    IF outA > 88 THEN outA = 88
    IF outP < 8 THEN outP = 8
    IF outP > 100 THEN outP = 100
END SUB

SUB ComputeAi2400 (turnNo AS INTEGER, outA AS INTEGER, outP AS INTEGER)
    DIM optA AS DOUBLE, bestA AS DOUBLE, bestP AS DOUBLE, tryA AS DOUBLE, tryP AS DOUBLE
    DIM x0 AS DOUBLE, y0 AS DOUBLE, xt AS DOUBLE, yt AS DOUBLE, aOff AS INTEGER
    DIM found AS INTEGER
    x0 = pX(2) - 8.0#: y0 = pY(2) + 14.0#
    xt = pX(1): yt = pY(1) + 8.0#
    IF wind = 0 THEN
        optA = 45.0#
    ELSE
        optA = 0.5# * ATN(-GRAV / (-1.0# * wind)) * 180.0# / PI
        IF optA < 15.0# THEN optA = optA + 90.0#
        IF optA > 75.0# THEN optA = 75.0#
    END IF
    bestA = optA: bestP = 55.0#
    FOR aOff = 0 TO 36 STEP 4
        tryA = optA + aOff
        IF tryA >= 20.0# AND tryA <= 82.0# THEN
            tryP = SolvePower#(x0, y0, xt, yt, -1.0#, wind, tryA)
            IF tryP >= 10.0# AND tryP <= 100.0# THEN
                IF ArcClearsSky%(x0, y0, -1.0#, wind, tryA, tryP, xt) THEN
                    bestA = tryA: bestP = tryP: found = -1: EXIT FOR
                END IF
            END IF
        END IF
    NEXT aOff
    IF NOT found THEN
        FOR aOff = 1 TO 12
            bestA = RandRange%(30, 82)
            bestP = SolvePower#(x0, y0, xt, yt, -1.0#, wind, bestA)
            IF bestP >= 10.0# AND bestP <= 100.0# THEN EXIT FOR
            bestP = 100.0#
        NEXT aOff
    END IF
    DIM sc AS DOUBLE: sc = 0.65# ^ turnNo
    outA = INT(bestA + ((Next15& / 16383.5#) - 1.0#) * 6.0# * sc + 0.5#)
    outP = INT(bestP + ((Next15& / 16383.5#) - 1.0#) * 8.0# * sc + 0.5#)
    IF outA < 5 THEN outA = 5
    IF outA > 88 THEN outA = 88
    IF outP < 8 THEN outP = 8
    IF outP > 100 THEN outP = 100
END SUB

SUB CarveCrater (xc AS INTEGER, yc AS INTEGER)
    DIM x AS INTEGER, y AS INTEGER, dx AS LONG, dy AS LONG, r2 AS LONG
    r2 = CRATER_R * CRATER_R
    FOR y = yc - CRATER_R TO yc + CRATER_R
        IF y >= 0 AND y < SCRH THEN
            dy = y - yc
            FOR x = xc - CRATER_R TO xc + CRATER_R
                IF x >= 0 AND x < SCRW THEN
                    dx = x - xc
                    IF dx * dx + dy * dy <= r2 THEN sky(x, y) = 0
                END IF
            NEXT x
        END IF
    NEXT y
END SUB

FUNCTION SimThrow% (p AS INTEGER, ang AS INTEGER, pwr AS INTEGER, minMiss AS DOUBLE)
    DIM s AS DOUBLE, x0 AS DOUBLE, y0 AS DOUBLE, v AS DOUBLE, rad AS DOUBLE
    DIM t AS DOUBLE, nx AS DOUBLE, ny AS DOUBLE
    DIM cx AS INTEGER, cy AS INTEGER, tx AS INTEGER, ty AS INTEGER
    DIM dx AS LONG, dy AS LONG, sx AS INTEGER, sy AS INTEGER
    DIM tMaxX AS DOUBLE, tMaxY AS DOUBLE, tDX AS DOUBLE, tDY AS DOUBLE
    DIM opp AS INTEGER, d AS DOUBLE, q AS INTEGER
    opp = 3 - p: minMiss = 9999.0#
    IF p = 1 THEN s = 1.0# ELSE s = -1.0#
    x0 = pX(p) + s * 8.0#: y0 = pY(p) + 14.0#
    v = VMAX * pwr / 100.0#: rad = ang * PI / 180.0#
    cx = INT(x0 + 0.5#): cy = INT(y0 + 0.5#)
    t = 0.0#
    DO WHILE t < 12.0#
        t = t + DT
        nx = x0 + s * v * COS(rad) * t + 0.5# * wind * t * t
        ny = y0 + v * SIN(rad) * t - 0.5# * GRAV * t * t
        tx = INT(nx + 0.5#): ty = INT(ny + 0.5#)
        dx = ABS(tx - cx): dy = ABS(ty - cy)
        IF tx > cx THEN sx = 1 ELSE sx = -1
        IF ty > cy THEN sy = 1 ELSE sy = -1
        IF dx = 0 THEN tDX = 1E9 ELSE tDX = 1.0# / dx
        IF dy = 0 THEN tDY = 1E9 ELSE tDY = 1.0# / dy
        tMaxX = tDX * 0.5#: tMaxY = tDY * 0.5#
        DO WHILE cx <> tx OR cy <> ty
            IF tMaxX < tMaxY THEN
                cx = cx + sx: tMaxX = tMaxX + tDX
            ELSE
                cy = cy + sy: tMaxY = tMaxY + tDY
            END IF
            d = SQR((cx - pX(opp)) * (cx - pX(opp)) + (cy - (pY(opp) + 8)) * (cy - (pY(opp) + 8)))
            IF d < minMiss THEN minMiss = d
            IF cx < 0 OR cx >= SCRW OR cy < 0 THEN SimThrow% = 0: EXIT FUNCTION
            IF cy < SCRH THEN
                FOR q = 1 TO 2
                    IF cx >= pX(q) - 6 AND cx <= pX(q) + 6 AND cy >= pY(q) AND cy <= pY(q) + 16 THEN
                        CarveCrater cx, cy
                        SimThrow% = q: EXIT FUNCTION
                    END IF
                NEXT q
                IF sky(cx, cy) > 0 THEN
                    CarveCrater cx, cy
                    FOR q = 1 TO 2
                        IF (pX(q) - cx) * (pX(q) - cx) + (pY(q) + 8 - cy) * (pY(q) + 8 - cy) <= (CRATER_R + 4) * (CRATER_R + 4) THEN
                            SimThrow% = q: EXIT FUNCTION
                        END IF
                    NEXT q
                    SimThrow% = 0: EXIT FUNCTION
                END IF
            END IF
        LOOP
    LOOP
    SimThrow% = 0
END FUNCTION

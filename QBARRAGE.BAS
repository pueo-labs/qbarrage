OPTION _EXPLICIT
$RESIZE:SMOOTH
' QBARRAGE.BAS - Rival sysops, dead floppies, one night skyline.
' Pure QB64-PE BASIC, offline type-in edition (<= 72 chars/line).

CONST SCRW = 640, SCRH = 400
CONST GRAV = 200.0#, VMAX = 357.7708763999664#
CONST DT = 1.0# / 60.0#, PI = 3.141592653589793#
CONST MAXWIND = 60, WINSCORE = 3

DIM SHARED prng AS _INTEGER64, matchSeed AS LONG
DIM SHARED palMode AS INTEGER, scanOn AS INTEGER
DIM SHARED ghostOn AS INTEGER, muteOn AS INTEGER
DIM SHARED arsenalOn AS INTEGER, aiTier AS INTEGER
DIM SHARED cBg AS _UNSIGNED LONG, cDim AS _UNSIGNED LONG
DIM SHARED cMid AS _UNSIGNED LONG, cCore AS _UNSIGNED LONG
DIM SHARED cHi AS _UNSIGNED LONG, cGlow1 AS _UNSIGNED LONG
DIM SHARED cGlow2 AS _UNSIGNED LONG, cScan AS _UNSIGNED LONG

DIM SHARED sky(0 TO 639, 0 TO 399) AS _BYTE
DIM SHARED skyImg AS LONG, scanImg AS LONG
DIM SHARED bCount AS INTEGER, bX(1 TO 14) AS INTEGER
DIM SHARED bW(1 TO 14) AS INTEGER, bH(1 TO 14) AS INTEGER
DIM SHARED antX(1 TO 14) AS INTEGER, antH(1 TO 14) AS INTEGER
DIM SHARED wtX(1 TO 14) AS INTEGER, wtY(1 TO 14) AS INTEGER
DIM SHARED flagX AS INTEGER, flagY AS INTEGER

DIM SHARED pX(1 TO 2) AS INTEGER, pY(1 TO 2) AS INTEGER
DIM SHARED pAng(1 TO 2) AS INTEGER, pPwr(1 TO 2) AS INTEGER
DIM SHARED pLastA(1 TO 2) AS INTEGER, pLastP(1 TO 2) AS INTEGER
DIM SHARED pScore(1 TO 2) AS INTEGER, pHeavy(1 TO 2) AS INTEGER
DIM SHARED pRaid(1 TO 2) AS INTEGER, pPay(1 TO 2) AS INTEGER
DIM SHARED pArmPose(1 TO 2) AS INTEGER

DIM SHARED wind AS INTEGER, curP AS INTEGER, roundNum AS INTEGER
DIM SHARED aiTurn AS INTEGER, hitP AS INTEGER, directHit AS INTEGER
DIM SHARED nearMiss AS INTEGER, helpOn AS INTEGER
DIM SHARED aimField AS INTEGER, numBuf AS STRING
DIM SHARED recN AS INTEGER, recLog(1 TO 96) AS STRING
DIM SHARED statusMsg AS STRING, statusTick AS INTEGER
DIM SHARED shakeT AS INTEGER, hitStop AS INTEGER
DIM SHARED waveX AS INTEGER, waveY AS INTEGER
DIM SHARED waveR AS INTEGER, waveMax AS INTEGER

DIM SHARED starX(1 TO 45) AS INTEGER, starY(1 TO 45) AS INTEGER
DIM SHARED starP(1 TO 45) AS INTEGER
DIM SHARED moteX(1 TO 32) AS DOUBLE, moteY(1 TO 32) AS DOUBLE

DIM SHARED ghX(1 TO 2, 1 TO 180) AS INTEGER
DIM SHARED ghY(1 TO 2, 1 TO 180) AS INTEGER
DIM SHARED ghN(1 TO 2) AS INTEGER

DIM SHARED spX(1 TO 36) AS DOUBLE, spY(1 TO 36) AS DOUBLE
DIM SHARED spVx(1 TO 36) AS DOUBLE, spVy(1 TO 36) AS DOUBLE
DIM SHARED spLife(1 TO 36) AS INTEGER

DIM SHARED shotAct(1 TO 3) AS INTEGER
DIM SHARED shotX0(1 TO 3) AS DOUBLE, shotY0(1 TO 3) AS DOUBLE
DIM SHARED shotV(1 TO 3) AS DOUBLE, shotRad(1 TO 3) AS DOUBLE
DIM SHARED shotS(1 TO 3) AS DOUBLE, shotT(1 TO 3) AS DOUBLE
DIM SHARED shotIx(1 TO 3) AS INTEGER, shotIy(1 TO 3) AS INTEGER
DIM SHARED shotR(1 TO 3) AS INTEGER
DIM SHARED trX(1 TO 3, 1 TO 24) AS INTEGER
DIM SHARED trY(1 TO 3, 1 TO 24) AS INTEGER
DIM SHARED trN(1 TO 3) AS INTEGER

DIM SHARED frameCnt AS LONG, gameState AS INTEGER
' gameState: 0=TITLE, 1=AIM, 2=FLIGHT, 3=ROUND_END, 4=MATCH_END
DIM SHARED stateTimer AS INTEGER, aiDelay AS INTEGER
DIM SHARED aiGoalA AS INTEGER, aiGoalP AS INTEGER
DIM SHARED mouseArmed AS INTEGER

InitDefaults
ParseArgs
SCREEN _NEWIMAGE(SCRW, SCRH, 32)
_TITLE "qbarrage - rooftop floppy duel"
skyImg = _NEWIMAGE(SCRW, SCRH, 32)
scanImg = _NEWIMAGE(SCRW, SCRH, 32)
ApplyPalette
BuildScanlines
SeedPrng matchSeed
InitAmbience
BuildSkyline

DO
    frameCnt = frameCnt + 1
    UpdateAmbience
    UpdateSparks
    IF shakeT > 0 THEN shakeT = shakeT - 1
    IF statusTick > 0 THEN statusTick = statusTick - 1
    IF waveR > 0 THEN
        waveR = waveR + 3
        IF waveR > waveMax THEN waveR = 0
    END IF

    SELECT CASE gameState
        CASE 0: StepTitle
        CASE 1: StepAim
        CASE 2: StepFlight
        CASE 3: StepRoundEnd
        CASE 4: StepMatchEnd
    END SELECT

    RenderFrame
    _DISPLAY
    _LIMIT 60
LOOP

' --- INITIALIZATION AND PALETTE ---

SUB InitDefaults
    palMode = 0: scanOn = -1: ghostOn = -1: muteOn = 0
    arsenalOn = 0: aiTier = 2
    matchSeed = (INT(TIMER * 100) MOD 89999) + 10000
    gameState = 0
END SUB

SUB ParseArgs
    DIM i AS LONG, a AS STRING
    FOR i = 1 TO _COMMANDCOUNT
        a = LCASE$(COMMAND$(i))
        IF a = "--amber" THEN palMode = 1
        IF a = "--green" THEN palMode = 0
        IF a = "--mute" THEN muteOn = -1
        IF a = "--arsenal" THEN arsenalOn = -1
        IF a = "--seed" AND i < _COMMANDCOUNT THEN
            matchSeed = VAL(COMMAND$(i + 1))
            IF matchSeed <= 0 THEN matchSeed = 1337
        END IF
    NEXT i
END SUB

SUB ApplyPalette
    IF palMode = 0 THEN
        cBg = _RGBA32(3, 10, 5, 255)
        cDim = _RGBA32(12, 58, 26, 255)
        cMid = _RGBA32(24, 138, 60, 255)
        cCore = _RGBA32(54, 245, 108, 255)
        cHi = _RGBA32(165, 255, 190, 255)
        cGlow1 = _RGBA32(54, 245, 108, 52)
        cGlow2 = _RGBA32(54, 245, 108, 22)
    ELSE
        cBg = _RGBA32(10, 6, 1, 255)
        cDim = _RGBA32(64, 38, 4, 255)
        cMid = _RGBA32(158, 98, 8, 255)
        cCore = _RGBA32(255, 176, 16, 255)
        cHi = _RGBA32(255, 226, 138, 255)
        cGlow1 = _RGBA32(255, 176, 16, 52)
        cGlow2 = _RGBA32(255, 176, 16, 22)
    END IF
    cScan = _RGBA32(0, 0, 0, 56)
    IF skyImg < -1 THEN RedrawSkyImage 0, 0, SCRW - 1, SCRH - 1
END SUB

SUB BuildScanlines
    DIM y AS INTEGER, oldD AS LONG
    oldD = _DEST
    _DEST scanImg
    CLS , _RGBA32(0, 0, 0, 0)
    FOR y = 0 TO SCRH - 1 STEP 2
        LINE (0, y)-(SCRW - 1, y), cScan
    NEXT y
    _DEST oldD
END SUB

' --- PORTABLE 32-BIT LCG PRNG (docs/math.md 1.8) ---

SUB SeedPrng (s AS LONG)
    IF s <= 0 THEN s = 1337
    prng = s AND 4294967295&&
END SUB

FUNCTION Next15& ()
    prng = (1664525&& * prng + 1013904223&&) AND 4294967295&&
    Next15& = (prng \ 65536&&) AND 32767&&
END FUNCTION

FUNCTION RandRange% (lo AS INTEGER, hi AS INTEGER)
    RandRange% = lo + (Next15& MOD (hi - lo + 1))
END FUNCTION

' --- SKYLINE AND AMBIENCE ---

SUB InitAmbience
    DIM i AS INTEGER
    FOR i = 1 TO 45
        starX(i) = RandRange%(4, SCRW - 5)
        starY(i) = RandRange%(26, 210)
        starP(i) = RandRange%(0, 120)
    NEXT i
    FOR i = 1 TO 32
        moteX(i) = RandRange%(0, SCRW - 1)
        moteY(i) = RandRange%(28, 260)
    NEXT i
END SUB

SUB BuildSkyline
    DIM x AS INTEGER, y AS INTEGER, bx AS INTEGER
    DIM bw AS INTEGER, bh AS INTEGER, i AS INTEGER
    DIM wx AS INTEGER, wy AS INTEGER, lit AS INTEGER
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
        antX(bCount) = 0: antH(bCount) = 0
        wtX(bCount) = 0: wtY(bCount) = 0
        FOR x = bx TO bx + bw - 1
            FOR y = 0 TO bh - 1
                IF x = bx OR x = bx + bw - 1 OR y = bh - 1 THEN
                    sky(x, y) = 3
                ELSE
                    sky(x, y) = 1
                END IF
            NEXT y
        NEXT x
        ' Lit office windows on facade
        FOR wy = 14 TO bh - 14 STEP 12
            FOR wx = bx + 6 TO bx + bw - 10 STEP 10
                lit = RandRange%(0, 99)
                IF lit < 58 THEN
                    FOR x = wx TO wx + 4
                        FOR y = wy TO wy + 6
                            IF x < bx + bw - 2 AND y < bh - 3 THEN
                                sky(x, y) = 2
                            END IF
                        NEXT y
                    NEXT x
                END IF
            NEXT wx
        NEXT wy
        bx = bx + bw
    LOOP

    ' Place rival sysops on opposing rooftops
    DIM b1 AS INTEGER, b2 AS INTEGER
    b1 = 2: IF b1 > bCount THEN b1 = 1
    b2 = bCount - 1: IF b2 <= b1 THEN b2 = bCount
    pX(1) = bX(b1) + bW(b1) \ 2
    pY(1) = bH(b1)
    pX(2) = bX(b2) + bW(b2) \ 2
    pY(2) = bH(b2)

    ' Rooftop antennas, water towers, and central wind mast
    flagX = 0: flagY = 0
    DIM midB AS INTEGER: midB = bCount \ 2
    FOR i = 1 TO bCount
        IF i <> b1 AND i <> b2 THEN
            IF i = midB THEN
                flagX = bX(i) + bW(i) \ 2
                flagY = bH(i)
            ELSEIF RandRange%(0, 99) < 42 THEN
                antX(i) = bX(i) + bW(i) \ 2
                antH(i) = RandRange%(16, 30)
                FOR y = bH(i) TO bH(i) + antH(i)
                    IF y < SCRH - 35 THEN sky(antX(i), y) = 3
                NEXT y
            ELSEIF bW(i) >= 48 AND RandRange%(0, 99) < 55 THEN
                wtX(i) = bX(i) + bW(i) \ 2
                wtY(i) = bH(i)
                DrawWaterTowerToSky wtX(i), wtY(i)
            END IF
        END IF
    NEXT i

    RedrawSkyImage 0, 0, SCRW - 1, SCRH - 1
END SUB

SUB DrawWaterTowerToSky (cx AS INTEGER, cy AS INTEGER)
    DIM x AS INTEGER, y AS INTEGER, half AS INTEGER
    ' Stilts + barrel + conical roof baked into destructible sky grid
    FOR y = cy TO cy + 5
        IF y < SCRH - 40 THEN
            sky(cx - 5, y) = 3: sky(cx + 5, y) = 3
        END IF
    NEXT y
    FOR y = cy + 6 TO cy + 16
        IF y < SCRH - 40 THEN
            FOR x = cx - 7 TO cx + 7
                IF x = cx - 7 OR x = cx + 7 OR y = cy + 6 THEN
                    sky(x, y) = 3
                ELSE
                    sky(x, y) = 1
                END IF
            NEXT x
        END IF
    NEXT y
    FOR y = 0 TO 5
        half = 8 - y
        IF cy + 17 + y < SCRH - 40 THEN
            FOR x = cx - half TO cx + half
                sky(x, cy + 17 + y) = 3
            NEXT x
        END IF
    NEXT y
END SUB

SUB RedrawSkyImage (x0 AS INTEGER, y0 AS INTEGER, _
    x1 AS INTEGER, y1 AS INTEGER)
    DIM oldD AS LONG, x AS INTEGER, y AS INTEGER, sy AS INTEGER
    DIM v AS _BYTE, col AS _UNSIGNED LONG
    IF x0 < 0 THEN x0 = 0
    IF y0 < 0 THEN y0 = 0
    IF x1 >= SCRW THEN x1 = SCRW - 1
    IF y1 >= SCRH THEN y1 = SCRH - 1
    oldD = _DEST
    _DEST skyImg
    _DONTBLEND skyImg
    FOR y = y0 TO y1
        sy = SCRH - 1 - y
        FOR x = x0 TO x1
            v = sky(x, y)
            IF v = 0 THEN
                col = _RGBA32(0, 0, 0, 0)
            ELSEIF v = 1 THEN
                col = cDim
            ELSEIF v = 2 THEN
                col = cCore
            ELSE
                col = cMid
            END IF
            PSET (x, sy), col
        NEXT x
    NEXT y
    _BLEND skyImg
    _DEST oldD
END SUB

' --- MATCH AND ROUND FLOW ---

SUB StartMatch
    pScore(1) = 0: pScore(2) = 0
    pHeavy(1) = 2: pHeavy(2) = 2
    pRaid(1) = 1: pRaid(2) = 1
    pPay(1) = 1: pPay(2) = 1
    pAng(1) = 45: pPwr(1) = 55
    pAng(2) = 45: pPwr(2) = 55
    pLastA(1) = 0: pLastP(1) = 0
    pLastA(2) = 0: pLastP(2) = 0
    roundNum = 0: recN = 0: helpOn = 0
    SeedPrng matchSeed
    StartRound
END SUB

SUB StartRound
    roundNum = roundNum + 1
    BuildSkyline
    wind = RandRange%(-MAXWIND, MAXWIND)
    curP = ((roundNum - 1) MOD 2) + 1
    aiTurn = 0: hitP = 0
    ghN(1) = 0: ghN(2) = 0
    pArmPose(1) = 0: pArmPose(2) = 0
    IF NOT arsenalOn THEN pPay(1) = 1: pPay(2) = 1
    SetStatus "CARRIER DETECTED - ROUND " + _TRIM$(STR$(roundNum))
    SndModem
    EnterAim
END SUB

SUB EnterAim
    gameState = 1
    aiDelay = 0
    mouseArmed = 0
    aimField = 0: numBuf = ""
    directHit = 0: nearMiss = 0
    IF aiTier > 0 AND curP = 2 THEN
        ComputeAiShot aiGoalA, aiGoalP
        aiDelay = 36
    END IF
END SUB

SUB SetStatus (msg AS STRING)
    statusMsg = msg
    statusTick = 210
END SUB

' --- PHYSICS, 4-CONNECTED WALK, AND CRATERS (docs/math.md) ---

SUB LaunchFloppy (p AS INTEGER, ang AS INTEGER, _
    pwr AS INTEGER, pay AS INTEGER)
    DIM i AS INTEGER, cnt AS INTEGER, a AS INTEGER, rad AS INTEGER
    pLastA(p) = ang: pLastP(p) = pwr
    pArmPose(p) = 18
    ghN(p) = 0
    IF pay = 3 AND pRaid(p) > 0 THEN
        pRaid(p) = pRaid(p) - 1
        cnt = 3: rad = 8
    ELSEIF pay = 2 AND pHeavy(p) > 0 THEN
        pHeavy(p) = pHeavy(p) - 1
        cnt = 1: rad = 18
    ELSE
        cnt = 1: rad = 12
    END IF
    IF pPay(p) = 2 AND pHeavy(p) = 0 THEN pPay(p) = 1
    IF pPay(p) = 3 AND pRaid(p) = 0 THEN pPay(p) = 1
    IF recN < 96 THEN
        DIM pTag AS STRING
        IF cnt = 3 THEN
            pTag = "RAID"
        ELSEIF rad = 18 THEN
            pTag = "1.44M"
        ELSE
            pTag = "360K"
        END IF
        recN = recN + 1
        recLog(recN) = "R" + _TRIM$(STR$(roundNum)) + " P" + _
            _TRIM$(STR$(p)) + " ANG=" + _TRIM$(STR$(ang)) + _
            " PWR=" + _TRIM$(STR$(pwr)) + " " + pTag + _
            " WIND=" + _TRIM$(STR$(wind))
    END IF

    FOR i = 1 TO 3
        shotAct(i) = 0: trN(i) = 0
    NEXT i
    FOR i = 1 TO cnt
        a = ang
        IF cnt = 3 THEN a = ang + (i - 2) * 4
        IF a < 1 THEN a = 1
        IF a > 89 THEN a = 89
        shotAct(i) = -1
        IF p = 1 THEN shotS(i) = 1.0# ELSE shotS(i) = -1.0#
        shotX0(i) = pX(p) + shotS(i) * 8.0#
        shotY0(i) = pY(p) + 14.0#
        shotV(i) = VMAX * pwr / 100.0#
        shotRad(i) = a * PI / 180.0#
        shotT(i) = 0.0#
        shotIx(i) = INT(shotX0(i) + 0.5#)
        shotIy(i) = INT(shotY0(i) + 0.5#)
        shotR(i) = rad
    NEXT i
    SndThrow
    gameState = 2
END SUB

FUNCTION CheckHitPixel% (ix AS INTEGER, iy AS INTEGER, rad AS INTEGER)
    DIM q AS INTEGER, dx AS LONG, dy AS LONG, lim AS LONG
    IF ix < 0 OR ix >= SCRW OR iy < 0 THEN
        CheckHitPixel% = 3: EXIT FUNCTION
    END IF
    IF iy >= SCRH THEN CheckHitPixel% = 0: EXIT FUNCTION
    FOR q = 1 TO 2
        IF ix >= pX(q) - 6 AND ix <= pX(q) + 6 THEN
            IF iy >= pY(q) AND iy <= pY(q) + 16 THEN
                CheckHitPixel% = q: EXIT FUNCTION
            END IF
        END IF
    NEXT q
    IF sky(ix, iy) > 0 THEN
        CheckHitPixel% = 4: EXIT FUNCTION
    END IF
    lim = (rad + 4) * (rad + 4)
    CheckHitPixel% = 0
    dx = 0: dy = 0: lim = lim ' silence unused warning
END FUNCTION

SUB CarveCrater (xc AS INTEGER, yc AS INTEGER, rad AS INTEGER)
    DIM x AS INTEGER, y AS INTEGER, dx AS LONG, dy AS LONG
    DIM d2 AS LONG, r2 AS LONG, rim2 AS LONG
    r2 = CLNG(rad) * CLNG(rad)
    rim2 = CLNG(rad + 2) * CLNG(rad + 2)
    FOR y = yc - rad - 2 TO yc + rad + 2
        IF y >= 0 AND y < SCRH THEN
            dy = y - yc
            FOR x = xc - rad - 2 TO xc + rad + 2
                IF x >= 0 AND x < SCRW THEN
                    dx = x - xc
                    d2 = dx * dx + dy * dy
                    IF d2 <= r2 THEN
                        sky(x, y) = 0
                    ELSEIF d2 <= rim2 AND sky(x, y) > 0 THEN
                        sky(x, y) = 3
                    END IF
                END IF
            NEXT x
        END IF
    NEXT y
    RedrawSkyImage xc - rad - 2, yc - rad - 2, _
        xc + rad + 2, yc + rad + 2
END SUB

FUNCTION BlastHitsPlayer% (xc AS INTEGER, yc AS INTEGER, rad AS INTEGER)
    DIM q AS INTEGER, dx AS LONG, dy AS LONG, lim AS LONG
    lim = CLNG(rad + 4) * CLNG(rad + 4)
    FOR q = 1 TO 2
        dx = pX(q) - xc
        dy = (pY(q) + 8) - yc
        IF dx * dx + dy * dy <= lim THEN
            BlastHitsPlayer% = q: EXIT FUNCTION
        END IF
    NEXT q
    BlastHitsPlayer% = 0
END FUNCTION

SUB WalkChord4 (idx AS INTEGER, tx AS INTEGER, ty AS INTEGER)
    ' Exact 4-connected DDA pixel walk (docs/math.md 1.3)
    DIM cx AS INTEGER, cy AS INTEGER, dx AS LONG, dy AS LONG
    DIM sx AS INTEGER, sy AS INTEGER
    DIM tMaxX AS DOUBLE, tMaxY AS DOUBLE
    DIM tDX AS DOUBLE, tDY AS DOUBLE
    DIM h AS INTEGER
    cx = shotIx(idx): cy = shotIy(idx)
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
        h = CheckHitPixel%(cx, cy, shotR(idx))
        IF h > 0 THEN
            shotIx(idx) = cx: shotIy(idx) = cy
            shotAct(idx) = 0
            IF h = 3 THEN
                SetStatus "DISK LOST IN DEEP SPACE (TRACK 81)"
            ELSE
                CarveCrater cx, cy, shotR(idx)
                SpawnBoom cx, cy, shotR(idx)
                IF h = 1 OR h = 2 THEN
                    hitP = h: directHit = -1
                ELSE
                    h = BlastHitsPlayer%(cx, cy, shotR(idx))
                    IF h > 0 THEN
                        hitP = h
                    ELSE
                        DIM opp AS INTEGER, md AS LONG
                        opp = 3 - curP
                        md = CLNG(pX(opp) - cx) * (pX(opp) - cx) + _
                            CLNG(pY(opp) + 8 - cy) * (pY(opp) + 8 - cy)
                        IF md <= 26 * 26 THEN nearMiss = -1
                    END IF
                END IF
            END IF
            EXIT SUB
        END IF
    LOOP
    shotIx(idx) = tx: shotIy(idx) = ty
END SUB

SUB SpawnBoom (xc AS INTEGER, yc AS INTEGER, rad AS INTEGER)
    DIM i AS INTEGER, ang AS DOUBLE, spd AS DOUBLE
    shakeT = 12: hitStop = 3
    waveX = xc: waveY = yc: waveR = 3: waveMax = rad * 2 + 12
    FOR i = 1 TO 36
        ang = RandRange%(0, 359) * PI / 180.0#
        spd = 25.0# + RandRange%(0, 95)
        spX(i) = xc: spY(i) = yc
        spVx(i) = COS(ang) * spd
        spVy(i) = SIN(ang) * spd
        spLife(i) = RandRange%(16, 36)
    NEXT i
    SndBoom
END SUB

' --- BUILT-IN 3-TIER SYSOP AI (docs/math.md 1.7) ---

FUNCTION SolvePower# (x0 AS DOUBLE, y0 AS DOUBLE, _
    xt AS DOUBLE, yt AS DOUBLE, s AS DOUBLE, _
    aw AS DOUBLE, angDeg AS DOUBLE)
    DIM rad AS DOUBLE, sn AS DOUBLE, cs AS DOUBLE
    DIM dx AS DOUBLE, dy AS DOUBLE, aEff AS DOUBLE
    DIM num AS DOUBLE, den AS DOUBLE, t AS DOUBLE, v AS DOUBLE
    rad = angDeg * PI / 180.0#
    sn = SIN(rad): cs = COS(rad)
    dx = s * (xt - x0): dy = yt - y0: aEff = s * aw
    num = dx * sn - dy * cs
    den = GRAV * cs + aEff * sn
    IF num <= 0.0# OR den <= 0.0# THEN
        SolvePower# = -1.0#: EXIT FUNCTION
    END IF
    t = SQR(2.0# * num / den)
    v = (dy + 0.5# * GRAV * t * t) / (t * sn)
    SolvePower# = 100.0# * v / VMAX
END FUNCTION

FUNCTION ArcClearsSky% (x0 AS DOUBLE, y0 AS DOUBLE, _
    s AS DOUBLE, aw AS DOUBLE, angDeg AS DOUBLE, _
    pwr AS DOUBLE, xt AS DOUBLE)
    DIM t AS DOUBLE, v AS DOUBLE, rad AS DOUBLE
    DIM x AS DOUBLE, y AS DOUBLE, ix AS INTEGER, iy AS INTEGER
    v = VMAX * pwr / 100.0#: rad = angDeg * PI / 180.0#
    t = DT
    DO WHILE t < 6.0#
        x = x0 + s * v * COS(rad) * t + 0.5# * aw * t * t
        y = y0 + v * SIN(rad) * t - 0.5# * GRAV * t * t
        ix = INT(x + 0.5#): iy = INT(y + 0.5#)
        IF ABS(x - xt) < 12.0# THEN ArcClearsSky% = -1: EXIT FUNCTION
        IF ix < 0 OR ix >= SCRW OR iy < 0 THEN
            ArcClearsSky% = 0: EXIT FUNCTION
        END IF
        IF iy < SCRH THEN
            IF sky(ix, iy) > 0 THEN
                ArcClearsSky% = 0: EXIT FUNCTION
            END IF
        END IF
        t = t + DT * 2.0#
    LOOP
    ArcClearsSky% = 0
END FUNCTION

SUB ComputeAiShot (outA AS INTEGER, outP AS INTEGER)
    DIM optA AS DOUBLE, bestA AS DOUBLE, bestP AS DOUBLE
    DIM tryA AS DOUBLE, tryP AS DOUBLE, found AS INTEGER
    DIM x0 AS DOUBLE, y0 AS DOUBLE, xt AS DOUBLE, yt AS DOUBLE
    x0 = pX(2) - 8.0#: y0 = pY(2) + 14.0#
    xt = pX(1): yt = pY(1) + 8.0#

    IF wind = 0 THEN
        optA = 45.0#
    ELSE
        optA = 0.5# * ATN(-GRAV / (-1.0# * wind)) * 180.0# / PI
        IF optA < 15.0# THEN optA = optA + 90.0#
        IF optA > 75.0# THEN optA = 75.0#
    END IF

    bestA = optA: bestP = 55.0#: found = 0
    DIM aOff AS INTEGER
    FOR aOff = 0 TO 36 STEP 4
        tryA = optA + aOff
        IF tryA >= 20.0# AND tryA <= 82.0# THEN
            tryP = SolvePower#(x0, y0, xt, yt, -1.0#, wind, tryA)
            IF tryP >= 10.0# AND tryP <= 100.0# THEN
                DIM clr AS INTEGER
                clr = ArcClearsSky%(x0, y0, -1.0#, wind, tryA, tryP, xt)
                IF aiTier = 1 OR clr THEN
                    bestA = tryA: bestP = tryP: found = -1: EXIT FOR
                END IF
            END IF
        END IF
    NEXT aOff
    IF NOT found THEN
        tryP = SolvePower#(x0, y0, xt, yt, -1.0#, wind, 60.0#)
        IF tryP >= 10.0# AND tryP <= 100.0# THEN
            bestA = 60.0#: bestP = tryP
        END IF
    END IF

    DIM eA0 AS DOUBLE, eP0 AS DOUBLE, dec AS DOUBLE, sc AS DOUBLE
    IF aiTier = 1 THEN
        eA0 = 10.0#: eP0 = 14.0#: dec = 0.8#
    ELSEIF aiTier = 2 THEN
        eA0 = 6.0#: eP0 = 8.0#: dec = 0.65#
    ELSE
        eA0 = 2.5#: eP0 = 3.5#: dec = 0.5#
    END IF
    sc = dec ^ aiTurn
    aiTurn = aiTurn + 1
    outA = INT(bestA + ((Next15& / 16383.5#) - 1.0#) * eA0 * sc + 0.5#)
    outP = INT(bestP + ((Next15& / 16383.5#) - 1.0#) * eP0 * sc + 0.5#)
    IF outA < 5 THEN outA = 5
    IF outA > 88 THEN outA = 88
    IF outP < 8 THEN outP = 8
    IF outP > 100 THEN outP = 100
END SUB

' --- PROCEDURAL _SNDRAW RETRO AUDIO ---

SUB SndModem
    IF muteOn THEN EXIT SUB
    DIM i AS LONG, n AS LONG, f AS DOUBLE, s AS SINGLE
    n = 9000
    FOR i = 0 TO n
        IF i < 3000 THEN
            f = 1200.0#
        ELSEIF i < 6000 THEN
            f = 2400.0#
        ELSE
            f = 1800.0#
        END IF
        s = SIN(2.0# * PI * f * i / _SNDRATE) * 0.14 * (1.0# - i / n)
        _SNDRAW s
    NEXT i
END SUB

SUB SndThrow
    IF muteOn THEN EXIT SUB
    DIM i AS LONG, n AS LONG, f AS DOUBLE, s AS SINGLE
    n = 4800
    FOR i = 0 TO n
        f = 320.0# + 420.0# * (i / n)
        s = SIN(2.0# * PI * f * i / _SNDRATE) * 0.16 * (1.0# - i / n)
        _SNDRAW s
    NEXT i
END SUB

SUB SndBoom
    IF muteOn THEN EXIT SUB
    DIM i AS LONG, n AS LONG, env AS DOUBLE, nz AS DOUBLE
    DIM lfsr AS LONG, s AS SINGLE
    n = 11000: lfsr = 21845
    FOR i = 0 TO n
        lfsr = (lfsr * 1103515245& + 12345&) AND 32767&
        nz = (lfsr / 16383.5#) - 1.0#
        env = EXP(-5.5# * i / n)
        DIM bass AS DOUBLE
        bass = SIN(2.0# * PI * 75.0# * i / _SNDRATE) * 0.45#
        s = (nz * 0.55# + bass) * env * 0.25#
        _SNDRAW s
    NEXT i
END SUB

SUB SndWin
    IF muteOn THEN EXIT SUB
    DIM k AS INTEGER, i AS LONG, n AS LONG, f AS DOUBLE, s AS SINGLE
    n = 3600
    FOR k = 1 TO 4
        IF k = 1 THEN f = 440.0#
        IF k = 2 THEN f = 554.37#
        IF k = 3 THEN f = 659.25#
        IF k = 4 THEN f = 880.0#
        FOR i = 0 TO n
            s = SIN(2.0# * PI * f * i / _SNDRATE) * 0.16
            s = s * (1.0# - i / n)
            _SNDRAW s
        NEXT i
    NEXT k
END SUB

' --- GAME STATE UPDATES ---

SUB HandleGlobalKeys (k AS LONG)
    IF k = 112 OR k = 80 THEN palMode = 1 - palMode: ApplyPalette
    IF k = 99 OR k = 67 THEN scanOn = NOT scanOn
    IF k = 103 OR k = 71 THEN ghostOn = NOT ghostOn
    IF k = 109 OR k = 77 THEN muteOn = NOT muteOn
    IF k = 104 OR k = 72 OR k = 63 THEN helpOn = NOT helpOn
    IF k = 34048 THEN
        IF _FULLSCREEN = 0 THEN
            _FULLSCREEN _SQUAREPIXELS
        ELSE
            _FULLSCREEN _OFF
        END IF
    END IF
END SUB

SUB StepTitle
    DIM k AS LONG
    DO
        k = _KEYHIT
        IF k = 0 THEN EXIT DO
        HandleGlobalKeys k
        IF k = 49 THEN aiTier = 0
        IF k = 50 THEN aiTier = 1
        IF k = 51 THEN aiTier = 2
        IF k = 52 THEN aiTier = 3
        IF k = 97 OR k = 65 THEN arsenalOn = NOT arsenalOn
        IF k = 115 OR k = 83 THEN
            matchSeed = ((matchSeed * 73 + 1337) MOD 89999) + 10000
            SeedPrng matchSeed
            BuildSkyline
        END IF
        IF k = 13 OR k = 32 THEN StartMatch
        IF k = 27 THEN
            IF helpOn THEN helpOn = 0 ELSE SYSTEM 0
        END IF
    LOOP
    DO WHILE _MOUSEINPUT: LOOP
END SUB

SUB StepAim
    IF aiTier > 0 AND curP = 2 THEN
        IF pAng(2) < aiGoalA THEN pAng(2) = pAng(2) + 1
        IF pAng(2) > aiGoalA THEN pAng(2) = pAng(2) - 1
        IF pPwr(2) < aiGoalP THEN pPwr(2) = pPwr(2) + 1
        IF pPwr(2) > aiGoalP THEN pPwr(2) = pPwr(2) - 1
        aiDelay = aiDelay - 1
        IF aiDelay <= 0 AND pAng(2) = aiGoalA AND pPwr(2) = aiGoalP THEN
            DIM aiPay AS INTEGER: aiPay = 1
            IF arsenalOn THEN
                IF pScore(2) = WINSCORE - 1 AND pRaid(2) > 0 THEN
                    aiPay = 3
                ELSEIF aiTurn = 1 AND pHeavy(2) > 0 THEN
                    aiPay = 2
                END IF
            END IF
            LaunchFloppy 2, pAng(2), pPwr(2), aiPay
        END IF
        DO WHILE _KEYHIT <> 0: LOOP
        DO WHILE _MOUSEINPUT: LOOP
        EXIT SUB
    END IF

    DIM k AS LONG, stp AS INTEGER, fireNow AS INTEGER
    stp = 2
    IF _KEYDOWN(100304) OR _KEYDOWN(100303) THEN stp = 1
    fireNow = 0

    DO
        k = _KEYHIT
        IF k = 0 THEN EXIT DO
        HandleGlobalKeys k
        IF k = 19200 OR k = 97 OR k = 65 THEN
            numBuf = "": aimField = 0
            IF curP = 1 THEN
                pAng(curP) = pAng(curP) + stp
            ELSE
                pAng(curP) = pAng(curP) - stp
            END IF
        END IF
        IF k = 19712 OR k = 100 OR k = 68 THEN
            numBuf = "": aimField = 0
            IF curP = 1 THEN
                pAng(curP) = pAng(curP) - stp
            ELSE
                pAng(curP) = pAng(curP) + stp
            END IF
        END IF
        IF k = 18432 OR k = 119 OR k = 87 THEN
            numBuf = "": aimField = 1
            pPwr(curP) = pPwr(curP) + stp
        END IF
        IF k = 20480 OR k = 115 OR k = 83 THEN
            numBuf = "": aimField = 1
            pPwr(curP) = pPwr(curP) - stp
        END IF
        IF k = 9 THEN aimField = 1 - aimField: numBuf = ""
        IF k = 8 AND LEN(numBuf) > 0 THEN
            numBuf = LEFT$(numBuf, LEN(numBuf) - 1)
            ApplyNumBuf
        END IF
        IF k >= 48 AND k <= 57 THEN
            IF LEN(numBuf) < 3 THEN numBuf = numBuf + CHR$(k)
            ApplyNumBuf
        END IF
        IF arsenalOn THEN
            IF k = 122 OR k = 90 THEN pPay(curP) = 1
            IF (k = 120 OR k = 88) AND pHeavy(curP) > 0 THEN
                pPay(curP) = 2
            END IF
            IF (k = 118 OR k = 86) AND pRaid(curP) > 0 THEN
                pPay(curP) = 3
            END IF
        END IF
        IF k = 13 OR k = 32 THEN fireNow = -1
        IF k = 27 THEN
            IF helpOn THEN helpOn = 0 ELSE gameState = 0
        END IF
    LOOP

    ' Smooth mouse aim & scroll-wheel power
    DIM mx AS INTEGER, my AS INTEGER, dx AS DOUBLE, dy AS DOUBLE
    DIM s AS DOUBLE, angD AS DOUBLE, dist AS DOUBLE
    IF curP = 1 THEN s = 1.0# ELSE s = -1.0#
    DO WHILE _MOUSEINPUT
        IF _MOUSEWHEEL <> 0 THEN
            pPwr(curP) = pPwr(curP) - _MOUSEWHEEL * 3
        END IF
        IF _MOUSEBUTTON(2) THEN mouseArmed = 0
        IF _MOUSEBUTTON(1) THEN
            mx = _MOUSEX: my = _MOUSEY
            dx = s * (mx - pX(curP))
            dy = (SCRH - 1 - my) - (pY(curP) + 14)
            IF dx > 4.0# AND dy > 2.0# THEN
                angD = ATN(dy / dx) * 180.0# / PI
                dist = SQR(dx * dx + dy * dy)
                pAng(curP) = INT(angD + 0.5#)
                pPwr(curP) = INT(dist * 0.55# + 0.5#)
                mouseArmed = -1
            ELSE
                mouseArmed = 0
            END IF
        ELSEIF mouseArmed THEN
            mouseArmed = 0: fireNow = -1
        END IF
    LOOP

    IF pAng(curP) < 1 THEN pAng(curP) = 1
    IF pAng(curP) > 89 THEN pAng(curP) = 89
    IF pPwr(curP) < 1 THEN pPwr(curP) = 1
    IF pPwr(curP) > 100 THEN pPwr(curP) = 100

    IF fireNow THEN
        LaunchFloppy curP, pAng(curP), pPwr(curP), pPay(curP)
    END IF
END SUB

SUB StepFlight
    DO WHILE _KEYHIT <> 0: LOOP
    DO WHILE _MOUSEINPUT: LOOP
    IF hitStop > 0 THEN hitStop = hitStop - 1: EXIT SUB

    DIM i AS INTEGER, anyAct AS INTEGER, nx AS DOUBLE, ny AS DOUBLE
    DIM tx AS INTEGER, ty AS INTEGER
    anyAct = 0
    FOR i = 1 TO 3
        IF shotAct(i) THEN
            shotT(i) = shotT(i) + DT
            IF shotT(i) > 15.0# THEN shotAct(i) = 0: _CONTINUE
            nx = shotX0(i) + shotS(i) * shotV(i) * _
                COS(shotRad(i)) * shotT(i)
            nx = nx + 0.5# * wind * shotT(i) * shotT(i)
            ny = shotY0(i) + shotV(i) * SIN(shotRad(i)) * shotT(i)
            ny = ny - 0.5# * GRAV * shotT(i) * shotT(i)
            tx = INT(nx + 0.5#): ty = INT(ny + 0.5#)
            WalkChord4 i, tx, ty
            IF trN(i) < 24 THEN
                trN(i) = trN(i) + 1
                trX(i, trN(i)) = shotIx(i): trY(i, trN(i)) = shotIy(i)
            ELSE
                DIM j AS INTEGER
                FOR j = 1 TO 23
                    trX(i, j) = trX(i, j + 1): trY(i, j) = trY(i, j + 1)
                NEXT j
                trX(i, 24) = shotIx(i): trY(i, 24) = shotIy(i)
            END IF
            IF i = 1 AND ghN(curP) < 180 THEN
                ghN(curP) = ghN(curP) + 1
                ghX(curP, ghN(curP)) = shotIx(i)
                ghY(curP, ghN(curP)) = shotIy(i)
            END IF
            IF shotAct(i) THEN anyAct = -1
        END IF
    NEXT i

    IF NOT anyAct THEN
        IF hitP > 0 THEN
            DIM winner AS INTEGER
            winner = 3 - hitP
            pScore(winner) = pScore(winner) + 1
            pArmPose(winner) = 90
            IF directHit THEN
                SetStatus "DIRECT HIT! TRACK 0 ZEROED ON P" + _
                    _TRIM$(STR$(hitP))
            ELSE
                SetStatus "NO CARRIER ON ROOFTOP " + _TRIM$(STR$(hitP))
            END IF
            SndWin
            IF pScore(winner) >= WINSCORE THEN
                gameState = 4: stateTimer = 180
            ELSE
                gameState = 3: stateTimer = 120
            END IF
        ELSE
            curP = 3 - curP
            IF nearMiss THEN
                SetStatus "CLOSE CALL! MODEM LED FLICKERED!"
            ELSEIF statusTick = 0 THEN
                SetStatus "SECTOR 0 CORRUPTED - NEXT TURN"
            END IF
            EnterAim
        END IF
    END IF
END SUB

SUB StepRoundEnd
    DIM k AS LONG
    stateTimer = stateTimer - 1
    DO
        k = _KEYHIT
        IF k = 0 THEN EXIT DO
        HandleGlobalKeys k
        IF k = 13 OR k = 32 THEN stateTimer = 0
    LOOP
    DO WHILE _MOUSEINPUT: LOOP
    IF stateTimer <= 0 THEN StartRound
END SUB

SUB StepMatchEnd
    DIM k AS LONG
    DO
        k = _KEYHIT
        IF k = 0 THEN EXIT DO
        HandleGlobalKeys k
        IF k = 114 OR k = 82 OR k = 13 OR k = 32 THEN StartMatch
        IF k = 110 OR k = 78 THEN
            matchSeed = ((matchSeed * 73 + 1337) MOD 89999) + 10000
            StartMatch
        END IF
        IF k = 108 OR k = 76 THEN SaveMatchLog
        IF k = 27 THEN gameState = 0
    LOOP
    DO WHILE _MOUSEINPUT: LOOP
END SUB

SUB ApplyNumBuf
    DIM v AS INTEGER
    IF LEN(numBuf) = 0 THEN EXIT SUB
    v = VAL(numBuf)
    IF aimField = 0 THEN
        IF v >= 1 AND v <= 89 THEN pAng(curP) = v
    ELSE
        IF v >= 1 AND v <= 100 THEN pPwr(curP) = v
    END IF
END SUB

SUB SaveMatchLog
    DIM fn AS STRING, fh AS LONG, i AS INTEGER
    fn = _STARTDIR$ + "qbarrage-match-" + _TRIM$(STR$(matchSeed))
    fn = fn + ".txt"
    fh = FREEFILE
    OPEN fn FOR OUTPUT AS #fh
    PRINT #fh, "QBARRAGE MATCH LOG SEED=" + _TRIM$(STR$(matchSeed))
    PRINT #fh, "FINAL SCORE P1=" + _TRIM$(STR$(pScore(1))) + _
        " P2=" + _TRIM$(STR$(pScore(2)))
    FOR i = 1 TO recN
        PRINT #fh, recLog(i)
    NEXT i
    CLOSE #fh
    SetStatus "SAVED qbarrage-match-" + _TRIM$(STR$(matchSeed)) + ".txt"
END SUB

SUB UpdateAmbience
    DIM i AS INTEGER
    FOR i = 1 TO 32
        moteX(i) = moteX(i) + wind * 0.045#
        IF moteX(i) < 0 THEN moteX(i) = SCRW - 1
        IF moteX(i) >= SCRW THEN moteX(i) = 0
    NEXT i
    IF pArmPose(1) > 0 THEN pArmPose(1) = pArmPose(1) - 1
    IF pArmPose(2) > 0 THEN pArmPose(2) = pArmPose(2) - 1
END SUB

SUB UpdateSparks
    DIM i AS INTEGER
    FOR i = 1 TO 36
        IF spLife(i) > 0 THEN
            spX(i) = spX(i) + spVx(i) * DT
            spY(i) = spY(i) + spVy(i) * DT
            spVy(i) = spVy(i) - GRAV * 0.7# * DT
            spLife(i) = spLife(i) - 1
        END IF
    NEXT i
END SUB

' --- PHOSPHOR CRT RENDERING ---

SUB GlowDisc (cx AS INTEGER, cy AS INTEGER, _
    rad AS INTEGER, col AS _UNSIGNED LONG)
    DIM dy AS INTEGER, dx AS INTEGER
    FOR dy = -rad TO rad
        dx = INT(SQR(rad * rad - dy * dy))
        LINE (cx - dx, cy + dy)-(cx + dx, cy + dy), col
    NEXT dy
END SUB

SUB DrawSysop (p AS INTEGER, ox AS INTEGER, oy AS INTEGER)
    DIM sx AS INTEGER, sy AS INTEGER, s AS INTEGER
    DIM rad AS DOUBLE, ax AS INTEGER, ay AS INTEGER
    sx = pX(p) + ox: sy = SCRH - 1 - pY(p) + oy
    IF p = 1 THEN s = 1 ELSE s = -1
    ' Glowing CRT terminal beside sysop
    LINE (sx - s * 11, sy - 7)-(sx - s * 5, sy - 1), cMid, BF
    LINE (sx - s * 10, sy - 6)-(sx - s * 6, sy - 3), cHi, BF
    IF hitP = p THEN EXIT SUB
    ' Legs, torso, head
    LINE (sx - 2, sy - 5)-(sx - 2, sy - 1), cCore
    LINE (sx + 2, sy - 5)-(sx + 2, sy - 1), cCore
    LINE (sx - 3, sy - 11)-(sx + 3, sy - 6), cCore, BF
    GlowDisc sx, sy - 14, 3, cCore
    CIRCLE (sx, sy - 14), 3, cHi
    ' Articulated throwing arm
    IF pArmPose(p) > 25 THEN
        LINE (sx - 3, sy - 10)-(sx - 7, sy - 17), cHi
        LINE (sx + 3, sy - 10)-(sx + 7, sy - 17), cHi
    ELSE
        rad = pAng(p) * PI / 180.0#
        ax = sx + INT(s * COS(rad) * 9)
        ay = sy - 10 - INT(SIN(rad) * 9)
        LINE (sx, sy - 10)-(ax, ay), cHi
    END IF
END SUB

SUB DrawFloppy (wx AS INTEGER, wy AS INTEGER, _
    ox AS INTEGER, oy AS INTEGER)
    DIM sx AS INTEGER, sy AS INTEGER
    sx = wx + ox: sy = SCRH - 1 - wy + oy
    GlowDisc sx, sy, 9, cGlow2
    GlowDisc sx, sy, 5, cGlow1
    IF ((frameCnt \ 3) MOD 2) = 0 THEN
        LINE (sx - 3, sy - 3)-(sx + 3, sy + 3), cCore, BF
        PSET (sx, sy), cBg
        PSET (sx + 2, sy - 2), cHi
    ELSE
        LINE (sx - 2, sy - 4)-(sx + 2, sy + 4), cHi, BF
        PSET (sx, sy), cBg
    END IF
END SUB

SUB DrawHud
    DIM s1 AS STRING, s2 AS STRING, modeS AS STRING
    LINE (0, 0)-(SCRW - 1, 28), cBg, BF
    LINE (0, 28)-(SCRW - 1, 28), cMid
    COLOR cCore, cBg
    DIM a1 AS STRING, p1 AS STRING, a2 AS STRING, p2 AS STRING
    a1 = RIGHT$("0" + _TRIM$(STR$(pAng(1))), 2)
    p1 = RIGHT$("00" + _TRIM$(STR$(pPwr(1))), 3)
    a2 = RIGHT$("0" + _TRIM$(STR$(pAng(2))), 2)
    p2 = RIGHT$("00" + _TRIM$(STR$(pPwr(2))), 3)
    IF gameState = 1 AND curP = 1 THEN
        IF aimField = 0 THEN
            a1 = "[" + a1 + "]"
        ELSE
            p1 = "[" + p1 + "]"
        END IF
    END IF
    IF gameState = 1 AND curP = 2 AND aiTier = 0 THEN
        IF aimField = 0 THEN
            a2 = "[" + a2 + "]"
        ELSE
            p2 = "[" + p2 + "]"
        END IF
    END IF
    s1 = "P1[" + _TRIM$(STR$(pScore(1))) + "] A:" + a1 + " P:" + p1
    _PRINTSTRING (6, 4), s1

    IF aiTier = 0 THEN modeS = "P2"
    IF aiTier = 1 THEN modeS = "300B"
    IF aiTier = 2 THEN modeS = "2400B"
    IF aiTier = 3 THEN modeS = "56K"
    s2 = modeS + "[" + _TRIM$(STR$(pScore(2))) + "] A:" + a2
    s2 = s2 + " P:" + p2
    _PRINTSTRING (SCRW - LEN(s2) * 8 - 6, 4), s2

    ' Wind vector gauge centered under top readout
    DIM wx AS INTEGER, wLen AS INTEGER, wStr AS STRING
    wx = SCRW \ 2
    wLen = INT(wind * 0.85#)
    wStr = "WIND " + _TRIM$(STR$(wind)) + "  SEED "
    wStr = wStr + _TRIM$(STR$(matchSeed))
    _PRINTSTRING (wx - LEN(wStr) * 4, 2), wStr
    LINE (wx - 52, 22)-(wx + 52, 22), cDim
    LINE (wx, 19)-(wx, 25), cMid
    IF wLen <> 0 THEN
        LINE (wx, 22)-(wx + wLen, 22), cHi
        IF wLen > 0 THEN
            LINE (wx + wLen, 22)-(wx + wLen - 4, 19), cHi
            LINE (wx + wLen, 22)-(wx + wLen - 4, 25), cHi
        ELSE
            LINE (wx + wLen, 22)-(wx + wLen + 4, 19), cHi
            LINE (wx + wLen, 22)-(wx + wLen + 4, 25), cHi
        END IF
    END IF

    ' Bottom status ticker
    LINE (0, SCRH - 16)-(SCRW - 1, SCRH - 1), cBg, BF
    LINE (0, SCRH - 16)-(SCRW - 1, SCRH - 16), cDim
    DIM payS AS STRING, foot AS STRING, lastS AS STRING
    IF arsenalOn THEN
        IF pPay(curP) = 1 THEN payS = "[Z:360K]"
        IF pPay(curP) = 2 THEN
            payS = "[X:1.44M x" + _TRIM$(STR$(pHeavy(curP))) + "]"
        END IF
        IF pPay(curP) = 3 THEN
            payS = "[V:RAID x" + _TRIM$(STR$(pRaid(curP))) + "]"
        END IF
    ELSE
        payS = "[360K]"
    END IF
    IF pLastP(curP) > 0 THEN
        lastS = " LAST:" + _TRIM$(STR$(pLastA(curP))) + "/"
        lastS = lastS + _TRIM$(STR$(pLastP(curP)))
    ELSE
        lastS = ""
    END IF
    IF statusTick > 0 THEN
        foot = statusMsg
    ELSE
        foot = "P" + _TRIM$(STR$(curP)) + " " + payS + lastS
        foot = foot + "  0-9/TAB/ARROWS/MOUSE  SPACE:FIRE  H:HELP"
    END IF
    COLOR cMid, cBg
    _PRINTSTRING (6, SCRH - 13), LEFT$(foot, 78)
END SUB

SUB RenderFrame
    DIM ox AS INTEGER, oy AS INTEGER, i AS INTEGER, j AS INTEGER
    ox = 0: oy = 0
    IF shakeT > 0 THEN
        ox = ((frameCnt * 17) MOD 7) - 3
        oy = ((frameCnt * 31) MOD 7) - 3
    END IF

    CLS , cBg

    ' Twinkling stars and drifting wind motes
    FOR i = 1 TO 45
        IF ((frameCnt + starP(i)) MOD 60) < 42 THEN
            PSET (starX(i), starY(i)), cDim
        ELSE
            PSET (starX(i), starY(i)), cMid
        END IF
    NEXT i
    FOR i = 1 TO 32
        DIM mx2 AS DOUBLE
        mx2 = moteX(i) + SGN(wind) * 3
        LINE (moteX(i), moteY(i))-(mx2, moteY(i)), cDim
    NEXT i

    ' Skyline bitmap
    _PUTIMAGE (ox, oy), skyImg

    ' Blinking antenna beacons and animated rooftop windsock
    FOR i = 1 TO bCount
        IF antH(i) > 0 AND ((frameCnt \ 20 + i) MOD 2) = 0 THEN
            DIM bx AS INTEGER, by AS INTEGER
            bx = antX(i) + ox: by = SCRH - 1 - (bH(i) + antH(i)) + oy
            GlowDisc bx, by, 4, cGlow1
            PSET (bx, by), cHi
        END IF
    NEXT i
    IF flagX > 0 THEN DrawWindsock ox, oy

    ' Previous-shot ghost arcs
    IF ghostOn AND gameState > 0 THEN
        FOR i = 1 TO 2
            FOR j = 2 TO ghN(i) STEP 3
                PSET (ghX(i, j) + ox, SCRH - 1 - ghY(i, j) + oy), cDim
            NEXT j
        NEXT i
    END IF

    ' Active player aiming tangent stub
    IF gameState = 1 THEN
        DIM s AS INTEGER, rad AS DOUBLE, x1 AS INTEGER, y1 AS INTEGER
        DIM x2 AS INTEGER, y2 AS INTEGER, ln AS DOUBLE
        IF curP = 1 THEN s = 1 ELSE s = -1
        rad = pAng(curP) * PI / 180.0#
        ln = 14.0# + pPwr(curP) * 0.28#
        x1 = pX(curP) + s * 8 + ox
        y1 = SCRH - 1 - (pY(curP) + 14) + oy
        x2 = x1 + INT(s * COS(rad) * ln)
        y2 = y1 - INT(SIN(rad) * ln)
        LINE (x1, y1)-(x2, y2), cHi, , &HAAAA
        CIRCLE (x2, y2), 2, cHi
    END IF

    DrawSysop 1, ox, oy
    DrawSysop 2, ox, oy

    ' Active floppy trails, sprites, and off-screen apex tracker
    FOR i = 1 TO 3
        IF shotAct(i) THEN
            FOR j = 1 TO trN(i)
                PSET (trX(i, j) + ox, SCRH - 1 - trY(i, j) + oy), cMid
            NEXT j
            IF shotIy(i) >= SCRH THEN
                DIM ax AS INTEGER, alt AS STRING
                ax = shotIx(i)
                IF ax < 14 THEN ax = 14
                IF ax > SCRW - 36 THEN ax = SCRW - 36
                alt = "^+" + _TRIM$(STR$(shotIy(i) - SCRH))
                COLOR cHi, cBg
                _PRINTSTRING (ax - 8, 31), alt
            ELSE
                DrawFloppy shotIx(i), shotIy(i), ox, oy
            END IF
        END IF
    NEXT i

    ' Shockwave ring and debris sparks
    IF waveR > 0 THEN
        CIRCLE (waveX + ox, SCRH - 1 - waveY + oy), waveR, cHi
        CIRCLE (waveX + ox, SCRH - 1 - waveY + oy), waveR + 2, cGlow1
    END IF
    FOR i = 1 TO 36
        IF spLife(i) > 0 THEN
            PSET (spX(i) + ox, SCRH - 1 - spY(i) + oy), cHi
        END IF
    NEXT i

    IF gameState = 0 THEN
        DrawTitleOverlay
    ELSE
        DrawHud
        IF gameState = 3 THEN DrawRoundBanner
        IF gameState = 4 THEN DrawMatchEndOverlay
    END IF
    IF helpOn THEN DrawHelpOverlay

    IF scanOn THEN _PUTIMAGE (0, 0), scanImg
END SUB

SUB DrawWindsock (ox AS INTEGER, oy AS INTEGER)
    DIM fx AS INTEGER, fy AS INTEGER, wl AS INTEGER, rip AS INTEGER
    fx = flagX + ox: fy = SCRH - 1 - flagY + oy
    LINE (fx, fy)-(fx, fy - 18), cMid
    wl = INT(wind * 0.25#)
    IF wl = 0 THEN
        LINE (fx, fy - 17)-(fx + 2, fy - 11), cCore
    ELSE
        rip = INT(SIN(frameCnt * 0.25#) * 2.0#)
        LINE (fx, fy - 18)-(fx + wl, fy - 16 + rip), cHi
        LINE (fx, fy - 14)-(fx + wl, fy - 15 + rip), cCore
        LINE (fx + wl, fy - 16 + rip)-(fx + wl, fy - 15 + rip), cHi
    END IF
END SUB

SUB DrawHelpOverlay
    LINE (96, 56)-(544, 332), _RGBA32(0, 0, 0, 232), BF
    LINE (96, 56)-(544, 332), cHi, B
    LINE (100, 60)-(540, 328), cDim, B
    COLOR cHi, _RGBA32(0, 0, 0, 0)
    _PRINTSTRING (228, 72), "QBARRAGE QUICK HELP"
    COLOR cCore, _RGBA32(0, 0, 0, 0)
    _PRINTSTRING (118, 102), _
        "ARROWS / WASD : Aim angle & power (SHIFT=fine)"
    _PRINTSTRING (118, 122), _
        "0-9 + TAB     : Type exact ANG or PWR directly"
    _PRINTSTRING (118, 142), _
        "MOUSE DRAG    : Pull aim vector, release fires"
    _PRINTSTRING (118, 162), "SPACE / ENTER : Throw floppy disk"
    _PRINTSTRING (118, 188), _
        "Z / X / V     : 360K / 1.44M / RAID (Arsenal)"
    _PRINTSTRING (118, 208), _
        "P / C / G / M : Palette / CRT / Ghost / Mute"
    _PRINTSTRING (118, 228), "F11 / H / ESC : Fullscreen / Help / Menu"
    COLOR cMid, _RGBA32(0, 0, 0, 0)
    _PRINTSTRING (118, 258), _
        "TIP: Tailwind rewards higher lobs (>45 deg)."
    _PRINTSTRING (118, 276), _
        "     Headwind favors flatter throws (<45 deg)."
    COLOR cHi, _RGBA32(0, 0, 0, 0)
    _PRINTSTRING (212, 304), "PRESS [H] OR [ESC] TO CLOSE"
END SUB

SUB DrawTitleOverlay
    LINE (110, 56)-(530, 290), _RGBA32(0, 0, 0, 215), BF
    LINE (110, 56)-(530, 290), cCore, B
    LINE (114, 60)-(526, 286), cDim, B
    COLOR cHi, _RGBA32(0, 0, 0, 0)
    _PRINTSTRING (248, 74), "Q B A R R A G E"
    COLOR cMid, _RGBA32(0, 0, 0, 0)
    _PRINTSTRING (142, 94), _
        "RIVAL SYSOPS. DEAD FLOPPIES. ONE NIGHT SKYLINE."
    COLOR cCore, _RGBA32(0, 0, 0, 0)
    DIM m AS STRING
    IF aiTier = 0 THEN m = "2P HOT-SEAT"
    IF aiTier = 1 THEN m = "VS AI: 300 BAUD (NOVICE)"
    IF aiTier = 2 THEN m = "VS AI: 2400 BAUD (RIVAL)"
    IF aiTier = 3 THEN m = "VS AI: 56K (OVERCLOCKED)"
    _PRINTSTRING (148, 128), "[1-4] OPPONENT : " + m
    IF arsenalOn THEN
        m = "ARSENAL (360K / 1.44M / RAID)"
    ELSE
        m = "CLASSIC (360K ONLY)"
    END IF
    _PRINTSTRING (148, 148), "[A]   RULESET  : " + m
    IF palMode = 0 THEN
        m = "P1 PHOSPHOR GREEN"
    ELSE
        m = "P3 PHOSPHOR AMBER"
    END IF
    _PRINTSTRING (148, 168), "[P]   MONITOR  : " + m
    _PRINTSTRING (148, 188), "[S]   SEED     : " + _
        _TRIM$(STR$(matchSeed))
    _PRINTSTRING (148, 214), _
        "ARROWS/MOUSE TO AIM - SPACE OR CLICK TO THROW"
    COLOR cHi, _RGBA32(0, 0, 0, 0)
    _PRINTSTRING (206, 250), "PRESS [ENTER] TO DIAL IN"
END SUB

SUB DrawRoundBanner
    LINE (156, 74)-(484, 120), _RGBA32(0, 0, 0, 210), BF
    LINE (156, 74)-(484, 120), cCore, B
    COLOR cHi, _RGBA32(0, 0, 0, 0)
    DIM msg AS STRING
    msg = "ROOFTOP " + _TRIM$(STR$(hitP)) + " OFFLINE - P"
    msg = msg + _TRIM$(STR$(3 - hitP)) + " SCORES!"
    _PRINTSTRING (194, 84), msg
    COLOR cMid, _RGBA32(0, 0, 0, 0)
    _PRINTSTRING (218, 102), "PRESS [SPACE] FOR NEXT ROUND"
END SUB

SUB DrawMatchEndOverlay
    LINE (150, 120)-(490, 240), _RGBA32(0, 0, 0, 220), BF
    LINE (150, 120)-(490, 240), cHi, B
    COLOR cHi, _RGBA32(0, 0, 0, 0)
    DIM w AS STRING
    IF pScore(1) >= WINSCORE THEN w = "PLAYER 1" ELSE w = "PLAYER 2"
    _PRINTSTRING (226, 144), w + " OWNS THE SKYLINE!"
    COLOR cCore, _RGBA32(0, 0, 0, 0)
    DIM scStr AS STRING
    scStr = _TRIM$(STR$(pScore(1))) + " - " + _TRIM$(STR$(pScore(2)))
    _PRINTSTRING (248, 168), "FINAL SCORE: " + scStr
    _PRINTSTRING (156, 198), _
        "[R] REMATCH  [N] SEED  [L] SAVE LOG  [ESC] MENU"
END SUB

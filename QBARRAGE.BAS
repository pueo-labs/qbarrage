OPTION _EXPLICIT
$RESIZE:SMOOTH
' QBARRAGE.BAS - Rival sysops, dead floppies, one night skyline.
' Pure QB64-PE BASIC, offline type-in edition (<= 72 chars/line).

CONST SCRW = 640, SCRH = 400
CONST GRAV = 200.0#, VMAX = 357.7708763999664#
CONST DT = 1.0# / 60.0#, PI = 3.141592653589793#
CONST MAXWIND = 60, WINSCORE = 3, BOUNCE_E = 0.72#
CONST CFG = "qbarrage.cfg"

DIM SHARED prng AS _INTEGER64, matchSeed AS LONG
DIM SHARED palMode AS INTEGER, scanOn AS INTEGER
DIM SHARED ghostOn AS INTEGER, muteOn AS INTEGER
DIM SHARED arsenalOn AS INTEGER, aiTier AS INTEGER
DIM SHARED calmOn AS INTEGER, animT AS LONG, lastCfg AS STRING
DIM SHARED seedOn AS INTEGER, seedBuf AS STRING
DIM SHARED diskBad AS INTEGER, mouseOff AS INTEGER
DIM SHARED cBg AS _UNSIGNED LONG, cDim AS _UNSIGNED LONG
DIM SHARED cMid AS _UNSIGNED LONG, cCore AS _UNSIGNED LONG
DIM SHARED cHi AS _UNSIGNED LONG, cGlow1 AS _UNSIGNED LONG
DIM SHARED cGlow2 AS _UNSIGNED LONG, cScan AS _UNSIGNED LONG
DIM SHARED cSil AS _UNSIGNED LONG, cSilEdge AS _UNSIGNED LONG

DIM SHARED sky(0 TO 639, 0 TO 399) AS _BYTE
DIM SHARED bgImg AS LONG, skyImg AS LONG, scanImg AS LONG
DIM SHARED bCount AS INTEGER, bX(1 TO 14) AS INTEGER
DIM SHARED bW(1 TO 14) AS INTEGER, bH(1 TO 14) AS INTEGER
DIM SHARED antX(1 TO 14) AS INTEGER, antH(1 TO 14) AS INTEGER
DIM SHARED wtX(1 TO 14) AS INTEGER, wtY(1 TO 14) AS INTEGER
DIM SHARED wtHit(1 TO 14) AS INTEGER
DIM SHARED dishX(1 TO 14) AS INTEGER, dishY(1 TO 14) AS INTEGER
DIM SHARED flagX AS INTEGER, flagY AS INTEGER

DIM SHARED pX(1 TO 2) AS INTEGER, pY(1 TO 2) AS INTEGER
DIM SHARED pAng(1 TO 2) AS INTEGER, pPwr(1 TO 2) AS INTEGER
DIM SHARED pLastA(1 TO 2) AS INTEGER, pLastP(1 TO 2) AS INTEGER
DIM SHARED pScore(1 TO 2) AS INTEGER, pHeavy(1 TO 2) AS INTEGER
DIM SHARED pRaid(1 TO 2) AS INTEGER, pZip(1 TO 2) AS INTEGER
DIM SHARED pPay(1 TO 2) AS INTEGER, pArmPose(1 TO 2) AS INTEGER
DIM SHARED statShots(1 TO 2) AS INTEGER, statDirect(1 TO 2) AS INTEGER
DIM SHARED statBest(1 TO 2) AS INTEGER, statCraters AS INTEGER

DIM SHARED wind AS INTEGER, curP AS INTEGER, roundNum AS INTEGER
DIM SHARED aiTurn AS INTEGER, hitP AS INTEGER, directHit AS INTEGER
DIM SHARED nearMiss AS INTEGER, missDist AS INTEGER, missSign AS INTEGER
DIM SHARED helpOn AS INTEGER, aimField AS INTEGER, numBuf AS STRING
DIM SHARED recN AS INTEGER, recLog(1 TO 96) AS STRING
DIM SHARED recLost AS INTEGER
DIM SHARED statusMsg AS STRING, statusTick AS INTEGER
DIM SHARED shakeT AS INTEGER, hitStop AS INTEGER
DIM SHARED waveX AS INTEGER, waveY AS INTEGER
DIM SHARED waveR AS INTEGER, waveMax AS INTEGER
DIM SHARED boomX AS INTEGER, boomY AS INTEGER
DIM SHARED boomT AS INTEGER, boomMaxR AS INTEGER
DIM SHARED popTxt AS STRING, popX AS INTEGER
DIM SHARED popY AS INTEGER, popT AS INTEGER

DIM SHARED starX(1 TO 55) AS INTEGER, starY(1 TO 55) AS INTEGER
DIM SHARED starP(1 TO 55) AS INTEGER, starBig(1 TO 55) AS INTEGER
DIM SHARED moteX(1 TO 36) AS DOUBLE, moteY(1 TO 36) AS DOUBLE

DIM SHARED ghX(1 TO 2, 1 TO 180) AS INTEGER
DIM SHARED ghY(1 TO 2, 1 TO 180) AS INTEGER
DIM SHARED ghN(1 TO 2) AS INTEGER

DIM SHARED spX(1 TO 48) AS DOUBLE, spY(1 TO 48) AS DOUBLE
DIM SHARED spVx(1 TO 48) AS DOUBLE, spVy(1 TO 48) AS DOUBLE
DIM SHARED spLife(1 TO 48) AS INTEGER

DIM SHARED shotAct(1 TO 3) AS INTEGER, shotBnc(1 TO 3) AS INTEGER
DIM SHARED shotX0(1 TO 3) AS DOUBLE, shotY0(1 TO 3) AS DOUBLE
DIM SHARED shotVx0(1 TO 3) AS DOUBLE, shotVy0(1 TO 3) AS DOUBLE
DIM SHARED shotT(1 TO 3) AS DOUBLE
DIM SHARED shotIx(1 TO 3) AS INTEGER, shotIy(1 TO 3) AS INTEGER
DIM SHARED shotR(1 TO 3) AS INTEGER
DIM SHARED trX(1 TO 3, 1 TO 26) AS INTEGER
DIM SHARED trY(1 TO 3, 1 TO 26) AS INTEGER
DIM SHARED trN(1 TO 3) AS INTEGER

DIM SHARED frameCnt AS LONG, gameState AS INTEGER
' gameState: 0=TITLE, 1=AIM, 2=FLIGHT, 3=ROUND_END, 4=MATCH_END
DIM SHARED stateTimer AS INTEGER, aiDelay AS INTEGER
DIM SHARED aiGoalA AS INTEGER, aiGoalP AS INTEGER
DIM SHARED mouseArmed AS INTEGER, demoT AS INTEGER

InitDefaults
LoadSettings
ParseArgs
lastCfg = Settings$
SCREEN _NEWIMAGE(SCRW, SCRH, 32)
_TITLE "qbarrage - rooftop floppy duel"
bgImg = _NEWIMAGE(SCRW, SCRH, 32)
skyImg = _NEWIMAGE(SCRW, SCRH, 32)
scanImg = _NEWIMAGE(SCRW, SCRH, 32)
ApplyPalette
BuildScanlines
SeedPrng matchSeed
InitAmbience
SeedPrng matchSeed
BuildSkyline

DO
    frameCnt = frameCnt + 1
    ' animT drives everything that blinks; reduced motion stops it
    IF calmOn THEN animT = 0 ELSE animT = animT + 1
    UpdateAmbience
    UpdateSparks
    IF shakeT > 0 THEN shakeT = shakeT - 1
    IF statusTick > 0 THEN statusTick = statusTick - 1
    IF boomT > 0 THEN boomT = boomT - 1
    IF popT > 0 THEN popT = popT - 1
    IF waveR > 0 THEN
        waveR = waveR + 3
        IF waveR > waveMax THEN waveR = 0
    END IF

    IF helpOn THEN
        StepHelp
    ELSE
        SELECT CASE gameState
            CASE 0: StepTitle
            CASE 1: StepAim
            CASE 2: StepFlight
            CASE 3: StepRoundEnd
            CASE 4: StepMatchEnd
        END SELECT
    END IF

    RenderFrame
    _DISPLAY
    IF Settings$ <> lastCfg THEN SaveSettings
    _LIMIT 60
LOOP

' A full or read-only disk must not stop the game
DiskTrouble:
diskBad = -1
RESUME NEXT

' === PART 1: INITIALIZATION, PALETTE, AND BACKDROP ===

SUB InitDefaults
    palMode = 0: scanOn = -1: ghostOn = -1: muteOn = 0
    arsenalOn = 0: aiTier = 2: demoT = 70: curP = 1
    matchSeed = (INT(TIMER * 100) MOD 89999) + 10000
    gameState = 0: calmOn = 0
END SUB

' Settings live in a small text file next to the program
FUNCTION Settings$ ()
    DIM s AS STRING
    s = "amber=" + _TRIM$(STR$(palMode)) + CHR$(10)
    s = s + "scanlines=" + _TRIM$(STR$(-scanOn)) + CHR$(10)
    s = s + "ghost=" + _TRIM$(STR$(-ghostOn)) + CHR$(10)
    s = s + "mute=" + _TRIM$(STR$(-muteOn)) + CHR$(10)
    s = s + "calm=" + _TRIM$(STR$(-calmOn)) + CHR$(10)
    s = s + "arsenal=" + _TRIM$(STR$(-arsenalOn)) + CHR$(10)
    Settings$ = s + "opponent=" + _TRIM$(STR$(aiTier)) + CHR$(10)
END FUNCTION

SUB SaveSettings
    DIM fh AS LONG
    lastCfg = Settings$
    ON ERROR GOTO DiskTrouble
    fh = FREEFILE
    OPEN CFG FOR OUTPUT AS #fh
    PRINT #fh, lastCfg;
    CLOSE #fh
    ON ERROR GOTO 0
END SUB

SUB LoadSettings
    DIM fh AS LONG, l AS STRING, p AS LONG, v AS INTEGER, n AS LONG
    IF _FILEEXISTS(CFG) = 0 THEN EXIT SUB
    ON ERROR GOTO DiskTrouble
    fh = FREEFILE
    OPEN CFG FOR BINARY AS #fh
    n = LOF(fh): IF n > 400 THEN n = 400
    l = SPACE$(n)
    GET #fh, , l
    CLOSE #fh
    ON ERROR GOTO 0
    l = CHR$(10) + LCASE$(l)
    ' Anything missing or out of range keeps its default
    v = ReadSetting%(l, "amber", 1): IF v >= 0 THEN palMode = v
    v = ReadSetting%(l, "scanlines", 1): IF v >= 0 THEN scanOn = -v
    v = ReadSetting%(l, "ghost", 1): IF v >= 0 THEN ghostOn = -v
    v = ReadSetting%(l, "mute", 1): IF v >= 0 THEN muteOn = -v
    v = ReadSetting%(l, "calm", 1): IF v >= 0 THEN calmOn = -v
    v = ReadSetting%(l, "arsenal", 1): IF v >= 0 THEN arsenalOn = -v
    v = ReadSetting%(l, "opponent", 3): IF v >= 0 THEN aiTier = v
END SUB

FUNCTION ReadSetting% (all AS STRING, nam AS STRING, top AS INTEGER)
    DIM p AS LONG, v AS INTEGER, after AS STRING
    ReadSetting% = -1
    p = INSTR(all, CHR$(10) + nam + "=")
    IF p = 0 THEN EXIT FUNCTION
    p = p + LEN(nam) + 2
    v = INSTR("0123456789", MID$(all, p, 1)) - 1
    after = MID$(all, p + 1, 1)
    IF p > LEN(all) OR after > CHR$(32) THEN EXIT FUNCTION
    IF v >= 0 AND v <= top THEN ReadSetting% = v
END FUNCTION

SUB ParseArgs
    DIM i AS LONG, a AS STRING
    FOR i = 1 TO _COMMANDCOUNT
        a = LCASE$(COMMAND$(i))
        IF a = "--amber" THEN palMode = 1
        IF a = "--green" THEN palMode = 0
        IF a = "--mute" THEN muteOn = -1
        IF a = "--calm" THEN calmOn = -1
        IF a = "--arsenal" THEN arsenalOn = -1
        IF a = "--seed" AND i < _COMMANDCOUNT THEN
            matchSeed = VAL(COMMAND$(i + 1))
            IF matchSeed <= 0 THEN matchSeed = 1337
        END IF
    NEXT i
END SUB

SUB ApplyPalette
    IF palMode = 0 THEN
        cBg = _RGBA32(2, 9, 4, 255)
        cSil = _RGBA32(5, 22, 10, 255)
        cSilEdge = _RGBA32(9, 40, 18, 255)
        cDim = _RGBA32(11, 56, 25, 255)
        cMid = _RGBA32(24, 146, 62, 255)
        cCore = _RGBA32(56, 248, 110, 255)
        cHi = _RGBA32(182, 255, 204, 255)
        cGlow1 = _RGBA32(56, 248, 110, 56)
        cGlow2 = _RGBA32(56, 248, 110, 22)
    ELSE
        cBg = _RGBA32(9, 5, 1, 255)
        cSil = _RGBA32(24, 14, 2, 255)
        cSilEdge = _RGBA32(42, 24, 4, 255)
        cDim = _RGBA32(66, 39, 4, 255)
        cMid = _RGBA32(166, 102, 8, 255)
        cCore = _RGBA32(255, 178, 18, 255)
        cHi = _RGBA32(255, 232, 152, 255)
        cGlow1 = _RGBA32(255, 178, 18, 56)
        cGlow2 = _RGBA32(255, 178, 18, 22)
    END IF
    cScan = _RGBA32(0, 0, 0, 52)
    IF bgImg < -1 THEN BuildBackdrop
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

SUB BuildBackdrop
    DIM oldD AS LONG, y AS INTEGER, t AS DOUBLE
    DIM r AS INTEGER, g AS INTEGER, b AS INTEGER
    DIM bx AS INTEGER, bw AS INTEGER, bh AS INTEGER, k AS INTEGER
    DIM wx AS INTEGER, wy AS INTEGER
    oldD = _DEST
    _DEST bgImg
    ' Subtle warm phosphor horizon haze
    FOR y = 0 TO SCRH - 1
        t = (y / SCRH)
        t = t * t
        IF palMode = 0 THEN
            r = 2 + INT(t * 5): g = 8 + INT(t * 20): b = 4 + INT(t * 9)
        ELSE
            r = 8 + INT(t * 22): g = 4 + INT(t * 13): b = 1 + INT(t * 2)
        END IF
        LINE (0, y)-(SCRW - 1, y), _RGBA32(r, g, b, 255)
    NEXT y

    ' Pixel crescent moon with seamless outer phosphor halo
    DIM mx AS INTEGER, my AS INTEGER, mBg AS _UNSIGNED LONG
    mx = 516: my = 76
    IF palMode = 0 THEN
        mBg = _RGBA32(2, 9, 4, 255)
    ELSE
        mBg = _RGBA32(9, 5, 1, 255)
    END IF
    GlowDisc mx, my, 11, cHi
    GlowDisc mx + 5, my - 3, 10, mBg
    GlowDisc mx - 2, my + 1, 22, cGlow2
    GlowDisc mx - 2, my + 1, 14, cGlow1

    ' Distant parallax background skyline silhouette
    bx = 0
    FOR k = 1 TO 17
        bw = 26 + ((k * 19 + matchSeed) MOD 28)
        bh = 105 + ((k * 47 + matchSeed * 3) MOD 155)
        LINE (bx, SCRH - bh)-(bx + bw - 1, SCRH - 1), cSil, BF
        LINE (bx, SCRH - bh)-(bx + bw - 1, SCRH - bh), cSilEdge
        LINE (bx, SCRH - bh)-(bx, SCRH - 1), cSilEdge
        FOR wy = SCRH - bh + 8 TO SCRH - 22 STEP 10
            FOR wx = bx + 4 TO bx + bw - 6 STEP 7
                IF ((wx * 7 + wy * 13 + k) MOD 11) < 3 THEN
                    PSET (wx, wy), cSilEdge
                END IF
            NEXT wx
        NEXT wy
        bx = bx + bw - 2
        IF bx >= SCRW THEN EXIT FOR
    NEXT k
    _DEST oldD
END SUB

' === PORTABLE 32-BIT LCG PRNG (docs/math.md 1.8) ===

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

' === SKYLINE ARCHITECTURE AND AMBIENCE ===

SUB InitAmbience
    DIM i AS INTEGER
    FOR i = 1 TO 55
        starX(i) = RandRange%(6, SCRW - 7)
        starY(i) = RandRange%(32, 200)
        starP(i) = RandRange%(0, 120)
        starBig(i) = 0
        IF RandRange%(0, 99) < 22 THEN starBig(i) = -1
    NEXT i
    FOR i = 1 TO 36
        moteX(i) = RandRange%(0, SCRW - 1)
        moteY(i) = RandRange%(34, 260)
    NEXT i
END SUB

SUB BuildSkyline
    DIM x AS INTEGER, y AS INTEGER, bx AS INTEGER
    DIM bw AS INTEGER, bh AS INTEGER, i AS INTEGER
    DIM wx AS INTEGER, wy AS INTEGER, style AS INTEGER
    DIM wStepX AS INTEGER, wStepY AS INTEGER, wW AS INTEGER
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
        bh = RandRange%(88, 224)
        bCount = bCount + 1
        bX(bCount) = bx: bW(bCount) = bw: bH(bCount) = bh
        antX(bCount) = 0: antH(bCount) = 0
        wtX(bCount) = 0: wtY(bCount) = 0: wtHit(bCount) = 0
        dishX(bCount) = 0: dishY(bCount) = 0

        style = RandRange%(0, 3)
        FOR x = bx TO bx + bw - 1
            FOR y = 0 TO bh - 1
                IF x = bx OR x = bx + bw - 1 OR y = bh - 1 THEN
                    sky(x, y) = 3
                ELSEIF y = bh - 2 THEN
                    sky(x, y) = 3
                ELSE
                    sky(x, y) = 1
                END IF
            NEXT y
        NEXT x

        ' Architectural window rhythm per building style
        IF style = 2 THEN
            wStepX = 12: wStepY = 10: wW = 7
        ELSEIF style = 3 THEN
            wStepX = 9: wStepY = 14: wW = 3
        ELSE
            wStepX = 10: wStepY = 12: wW = 4
        END IF
        FOR wy = 14 TO bh - 16 STEP wStepY
            IF style = 3 AND ((wy \ wStepY) MOD 4) = 0 THEN _CONTINUE
            FOR wx = bx + 6 TO bx + bw - 8 - wW STEP wStepX
                IF RandRange%(0, 99) < 56 THEN
                    FOR x = wx TO wx + wW
                        FOR y = wy TO wy + 6
                            IF x < bx + bw - 2 AND y < bh - 4 THEN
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
    pX(1) = bX(b1) + bW(b1) \ 2: pY(1) = bH(b1)
    pX(2) = bX(b2) + bW(b2) \ 2: pY(2) = bH(b2)

    ' Art-deco setbacks, water towers, dishes, antennas, windsock
    flagX = 0: flagY = 0
    DIM midB AS INTEGER: midB = bCount \ 2
    FOR i = 1 TO bCount
        IF i <> b1 AND i <> b2 THEN
            IF i = midB THEN
                flagX = bX(i) + bW(i) \ 2: flagY = bH(i)
            ELSE
                DIM prop AS INTEGER: prop = RandRange%(0, 99)
                IF prop < 28 AND bH(i) < 205 AND bW(i) >= 48 THEN
                    AddCrownSetback bX(i), bW(i), bH(i)
                ELSEIF prop < 58 AND bW(i) >= 48 THEN
                    wtX(i) = bX(i) + bW(i) \ 2: wtY(i) = bH(i)
                    DrawWaterTowerToSky wtX(i), wtY(i)
                ELSEIF prop < 78 THEN
                    dishX(i) = bX(i) + bW(i) \ 2: dishY(i) = bH(i)
                    DrawDishToSky dishX(i), dishY(i)
                ELSE
                    antX(i) = bX(i) + bW(i) \ 2
                    antH(i) = RandRange%(18, 32)
                    FOR y = bH(i) TO bH(i) + antH(i)
                        IF y < SCRH - 36 THEN sky(antX(i), y) = 3
                    NEXT y
                END IF
            END IF
        END IF
    NEXT i

    BuildBackdrop
    RedrawSkyImage 0, 0, SCRW - 1, SCRH - 1
END SUB

SUB AddCrownSetback (bx AS INTEGER, bw AS INTEGER, bh AS INTEGER)
    DIM x AS INTEGER, y AS INTEGER, cw AS INTEGER, cx AS INTEGER
    cw = bw - 16: cx = bx + 8
    FOR y = bh TO bh + 14
        IF y < SCRH - 42 THEN
            FOR x = cx TO cx + cw - 1
                IF x = cx OR x = cx + cw - 1 OR y = bh + 14 THEN
                    sky(x, y) = 3
                ELSE
                    sky(x, y) = 1
                END IF
            NEXT x
        END IF
    NEXT y
    FOR x = cx + 4 TO cx + cw - 6 STEP 8
        IF bh + 8 < SCRH - 44 THEN
            sky(x, bh + 4) = 2: sky(x + 1, bh + 4) = 2
            sky(x, bh + 5) = 2: sky(x + 1, bh + 5) = 2
            sky(x, bh + 6) = 2: sky(x + 1, bh + 6) = 2
        END IF
    NEXT x
END SUB

SUB DrawWaterTowerToSky (cx AS INTEGER, cy AS INTEGER)
    DIM x AS INTEGER, y AS INTEGER, half AS INTEGER
    FOR y = cy TO cy + 5
        IF y < SCRH - 42 THEN
            sky(cx - 5, y) = 3: sky(cx + 5, y) = 3
        END IF
    NEXT y
    FOR y = cy + 6 TO cy + 16
        IF y < SCRH - 42 THEN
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
        IF cy + 17 + y < SCRH - 42 THEN
            FOR x = cx - half TO cx + half
                sky(x, cy + 17 + y) = 3
            NEXT x
        END IF
    NEXT y
END SUB

SUB DrawDishToSky (cx AS INTEGER, cy AS INTEGER)
    DIM k AS INTEGER
    FOR k = 0 TO 7
        IF cy + k < SCRH - 42 THEN sky(cx, cy + k) = 3
    NEXT k
    FOR k = -5 TO 5
        IF cy + 8 + ABS(k) \ 2 < SCRH - 42 THEN
            sky(cx + k, cy + 8 + ABS(k) \ 2) = 3
        END IF
    NEXT k
    IF cy + 12 < SCRH - 42 THEN sky(cx, cy + 12) = 2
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

' === PART 2: MATCH FLOW, BALLISTICS, AND 4-CONNECTED WALK ===

SUB StartMatch
    pScore(1) = 0: pScore(2) = 0
    pHeavy(1) = 2: pHeavy(2) = 2
    pRaid(1) = 1: pRaid(2) = 1
    pZip(1) = 1: pZip(2) = 1
    pPay(1) = 1: pPay(2) = 1
    pAng(1) = 45: pPwr(1) = 55
    pAng(2) = 45: pPwr(2) = 55
    pLastA(1) = 0: pLastP(1) = 0
    pLastA(2) = 0: pLastP(2) = 0
    statShots(1) = 0: statShots(2) = 0
    statDirect(1) = 0: statDirect(2) = 0
    statBest(1) = 999: statBest(2) = 999
    statCraters = 0
    roundNum = 0: recN = 0: recLost = 0: helpOn = 0
    SeedPrng matchSeed
    StartRound
END SUB

SUB ClearShots
    DIM i AS INTEGER
    FOR i = 1 TO 3
        shotAct(i) = 0: trN(i) = 0: shotBnc(i) = 0
    NEXT i
    boomT = 0: popT = 0: waveR = 0: shakeT = 0: hitStop = 0
END SUB

SUB StartRound
    ClearShots
    roundNum = roundNum + 1
    ' Each round has its own seed, so throws cannot change a skyline
    SeedPrng matchSeed + (roundNum - 1) * 100003
    BuildSkyline
    wind = RandRange%(-MAXWIND, MAXWIND)
    curP = ((roundNum - 1) MOD 2) + 1
    aiTurn = 0: hitP = 0
    ghN(1) = 0: ghN(2) = 0
    pArmPose(1) = 0: pArmPose(2) = 0
    IF NOT arsenalOn THEN pPay(1) = 1: pPay(2) = 1
    DIM wDesc AS STRING
    IF ABS(wind) < 12 THEN
        wDesc = "CALM NIGHT"
    ELSEIF ABS(wind) < 35 THEN
        wDesc = "CROSSWIND"
    ELSE
        wDesc = "ROOFTOP GALE"
    END IF
    SetStatus "ROUND " + _TRIM$(STR$(roundNum)) + " - " + wDesc
    SndModem
    EnterAim
END SUB

SUB EnterAim
    gameState = 1
    aiDelay = 0: mouseArmed = 0: mouseOff = -1
    aimField = 0: numBuf = ""
    directHit = 0: nearMiss = 0
    missDist = 999: missSign = 0
    IF aiTier > 0 AND curP = 2 THEN
        ComputeAiShot aiGoalA, aiGoalP
        aiDelay = 34
    END IF
END SUB

SUB SetStatus (msg AS STRING)
    statusMsg = msg: statusTick = 220
END SUB

SUB SpawnPopup (wx AS INTEGER, wy AS INTEGER, msg AS STRING)
    popX = wx: popY = wy: popTxt = msg: popT = 75
END SUB

SUB LaunchFloppy (p AS INTEGER, ang AS INTEGER, _
    pwr AS INTEGER, pay AS INTEGER)
    DIM i AS INTEGER, cnt AS INTEGER, a AS INTEGER
    DIM rad AS INTEGER, bnc AS INTEGER, s AS DOUBLE, v AS DOUBLE
    DIM arad AS DOUBLE
    pLastA(p) = ang: pLastP(p) = pwr
    pArmPose(p) = 20: ghN(p) = 0
    IF gameState > 0 THEN statShots(p) = statShots(p) + 1
    bnc = 0
    IF pay = 4 AND pZip(p) > 0 THEN
        pZip(p) = pZip(p) - 1: cnt = 1: rad = 14: bnc = 1
    ELSEIF pay = 3 AND pRaid(p) > 0 THEN
        pRaid(p) = pRaid(p) - 1: cnt = 3: rad = 8
    ELSEIF pay = 2 AND pHeavy(p) > 0 THEN
        pHeavy(p) = pHeavy(p) - 1: cnt = 1: rad = 18
    ELSE
        cnt = 1: rad = 12
    END IF
    IF pPay(p) = 2 AND pHeavy(p) = 0 THEN pPay(p) = 1
    IF pPay(p) = 3 AND pRaid(p) = 0 THEN pPay(p) = 1
    IF pPay(p) = 4 AND pZip(p) = 0 THEN pPay(p) = 1

    IF gameState > 0 AND recN < 96 THEN
        DIM pTag AS STRING
        IF bnc = 1 THEN
            pTag = "ZIP"
        ELSEIF cnt = 3 THEN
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
    ELSEIF gameState > 0 THEN
        recLost = recLost + 1
    END IF

    FOR i = 1 TO 3
        shotAct(i) = 0: trN(i) = 0: shotBnc(i) = 0
    NEXT i
    IF p = 1 THEN s = 1.0# ELSE s = -1.0#
    v = VMAX * pwr / 100.0#
    FOR i = 1 TO cnt
        a = ang
        IF cnt = 3 THEN a = ang + (i - 2) * 4
        IF a < 1 THEN a = 1
        IF a > 89 THEN a = 89
        arad = a * PI / 180.0#
        shotAct(i) = -1: shotBnc(i) = bnc
        shotX0(i) = pX(p) + s * 9.0#
        shotY0(i) = pY(p) + 15.0#
        shotVx0(i) = s * v * COS(arad)
        shotVy0(i) = v * SIN(arad)
        shotT(i) = 0.0#
        shotIx(i) = INT(shotX0(i) + 0.5#)
        shotIy(i) = INT(shotY0(i) + 0.5#)
        shotR(i) = rad
    NEXT i
    SndThrow
    IF gameState > 0 THEN gameState = 2
END SUB

FUNCTION CheckHitPixel% (ix AS INTEGER, iy AS INTEGER)
    DIM q AS INTEGER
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
    IF sky(ix, iy) > 0 THEN CheckHitPixel% = 4 ELSE CheckHitPixel% = 0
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
    statCraters = statCraters + 1
    RedrawSkyImage xc - rad - 2, yc - rad - 2, _
        xc + rad + 2, yc + rad + 2
    CheckPropSplash xc, yc, rad
END SUB

SUB CheckPropSplash (xc AS INTEGER, yc AS INTEGER, rad AS INTEGER)
    DIM i AS INTEGER, dx AS LONG, dy AS LONG
    FOR i = 1 TO bCount
        IF wtX(i) > 0 AND wtHit(i) = 0 THEN
            dx = wtX(i) - xc: dy = (wtY(i) + 12) - yc
            IF dx * dx + dy * dy <= CLNG(rad + 14) * (rad + 14) THEN
                wtHit(i) = -1
                SpawnPopup wtX(i), wtY(i) + 26, "WATER TOWER!"
            END IF
        END IF
    NEXT i
END SUB

FUNCTION BlastHitsPlayer% (xc AS INTEGER, yc AS INTEGER, rad AS INTEGER)
    DIM q AS INTEGER, dx AS LONG, dy AS LONG, lim AS LONG
    lim = CLNG(rad + 4) * CLNG(rad + 4)
    FOR q = 1 TO 2
        dx = pX(q) - xc: dy = (pY(q) + 8) - yc
        IF dx * dx + dy * dy <= lim THEN
            BlastHitsPlayer% = q: EXIT FUNCTION
        END IF
    NEXT q
    BlastHitsPlayer% = 0
END FUNCTION

SUB WalkChord4 (idx AS INTEGER, tx AS INTEGER, ty AS INTEGER)
    ' Exact 4-connected DDA pixel walk (docs/math.md 1.3 & 1.6)
    DIM cx AS INTEGER, cy AS INTEGER, dx AS LONG, dy AS LONG
    DIM sx AS INTEGER, sy AS INTEGER, prevX AS INTEGER, prevY AS INTEGER
    DIM tMaxX AS DOUBLE, tMaxY AS DOUBLE
    DIM tDX AS DOUBLE, tDY AS DOUBLE
    DIM h AS INTEGER, stepX AS INTEGER
    cx = shotIx(idx): cy = shotIy(idx)
    dx = ABS(tx - cx): dy = ABS(ty - cy)
    IF tx > cx THEN sx = 1 ELSE sx = -1
    IF ty > cy THEN sy = 1 ELSE sy = -1
    IF dx = 0 THEN tDX = 1E9 ELSE tDX = 1.0# / dx
    IF dy = 0 THEN tDY = 1E9 ELSE tDY = 1.0# / dy
    tMaxX = tDX * 0.5#: tMaxY = tDY * 0.5#

    DO WHILE cx <> tx OR cy <> ty
        prevX = cx: prevY = cy
        IF tMaxX < tMaxY THEN
            cx = cx + sx: tMaxX = tMaxX + tDX: stepX = -1
        ELSE
            cy = cy + sy: tMaxY = tMaxY + tDY: stepX = 0
        END IF
        h = CheckHitPixel%(cx, cy)
        IF h > 0 THEN
            ' ZIP Skipper elastic bounce off skyline (docs/math.md)
            IF h = 4 AND shotBnc(idx) > 0 THEN
                DIM vx AS DOUBLE, vy AS DOUBLE
                vx = shotVx0(idx) + wind * shotT(idx)
                vy = shotVy0(idx) - GRAV * shotT(idx)
                shotBnc(idx) = 0
                shotX0(idx) = prevX: shotY0(idx) = prevY
                IF stepX THEN
                    shotVx0(idx) = -vx * BOUNCE_E
                    shotVy0(idx) = vy * BOUNCE_E
                ELSE
                    shotVx0(idx) = vx * BOUNCE_E
                    shotVy0(idx) = -vy * BOUNCE_E
                END IF
                shotT(idx) = 0.0#
                shotIx(idx) = prevX: shotIy(idx) = prevY
                SpawnSparks prevX, prevY, 16
                SpawnPopup prevX, prevY + 14, "SKIP!"
                SndBounce
                EXIT SUB
            END IF

            shotIx(idx) = cx: shotIy(idx) = cy
            shotAct(idx) = 0
            IF h = 3 THEN
                IF gameState > 0 THEN
                    SetStatus "DISK LOST IN DEEP SPACE (TRACK 81)"
                END IF
            ELSE
                CarveCrater cx, cy, shotR(idx)
                SpawnBoom cx, cy, shotR(idx)
                IF gameState > 0 THEN
                    RecordImpactTelemetry cx, cy, h, shotR(idx)
                END IF
            END IF
            EXIT SUB
        END IF
    LOOP
    shotIx(idx) = tx: shotIy(idx) = ty
END SUB

SUB RecordImpactTelemetry (cx AS INTEGER, cy AS INTEGER, _
    h AS INTEGER, rad AS INTEGER)
    ' If a burst hits both rooftops, the thrower gets the point
    DIM won AS INTEGER
    won = (hitP = 3 - curP)
    IF h = 1 OR h = 2 THEN
        IF NOT won THEN hitP = h: directHit = -1
        IF h <> curP THEN statDirect(curP) = statDirect(curP) + 1
        SpawnPopup cx, cy + 16, "DIRECT HIT!"
        EXIT SUB
    END IF
    h = BlastHitsPlayer%(cx, cy, rad)
    IF h > 0 THEN
        IF NOT won AND hitP <> h THEN hitP = h: directHit = 0
        SpawnPopup cx, cy + 16, "SPLASH KO!"
        EXIT SUB
    END IF
    DIM opp AS INTEGER, d AS INTEGER, s AS INTEGER
    opp = 3 - curP
    IF curP = 1 THEN s = 1 ELSE s = -1
    d = INT(SQR(CLNG(pX(opp) - cx) * (pX(opp) - cx) + _
        CLNG(pY(opp) + 8 - cy) * (pY(opp) + 8 - cy)))
    IF d < missDist THEN
        missDist = d
        missSign = SGN(s * (cx - pX(opp)))
    END IF
    IF d < statBest(curP) THEN statBest(curP) = d
    IF d <= 28 THEN nearMiss = -1
END SUB

SUB SpawnSparks (xc AS INTEGER, yc AS INTEGER, count AS INTEGER)
    DIM i AS INTEGER, ang AS DOUBLE, spd AS DOUBLE, n AS INTEGER
    IF calmOn THEN EXIT SUB
    n = 0
    FOR i = 1 TO 48
        IF spLife(i) <= 0 THEN
            ' RND, not Next15&: looks must never move the match dice
            ang = RND * 2.0# * PI
            spd = 24.0# + RND * 108.0#
            spX(i) = xc: spY(i) = yc
            spVx(i) = COS(ang) * spd: spVy(i) = SIN(ang) * spd
            spLife(i) = 16 + INT(RND * 25)
            n = n + 1
            IF n >= count THEN EXIT FOR
        END IF
    NEXT i
END SUB

SUB SpawnBoom (xc AS INTEGER, yc AS INTEGER, rad AS INTEGER)
    SndBoom
    IF calmOn THEN EXIT SUB
    shakeT = 13: hitStop = 3
    waveX = xc: waveY = yc: waveR = 3: waveMax = rad * 2 + 16
    boomX = xc: boomY = yc: boomT = 22: boomMaxR = rad + 6
    SpawnSparks xc, yc, 40
END SUB

' === PART 3: BUILT-IN 3-TIER SYSOP AI (docs/math.md 1.7) ===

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
    x0 = pX(2) - 9.0#: y0 = pY(2) + 15.0#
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
        ' No clear arc: a new angle each turn digs a way through
        FOR aOff = 1 TO 12
            bestA = RandRange%(30, 82)
            bestP = SolvePower#(x0, y0, xt, yt, -1.0#, wind, bestA)
            IF bestP >= 10.0# AND bestP <= 100.0# THEN EXIT FOR
            bestP = 100.0#
        NEXT aOff
    END IF

    DIM eA0 AS DOUBLE, eP0 AS DOUBLE, dec AS DOUBLE, sc AS DOUBLE
    IF aiTier = 1 THEN
        eA0 = 10.0#: eP0 = 14.0#: dec = 0.8#
    ELSEIF aiTier = 2 THEN
        eA0 = 6.0#: eP0 = 8.0#: dec = 0.65#
    ELSE
        eA0 = 2.5#: eP0 = 3.5#: dec = 0.5#
    END IF
    sc = dec ^ aiTurn: aiTurn = aiTurn + 1
    outA = INT(bestA + ((Next15& / 16383.5#) - 1.0#) * eA0 * sc + 0.5#)
    outP = INT(bestP + ((Next15& / 16383.5#) - 1.0#) * eP0 * sc + 0.5#)
    IF outA < 5 THEN outA = 5
    IF outA > 88 THEN outA = 88
    IF outP < 8 THEN outP = 8
    IF outP > 100 THEN outP = 100
END SUB

' === PART 4: PROCEDURAL _SNDRAW RETRO SYNTH AUDIO ===

SUB SndModem
    IF muteOn THEN EXIT SUB
    DIM i AS LONG, n AS LONG, f AS DOUBLE, s AS SINGLE
    n = 9600
    FOR i = 0 TO n
        IF i < 2400 THEN
            f = 1070.0#
        ELSEIF i < 5200 THEN
            f = 2225.0# + SIN(i * 0.08#) * 180.0#
        ELSE
            f = 1650.0# + ((i \ 140) MOD 2) * 350.0#
        END IF
        s = SIN(2.0# * PI * f * i / _SNDRATE) * 0.13 * (1.0# - i / n)
        _SNDRAW s
    NEXT i
END SUB

SUB SndTick
    IF muteOn OR _SNDRAWLEN > 0.08 THEN EXIT SUB
    DIM i AS LONG, s AS SINGLE
    FOR i = 0 TO 220
        s = SIN(2.0# * PI * 1400.0# * i / _SNDRATE) * 0.08
        _SNDRAW s * (1.0# - i / 220.0#)
    NEXT i
END SUB

SUB SndThrow
    IF muteOn THEN EXIT SUB
    DIM i AS LONG, n AS LONG, f AS DOUBLE, s AS SINGLE
    n = 5200
    FOR i = 0 TO n
        f = 280.0# + 480.0# * (i / n) + SIN(i * 0.04#) * 35.0#
        s = SIN(2.0# * PI * f * i / _SNDRATE) * 0.16 * (1.0# - i / n)
        _SNDRAW s
    NEXT i
END SUB

SUB SndBounce
    IF muteOn THEN EXIT SUB
    DIM i AS LONG, n AS LONG, f AS DOUBLE, s AS SINGLE
    n = 3400
    FOR i = 0 TO n
        f = 540.0# + 460.0# * (i / n)
        s = SIN(2.0# * PI * f * i / _SNDRATE) * 0.18
        _SNDRAW s * EXP(-4.0# * i / n)
    NEXT i
END SUB

SUB SndBoom
    IF muteOn THEN EXIT SUB
    DIM i AS LONG, n AS LONG, env AS DOUBLE, nz AS DOUBLE
    DIM lfsr AS LONG, s AS SINGLE, bassF AS DOUBLE, lp AS DOUBLE
    n = 12800: lfsr = 21845: lp = 0.0#
    FOR i = 0 TO n
        lfsr = (lfsr * 1103515245& + 12345&) AND 32767&
        nz = (lfsr / 16383.5#) - 1.0#
        lp = lp * 0.72# + nz * 0.28#
        bassF = 130.0# - 98.0# * (i / n)
        env = EXP(-4.8# * i / n)
        s = (lp * 0.58# + SIN(2.0# * PI * bassF * i / _SNDRATE) * 0.42#)
        _SNDRAW s * env * 0.28#
    NEXT i
END SUB

SUB SndWin
    IF muteOn THEN EXIT SUB
    DIM k AS INTEGER, i AS LONG, n AS LONG, f AS DOUBLE, s AS SINGLE
    n = 3200
    FOR k = 1 TO 5
        IF k = 1 THEN f = 440.0#
        IF k = 2 THEN f = 554.37#
        IF k = 3 THEN f = 659.25#
        IF k = 4 THEN f = 880.0#
        IF k = 5 THEN f = 1108.73#
        FOR i = 0 TO n
            s = SIN(2.0# * PI * f * i / _SNDRATE) * 0.15
            s = s * (1.0# - i / n)
            _SNDRAW s
        NEXT i
    NEXT k
END SUB

' === PART 5: CONTROLS AND GAME STATE UPDATES ===

SUB HandleGlobalKeys (k AS LONG)
    IF k = 112 OR k = 80 THEN palMode = 1 - palMode: ApplyPalette
    IF k = 99 OR k = 67 THEN scanOn = NOT scanOn
    IF k = 103 OR k = 71 THEN ghostOn = NOT ghostOn
    IF k = 109 OR k = 77 THEN muteOn = NOT muteOn
    IF k = 102 OR k = 70 THEN
        calmOn = NOT calmOn
        IF calmOn THEN SetStatus "REDUCED MOTION" _
            ELSE SetStatus "FULL MOTION"
    END IF
    IF k = 104 OR k = 72 OR k = 63 THEN helpOn = NOT helpOn
    IF k = 34048 THEN
        IF _FULLSCREEN = 0 THEN
            _FULLSCREEN _SQUAREPIXELS
        ELSE
            _FULLSCREEN _OFF
        END IF
    END IF
END SUB

FUNCTION NextKey& ()
    ' The next key in play. Shared keys and Esc work in every state.
    DIM k AS LONG
    k = _KEYHIT
    IF k <> 0 THEN HandleGlobalKeys k
    IF k = 27 THEN ClearShots: gameState = 0
    NextKey& = k
END FUNCTION

SUB StepHelp
    ' The game waits while the help box is open
    DIM k AS LONG
    DO WHILE helpOn
        k = _KEYHIT
        IF k = 0 THEN EXIT DO
        IF k = 27 THEN helpOn = 0 ELSE HandleGlobalKeys k
    LOOP
    DO WHILE _MOUSEINPUT: LOOP
    mouseArmed = 0: mouseOff = -1
END SUB

SUB StepTitle
    ' Live attract-mode background floppies arcing across the skyline
    demoT = demoT - 1
    IF demoT <= 0 AND shotAct(1) = 0 AND NOT calmOn THEN
        DIM dp AS INTEGER, da AS INTEGER, dpw AS INTEGER
        dp = ((frameCnt \ 120) MOD 2) + 1
        da = 42 + (frameCnt MOD 22): dpw = 54 + (frameCnt MOD 26)
        DIM oldMute AS INTEGER: oldMute = muteOn: muteOn = -1
        LaunchFloppy dp, da, dpw, 1
        muteOn = oldMute: demoT = 150
    END IF
    IF shotAct(1) THEN AdvanceShots

    DIM k AS LONG
    DO
        k = _KEYHIT
        IF k = 0 THEN EXIT DO
        IF seedOn THEN TypeSeed k: _CONTINUE
        HandleGlobalKeys k
        IF helpOn THEN EXIT DO
        IF k = 101 OR k = 69 THEN seedOn = -1: seedBuf = ""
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
        IF k = 27 THEN SYSTEM 0
    LOOP
    DO WHILE _MOUSEINPUT: LOOP
END SUB

SUB TypeSeed (k AS LONG)
    IF k >= 48 AND k <= 57 AND LEN(seedBuf) < 5 THEN
        seedBuf = seedBuf + CHR$(k)
    ELSEIF k = 8 AND LEN(seedBuf) > 0 THEN
        seedBuf = LEFT$(seedBuf, LEN(seedBuf) - 1)
    ELSEIF k = 27 THEN
        seedOn = 0
    ELSEIF k = 13 THEN
        seedOn = 0
        IF VAL(seedBuf) > 0 THEN
            matchSeed = VAL(seedBuf)
            SeedPrng matchSeed
            BuildSkyline
        END IF
    END IF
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
                ELSEIF aiTurn = 2 AND pZip(2) > 0 THEN
                    aiPay = 4
                END IF
            END IF
            LaunchFloppy 2, pAng(2), pPwr(2), aiPay
        END IF
        DO WHILE NextKey& <> 0: LOOP
        DO WHILE _MOUSEINPUT: LOOP
        EXIT SUB
    END IF

    DIM k AS LONG, stp AS INTEGER, fireNow AS INTEGER
    stp = 2
    IF _KEYDOWN(100304) OR _KEYDOWN(100303) THEN stp = 1
    fireNow = 0

    DO
        k = NextKey&
        IF k = 0 THEN EXIT DO
        IF helpOn OR gameState = 0 THEN EXIT SUB
        IF k = 19200 OR k = 97 OR k = 65 THEN
            numBuf = "": aimField = 0: SndTick
            IF curP = 1 THEN
                pAng(curP) = pAng(curP) + stp
            ELSE
                pAng(curP) = pAng(curP) - stp
            END IF
        END IF
        IF k = 19712 OR k = 100 OR k = 68 THEN
            numBuf = "": aimField = 0: SndTick
            IF curP = 1 THEN
                pAng(curP) = pAng(curP) - stp
            ELSE
                pAng(curP) = pAng(curP) + stp
            END IF
        END IF
        IF k = 18432 OR k = 119 OR k = 87 THEN
            numBuf = "": aimField = 1: SndTick
            pPwr(curP) = pPwr(curP) + stp
        END IF
        IF k = 20480 OR k = 115 OR k = 83 THEN
            numBuf = "": aimField = 1: SndTick
            pPwr(curP) = pPwr(curP) - stp
        END IF
        IF k = 9 THEN aimField = 1 - aimField: numBuf = "": SndTick
        IF k = 8 AND LEN(numBuf) > 0 THEN
            numBuf = LEFT$(numBuf, LEN(numBuf) - 1)
            ApplyNumBuf: SndTick
        END IF
        IF k >= 48 AND k <= 57 THEN TypeDigit CHR$(k): SndTick
        IF arsenalOn THEN
            IF k = 122 OR k = 90 THEN pPay(curP) = 1: SndTick
            IF (k = 120 OR k = 88) AND pHeavy(curP) > 0 THEN
                pPay(curP) = 2: SndTick
            END IF
            IF (k = 118 OR k = 86) AND pRaid(curP) > 0 THEN
                pPay(curP) = 3: SndTick
            END IF
            IF (k = 98 OR k = 66) AND pZip(curP) > 0 THEN
                pPay(curP) = 4: SndTick
            END IF
        END IF
        IF k = 13 OR k = 32 THEN fireNow = -1
    LOOP

    DIM mx AS INTEGER, my AS INTEGER, dx AS DOUBLE, dy AS DOUBLE
    DIM s AS DOUBLE, angD AS DOUBLE, dist AS DOUBLE
    IF curP = 1 THEN s = 1.0# ELSE s = -1.0#
    DO WHILE _MOUSEINPUT
        IF _MOUSEWHEEL <> 0 THEN
            pPwr(curP) = pPwr(curP) - _MOUSEWHEEL * 3
        END IF
        ' A right click cancels until the left button is let go
        IF _MOUSEBUTTON(2) THEN mouseArmed = 0: mouseOff = -1
        IF _MOUSEBUTTON(1) = 0 THEN mouseOff = 0
        IF _MOUSEBUTTON(1) AND NOT mouseOff THEN
            numBuf = ""
            mx = _MOUSEX: my = _MOUSEY
            dx = s * (mx - pX(curP))
            dy = (SCRH - 1 - my) - (pY(curP) + 15)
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

SUB AdvanceShots
    DIM i AS INTEGER, j AS INTEGER, nx AS DOUBLE, ny AS DOUBLE
    DIM tx AS INTEGER, ty AS INTEGER
    FOR i = 1 TO 3
        IF shotAct(i) THEN
            shotT(i) = shotT(i) + DT
            IF shotT(i) > 15.0# THEN shotAct(i) = 0: _CONTINUE
            nx = shotX0(i) + shotVx0(i) * shotT(i) + _
                0.5# * wind * shotT(i) * shotT(i)
            ny = shotY0(i) + shotVy0(i) * shotT(i) - _
                0.5# * GRAV * shotT(i) * shotT(i)
            tx = INT(nx + 0.5#): ty = INT(ny + 0.5#)
            WalkChord4 i, tx, ty
            IF trN(i) < 26 THEN
                trN(i) = trN(i) + 1
                trX(i, trN(i)) = shotIx(i): trY(i, trN(i)) = shotIy(i)
            ELSE
                FOR j = 1 TO 25
                    trX(i, j) = trX(i, j + 1): trY(i, j) = trY(i, j + 1)
                NEXT j
                trX(i, 26) = shotIx(i): trY(i, 26) = shotIy(i)
            END IF
            IF gameState = 2 AND i = 1 THEN
                IF ghN(curP) < 180 THEN
                    ghN(curP) = ghN(curP) + 1
                    ghX(curP, ghN(curP)) = shotIx(i)
                    ghY(curP, ghN(curP)) = shotIy(i)
                END IF
            END IF
        END IF
    NEXT i
END SUB

SUB StepFlight
    DO WHILE NextKey& <> 0: LOOP
    DO WHILE _MOUSEINPUT: LOOP
    IF helpOn OR gameState = 0 THEN EXIT SUB
    IF hitStop > 0 THEN hitStop = hitStop - 1: EXIT SUB
    AdvanceShots

    IF shotAct(1) = 0 AND shotAct(2) = 0 AND shotAct(3) = 0 THEN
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
            IF nearMiss THEN
                SpawnPopup pX(3 - curP), pY(3 - curP) + 26, _
                    "CLOSE! " + _TRIM$(STR$(missDist)) + "px"
                SetStatus "CLOSE CALL! MODEM LED FLICKERED!"
            ELSEIF missDist < 999 THEN
                DIM mTag AS STRING
                IF missSign < 0 THEN mTag = "SHORT " ELSE mTag = "LONG "
                SetStatus mTag + _TRIM$(STR$(missDist)) + "px - NEXT"
            END IF
            curP = 3 - curP
            EnterAim
        END IF
    END IF
END SUB

SUB StepRoundEnd
    DIM k AS LONG
    stateTimer = stateTimer - 1
    DO
        k = NextKey&
        IF k = 0 THEN EXIT DO
        IF helpOn OR gameState = 0 THEN EXIT SUB
        IF k = 13 OR k = 32 THEN stateTimer = 0
    LOOP
    DO WHILE _MOUSEINPUT: LOOP
    IF stateTimer <= 0 THEN StartRound
END SUB

SUB StepMatchEnd
    DIM k AS LONG
    DO
        k = NextKey&
        IF k = 0 THEN EXIT DO
        IF helpOn OR gameState = 0 THEN EXIT SUB
        IF k = 114 OR k = 82 OR k = 13 OR k = 32 THEN StartMatch
        IF k = 110 OR k = 78 THEN
            matchSeed = ((matchSeed * 73 + 1337) MOD 89999) + 10000
            StartMatch
        END IF
        IF k = 108 OR k = 76 THEN SaveMatchLog
    LOOP
    DO WHILE _MOUSEINPUT: LOOP
END SUB

SUB TypeDigit (d AS STRING)
    ' Digits build a number. A digit that no longer fits starts over.
    DIM top AS INTEGER
    IF aimField = 0 THEN top = 89 ELSE top = 100
    IF VAL(numBuf + d) <= top THEN
        numBuf = numBuf + d
    ELSEIF LEN(numBuf) = 1 OR (aimField = 1 AND d = "0") THEN
        numBuf = _TRIM$(STR$(top))
    ELSE
        numBuf = d
    END IF
    ApplyNumBuf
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
    diskBad = 0
    ON ERROR GOTO DiskTrouble
    fh = FREEFILE
    OPEN fn FOR OUTPUT AS #fh
    PRINT #fh, "QBARRAGE MATCH LOG SEED=" + _TRIM$(STR$(matchSeed))
    PRINT #fh, "FINAL SCORE P1=" + _TRIM$(STR$(pScore(1))) + _
        " P2=" + _TRIM$(STR$(pScore(2)))
    FOR i = 1 TO recN
        PRINT #fh, recLog(i)
    NEXT i
    IF recLost > 0 THEN
        PRINT #fh, "LOG FULL, LATER THROWS:"; recLost
    END IF
    CLOSE #fh
    ON ERROR GOTO 0
    IF NOT diskBad THEN
        SetStatus "SAVED qbarrage-match-" + _
            _TRIM$(STR$(matchSeed)) + ".txt"
    ELSE
        SetStatus "COULD NOT SAVE THE MATCH LOG"
    END IF
END SUB

SUB UpdateAmbience
    DIM i AS INTEGER
    FOR i = 1 TO 36
        IF calmOn THEN EXIT FOR
        moteX(i) = moteX(i) + wind * 0.05#
        IF moteX(i) < 0 THEN moteX(i) = SCRW - 1
        IF moteX(i) >= SCRW THEN moteX(i) = 0
    NEXT i
    IF pArmPose(1) > 0 THEN pArmPose(1) = pArmPose(1) - 1
    IF pArmPose(2) > 0 THEN pArmPose(2) = pArmPose(2) - 1
END SUB

SUB UpdateSparks
    DIM i AS INTEGER
    FOR i = 1 TO 48
        IF spLife(i) > 0 THEN
            spX(i) = spX(i) + spVx(i) * DT
            spY(i) = spY(i) + spVy(i) * DT
            spVy(i) = spVy(i) - GRAV * 0.72# * DT
            spLife(i) = spLife(i) - 1
        END IF
    NEXT i
END SUB

' === PART 6: PHOSPHOR CRT RENDERING AND CONSOLE HUD ===

SUB GlowDisc (cx AS INTEGER, cy AS INTEGER, _
    rad AS INTEGER, col AS _UNSIGNED LONG)
    DIM dy AS INTEGER, dx AS INTEGER
    FOR dy = -rad TO rad
        dx = INT(SQR(rad * rad - dy * dy))
        LINE (cx - dx, cy + dy)-(cx + dx, cy + dy), col
    NEXT dy
END SUB

FUNCTION IsThreatNear% (p AS INTEGER)
    DIM i AS INTEGER, dx AS LONG, dy AS LONG
    FOR i = 1 TO 3
        IF shotAct(i) THEN
            dx = shotIx(i) - pX(p): dy = shotIy(i) - (pY(p) + 10)
            IF dx * dx + dy * dy < 62 * 62 THEN
                IsThreatNear% = -1: EXIT FUNCTION
            END IF
        END IF
    NEXT i
    IsThreatNear% = 0
END FUNCTION

SUB DrawSysop (p AS INTEGER, ox AS INTEGER, oy AS INTEGER)
    DIM sx AS INTEGER, sy AS INTEGER, s AS INTEGER, duck AS INTEGER
    DIM rad AS DOUBLE, ax AS INTEGER, ay AS INTEGER, bob AS INTEGER
    sx = pX(p) + ox: sy = SCRH - 1 - pY(p) + oy
    IF p = 1 THEN s = 1 ELSE s = -1

    ' Rooftop CRT workstation + blinking modem LEDs
    LINE (sx - s * 15, sy - 9)-(sx - s * 6, sy - 1), cMid, BF
    LINE (sx - s * 14, sy - 8)-(sx - s * 7, sy - 4), cBg, BF
    LINE (sx - s * 13, sy - 7)-(sx - s * 8, sy - 7), cCore
    IF ((animT \ 12 + p) MOD 2) = 0 THEN
        PSET (sx - s * 12, sy - 5), cHi
    END IF
    PSET (sx - s * 14, sy - 2), cHi
    IF ((animT \ 7) MOD 2) = 0 THEN PSET (sx - s * 12, sy - 2), cCore

    IF hitP = p THEN
        COLOR cHi, _RGBA32(0, 0, 0, 0)
        IF ((animT \ 10) MOD 2) = 0 THEN
            _PRINTSTRING (sx - 38, sy - 30), "NO CARRIER"
        END IF
        EXIT SUB
    END IF

    duck = 0
    IF gameState = 2 AND IsThreatNear%(p) THEN duck = 2
    bob = ((animT \ 28 + p) MOD 2)
    sy = sy + duck

    ' Legs, coat torso, head with headset/visor glint
    LINE (sx - 2, sy - 5)-(sx - 3, sy - 1 - duck), cCore
    LINE (sx + 2, sy - 5)-(sx + 3, sy - 1 - duck), cCore
    LINE (sx - 4, sy - 12 + bob)-(sx + 4, sy - 5), cCore, BF
    LINE (sx - 3, sy - 11 + bob)-(sx + 3, sy - 7), cMid, BF
    GlowDisc sx, sy - 15 + bob, 3, cCore
    CIRCLE (sx, sy - 15 + bob), 3, cHi
    PSET (sx + s * 2, sy - 16 + bob), cHi

    ' Articulated arms: ducking / celebrating / aiming with floppy
    IF duck > 0 THEN
        LINE (sx - 4, sy - 10)-(sx - 7, sy - 15), cHi
        LINE (sx + 4, sy - 10)-(sx + 7, sy - 15), cHi
    ELSEIF pArmPose(p) > 25 THEN
        LINE (sx - 4, sy - 11)-(sx - 8, sy - 20), cHi
        LINE (sx + 4, sy - 11)-(sx + 8, sy - 20), cHi
    ELSE
        rad = pAng(p) * PI / 180.0#
        ax = sx + INT(s * COS(rad) * 10)
        ay = sy - 11 + bob - INT(SIN(rad) * 10)
        LINE (sx + s * 2, sy - 11 + bob)-(ax, ay), cHi
        LINE (ax - 1, ay - 1)-(ax + 1, ay + 1), cHi, BF
    END IF
END SUB

SUB DrawFloppy (wx AS INTEGER, wy AS INTEGER, _
    ox AS INTEGER, oy AS INTEGER)
    DIM sx AS INTEGER, sy AS INTEGER, ph AS INTEGER
    sx = wx + ox: sy = SCRH - 1 - wy + oy
    GlowDisc sx, sy, 11, cGlow2
    GlowDisc sx, sy, 6, cGlow1
    ph = (animT \ 3) MOD 4
    IF ph = 0 OR ph = 2 THEN
        ' Classic 5.25" square floppy sleeve + hub + notch
        LINE (sx - 4, sy - 4)-(sx + 4, sy + 4), cCore, BF
        LINE (sx - 4, sy - 4)-(sx + 4, sy + 4), cHi, B
        CIRCLE (sx, sy), 1, cBg
        PSET (sx, sy), cBg
        LINE (sx, sy + 2)-(sx, sy + 3), cBg
        PSET (sx + 4, sy - 2), cBg
    ELSEIF ph = 1 THEN
        LINE (sx - 3, sy - 4)-(sx + 3, sy + 4), cHi, BF
        LINE (sx - 1, sy - 2)-(sx + 1, sy + 2), cCore, BF
        PSET (sx, sy), cBg
    ELSE
        LINE (sx - 4, sy - 3)-(sx + 4, sy + 3), cHi, BF
        LINE (sx - 2, sy - 1)-(sx + 2, sy + 1), cCore, BF
        PSET (sx, sy), cBg
    END IF
END SUB

SUB DrawPowerBar (x0 AS INTEGER, y0 AS INTEGER, pwr AS INTEGER)
    DIM fillW AS INTEGER
    fillW = INT(pwr * 0.88#)
    LINE (x0, y0)-(x0 + 88, y0 + 4), cDim, B
    IF fillW > 0 THEN
        LINE (x0 + 1, y0 + 1)-(x0 + fillW, y0 + 3), cCore, BF
    END IF
END SUB

SUB DrawScorePips (x0 AS INTEGER, y0 AS INTEGER, sc AS INTEGER)
    DIM k AS INTEGER
    FOR k = 1 TO WINSCORE
        IF k <= sc THEN
            GlowDisc x0 + (k - 1) * 10, y0, 3, cHi
        ELSE
            CIRCLE (x0 + (k - 1) * 10, y0), 3, cMid
        END IF
    NEXT k
END SUB

SUB DrawHud
    DIM s1 AS STRING, s2 AS STRING, modeS AS STRING
    LINE (0, 0)-(SCRW - 1, 30), cBg, BF
    LINE (0, 30)-(SCRW - 1, 30), cMid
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
    s1 = "P1 A:" + a1 + " P:" + p1
    _PRINTSTRING (8, 2), s1
    DrawScorePips 164, 9, pScore(1)
    DrawPowerBar 8, 21, pPwr(1)

    IF aiTier = 0 THEN modeS = "P2"
    IF aiTier = 1 THEN modeS = "300B"
    IF aiTier = 2 THEN modeS = "2400B"
    IF aiTier = 3 THEN modeS = "56K"
    s2 = modeS + " A:" + a2 + " P:" + p2
    _PRINTSTRING (SCRW - LEN(s2) * 8 - 8, 2), s2
    DrawScorePips SCRW - 186, 9, pScore(2)
    DrawPowerBar SCRW - 96, 21, pPwr(2)

    ' Centered wind gauge + directional chevrons
    DIM wx AS INTEGER, wLen AS INTEGER, wStr AS STRING, chev AS STRING
    wx = SCRW \ 2
    wLen = INT(wind * 0.85#)
    IF wind < -30 THEN
        chev = "<<< "
    ELSEIF wind < 0 THEN
        chev = "< "
    ELSEIF wind > 30 THEN
        chev = " >>>"
    ELSEIF wind > 0 THEN
        chev = " >"
    ELSE
        chev = ""
    END IF
    IF wind < 0 THEN
        wStr = chev + "WIND " + _TRIM$(STR$(wind))
    ELSE
        wStr = "WIND +" + _TRIM$(STR$(wind)) + chev
    END IF
    _PRINTSTRING (wx - LEN(wStr) * 4, 2), wStr
    LINE (wx - 54, 23)-(wx + 54, 23), cDim
    LINE (wx, 20)-(wx, 26), cMid
    IF wLen <> 0 THEN
        LINE (wx, 23)-(wx + wLen, 23), cHi
        IF wLen > 0 THEN
            LINE (wx + wLen, 23)-(wx + wLen - 4, 20), cHi
            LINE (wx + wLen, 23)-(wx + wLen - 4, 26), cHi
        ELSE
            LINE (wx + wLen, 23)-(wx + wLen + 4, 20), cHi
            LINE (wx + wLen, 23)-(wx + wLen + 4, 26), cHi
        END IF
    END IF

    ' Bottom status & crate strip
    LINE (0, SCRH - 17)-(SCRW - 1, SCRH - 1), cBg, BF
    LINE (0, SCRH - 17)-(SCRW - 1, SCRH - 17), cDim
    DIM payS AS STRING, foot AS STRING, lastS AS STRING
    IF arsenalOn THEN
        IF pPay(curP) = 1 THEN payS = "[Z:360K]"
        IF pPay(curP) = 2 THEN
            payS = "[X:1.44M x" + _TRIM$(STR$(pHeavy(curP))) + "]"
        END IF
        IF pPay(curP) = 3 THEN
            payS = "[V:RAID x" + _TRIM$(STR$(pRaid(curP))) + "]"
        END IF
        IF pPay(curP) = 4 THEN
            payS = "[B:ZIP x" + _TRIM$(STR$(pZip(curP))) + "]"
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
        foot = statusMsg + "  |  SEED " + _TRIM$(STR$(matchSeed))
    ELSE
        foot = "P" + _TRIM$(STR$(curP)) + " " + payS + lastS
        foot = foot + "  0-9/TAB/ARROWS/MOUSE  SPACE:FIRE  H:HELP"
    END IF
    COLOR cMid, cBg
    _PRINTSTRING (8, SCRH - 14), LEFT$(foot, 78)
END SUB

SUB DrawPreviewCurve (ox AS INTEGER, oy AS INTEGER)
    ' Short 4-dot live physics preview curve (0.08..0.32s)
    DIM s AS DOUBLE, v AS DOUBLE, rad AS DOUBLE
    DIM x0 AS DOUBLE, y0 AS DOUBLE, t AS DOUBLE
    DIM k AS INTEGER, px AS INTEGER, py AS INTEGER
    IF curP = 1 THEN s = 1.0# ELSE s = -1.0#
    v = VMAX * pPwr(curP) / 100.0#: rad = pAng(curP) * PI / 180.0#
    x0 = pX(curP) + s * 9.0#: y0 = pY(curP) + 15.0#
    FOR k = 1 TO 4
        t = k * 0.08#
        px = INT(x0 + s * v * COS(rad) * t + 0.5# * wind * t * t) + ox
        py = SCRH - 1 - INT(y0 + v * SIN(rad) * t - 0.5# * GRAV * t * t)
        py = py + oy
        IF k <= 2 THEN
            CIRCLE (px, py), 1, cHi
        ELSE
            PSET (px, py), cCore
        END IF
    NEXT k
END SUB

SUB RenderFrame
    DIM ox AS INTEGER, oy AS INTEGER, i AS INTEGER, j AS INTEGER
    ox = 0: oy = 0
    IF shakeT > 0 THEN
        ox = ((animT * 17) MOD 7) - 3
        oy = ((animT * 31) MOD 7) - 3
    END IF

    ' 1. Pre-baked phosphor horizon haze, crescent moon, parallax city
    _PUTIMAGE (0, 0), bgImg

    ' 2. Layered twinkling stars and drifting wind streaks
    FOR i = 1 TO 55
        IF ((animT + starP(i)) MOD 70) < 48 THEN
            PSET (starX(i), starY(i)), cDim
        ELSE
            PSET (starX(i), starY(i)), cCore
            IF starBig(i) THEN
                PSET (starX(i) - 1, starY(i)), cMid
                PSET (starX(i) + 1, starY(i)), cMid
                PSET (starX(i), starY(i) - 1), cMid
                PSET (starX(i), starY(i) + 1), cMid
            END IF
        END IF
    NEXT i
    FOR i = 1 TO 36
        DIM mx2 AS DOUBLE
        mx2 = moteX(i) + SGN(wind) * (2 + ABS(wind) \ 18)
        LINE (moteX(i), moteY(i))-(mx2, moteY(i)), cDim
    NEXT i

    ' 3. Foreground destructible skyline
    _PUTIMAGE (ox, oy), skyImg

    ' 4. Blinking antenna beacons, dish pulses, and animated windsock
    FOR i = 1 TO bCount
        IF antH(i) > 0 AND ((animT \ 20 + i) MOD 2) = 0 THEN
            DIM bx AS INTEGER, by AS INTEGER
            bx = antX(i) + ox: by = SCRH - 1 - (bH(i) + antH(i)) + oy
            GlowDisc bx, by, 4, cGlow1
            PSET (bx, by), cHi
        END IF
        IF dishX(i) > 0 AND ((animT + i * 17) MOD 90) < 24 THEN
            DIM dr AS INTEGER
            dr = 4 + (((animT + i * 17) MOD 90) \ 3)
            CIRCLE (dishX(i) + ox, SCRH - 1 - (dishY(i) + 12) + oy), _
                dr, cGlow1, 0.4, 2.7
        END IF
    NEXT i
    IF flagX > 0 THEN DrawWindsock ox, oy

    ' 5. Previous-shot ghost arcs
    IF ghostOn AND gameState > 0 THEN
        FOR i = 1 TO 2
            FOR j = 2 TO ghN(i) STEP 3
                PSET (ghX(i, j) + ox, SCRH - 1 - ghY(i, j) + oy), cDim
            NEXT j
        NEXT i
    END IF

    ' 6. Live aiming preview curve
    IF gameState = 1 THEN DrawPreviewCurve ox, oy

    DrawSysop 1, ox, oy
    DrawSysop 2, ox, oy

    ' 7. Floppy comet trails, sprites, and off-screen apex tracker
    FOR i = 1 TO 3
        IF shotAct(i) THEN
            FOR j = 1 TO trN(i)
                DIM tc AS _UNSIGNED LONG
                IF j > trN(i) - 8 THEN tc = cCore ELSE tc = cDim
                PSET (trX(i, j) + ox, SCRH - 1 - trY(i, j) + oy), tc
            NEXT j
            IF shotIy(i) >= SCRH THEN
                DIM ax AS INTEGER, alt AS STRING
                ax = shotIx(i)
                IF ax < 14 THEN ax = 14
                IF ax > SCRW - 36 THEN ax = SCRW - 36
                alt = "^+" + _TRIM$(STR$(shotIy(i) - SCRH))
                COLOR cHi, cBg
                _PRINTSTRING (ax - 8, 33), alt
            ELSE
                DrawFloppy shotIx(i), shotIy(i), ox, oy
            END IF
        END IF
    NEXT i

    ' 8. Cooling phosphor fireball, shockwave, sparks, popups
    IF boomT > 0 THEN
        DIM br AS INTEGER, sxB AS INTEGER, syB AS INTEGER
        sxB = boomX + ox: syB = SCRH - 1 - boomY + oy
        br = INT(boomMaxR * (boomT / 22.0#)) + 2
        GlowDisc sxB, syB, br + 6, cGlow2
        GlowDisc sxB, syB, br, cGlow1
        IF boomT > 10 THEN GlowDisc sxB, syB, br \ 2, cHi
    END IF
    IF waveR > 0 THEN
        CIRCLE (waveX + ox, SCRH - 1 - waveY + oy), waveR, cHi
        CIRCLE (waveX + ox, SCRH - 1 - waveY + oy), waveR + 2, cGlow1
    END IF
    FOR i = 1 TO 48
        IF spLife(i) > 0 THEN
            DIM spCol AS _UNSIGNED LONG
            IF spLife(i) > 16 THEN spCol = cHi ELSE spCol = cMid
            PSET (spX(i) + ox, SCRH - 1 - spY(i) + oy), spCol
        END IF
    NEXT i
    IF popT > 0 THEN
        DIM pxP AS INTEGER, pyP AS INTEGER
        pxP = popX - LEN(popTxt) * 4
        IF pxP < 10 THEN pxP = 10
        IF pxP > SCRW - LEN(popTxt) * 8 - 10 THEN
            pxP = SCRW - LEN(popTxt) * 8 - 10
        END IF
        pyP = SCRH - 1 - popY - (75 - popT) \ 4
        IF pyP < 34 THEN pyP = 34
        COLOR cHi, _RGBA32(0, 0, 0, 0)
        _PRINTSTRING (pxP, pyP), popTxt
    END IF

    ' 9. Overlays and Console HUD
    IF gameState = 0 THEN
        DrawTitleOverlay
    ELSE
        DrawHud
        IF gameState = 3 THEN DrawRoundBanner
        IF gameState = 4 THEN DrawMatchEndOverlay
    END IF
    IF helpOn THEN DrawHelpOverlay

    ' 10. Subtle CRT bezel corner brackets and scanlines
    LINE (0, 0)-(SCRW - 1, SCRH - 1), cDim, B
    IF scanOn THEN _PUTIMAGE (0, 0), scanImg
END SUB

SUB DrawWindsock (ox AS INTEGER, oy AS INTEGER)
    DIM fx AS INTEGER, fy AS INTEGER, wl AS INTEGER, rip AS INTEGER
    fx = flagX + ox: fy = SCRH - 1 - flagY + oy
    LINE (fx, fy)-(fx, fy - 18), cMid
    wl = INT(wind * 0.28#)
    IF wl = 0 THEN
        LINE (fx, fy - 17)-(fx + 2, fy - 11), cCore
    ELSE
        rip = INT(SIN(animT * 0.25#) * 2.0#)
        LINE (fx, fy - 18)-(fx + wl, fy - 16 + rip), cHi
        LINE (fx, fy - 14)-(fx + wl, fy - 15 + rip), cCore
        LINE (fx + wl, fy - 16 + rip)-(fx + wl, fy - 15 + rip), cHi
    END IF
END SUB

SUB DrawBlockLogo (x0 AS INTEGER, y0 AS INTEGER)
    ' Custom 5x5 chunky phosphor block-pixel QBARRAGE banner
    DIM g(1 TO 8) AS STRING
    g(1) = "0111010001100011010101111" ' Q
    g(2) = "1111010001111101000111110" ' B
    g(3) = "0111010001111111000110001" ' A
    g(4) = "1111010001111101010010011" ' R
    g(5) = "1111010001111101010010011" ' R
    g(6) = "0111010001111111000110001" ' A
    g(7) = "0111110000101111000101110" ' G
    g(8) = "1111110000111101000011111" ' E
    DIM li AS INTEGER, r AS INTEGER, c AS INTEGER
    DIM bx AS INTEGER, by AS INTEGER
    FOR li = 1 TO 8
        FOR r = 0 TO 4
            FOR c = 0 TO 4
                IF MID$(g(li), r * 5 + c + 1, 1) = "1" THEN
                    bx = x0 + (li - 1) * 38 + c * 6
                    by = y0 + r * 6
                    LINE (bx - 1, by - 1)-(bx + 5, by + 5), cGlow1, BF
                    LINE (bx, by)-(bx + 4, by + 4), cHi, BF
                    LINE (bx, by + 3)-(bx + 4, by + 4), cCore, BF
                END IF
            NEXT c
        NEXT r
    NEXT li
END SUB

SUB DrawTitleOverlay
    LINE (94, 34)-(546, 314), _RGBA32(0, 0, 0, 214), BF
    LINE (94, 34)-(546, 314), cCore, B
    LINE (98, 38)-(542, 310), cDim, B
    DrawBlockLogo 168, 52
    COLOR cMid, _RGBA32(0, 0, 0, 0)
    _PRINTSTRING (132, 92), _
        "RIVAL SYSOPS. DEAD FLOPPIES. ONE NIGHT SKYLINE."
    LINE (122, 112)-(518, 112), cDim
    COLOR cCore, _RGBA32(0, 0, 0, 0)
    DIM m AS STRING
    IF aiTier = 0 THEN m = "2P HOT-SEAT (ONE KEYBOARD)"
    IF aiTier = 1 THEN m = "VS AI: 300 BAUD (NOVICE)"
    IF aiTier = 2 THEN m = "VS AI: 2400 BAUD (RIVAL)"
    IF aiTier = 3 THEN m = "VS AI: 56K (OVERCLOCKED)"
    _PRINTSTRING (126, 126), "[1-4] OPPONENT : " + m
    IF arsenalOn THEN
        m = "ARSENAL (360K/1.44M/RAID/ZIP)"
    ELSE
        m = "CLASSIC (360K STANDARD ONLY)"
    END IF
    _PRINTSTRING (126, 148), "[A]   RULESET  : " + m
    IF palMode = 0 THEN
        m = "P1 PHOSPHOR GREEN"
    ELSE
        m = "P3 PHOSPHOR AMBER"
    END IF
    _PRINTSTRING (126, 170), "[P]   MONITOR  : " + m
    IF seedOn THEN
        m = "TYPE IT: " + seedBuf + "_  [ENTER]"
    ELSE
        m = _TRIM$(STR$(matchSeed)) + "  (E: TYPE A SEED)"
    END IF
    _PRINTSTRING (126, 192), "[S/E] SEED     : " + m
    IF calmOn THEN m = "REDUCED" ELSE m = "FULL"
    _PRINTSTRING (126, 214), "[F]   MOTION   : " + m
    COLOR cMid, _RGBA32(0, 0, 0, 0)
    _PRINTSTRING (126, 240), _
        "0-9/TAB, ARROWS, OR MOUSE TO AIM - [H] HELP"
    IF ((animT \ 22) MOD 2) = 0 THEN
        COLOR cHi, _RGBA32(0, 0, 0, 0)
    ELSE
        COLOR cCore, _RGBA32(0, 0, 0, 0)
    END IF
    _PRINTSTRING (202, 266), ">>> PRESS [ENTER] TO DIAL IN <<<"
END SUB

SUB DrawHelpOverlay
    LINE (88, 48)-(552, 344), _RGBA32(0, 0, 0, 234), BF
    LINE (88, 48)-(552, 344), cHi, B
    LINE (92, 52)-(548, 340), cDim, B
    COLOR cHi, _RGBA32(0, 0, 0, 0)
    _PRINTSTRING (228, 64), "QBARRAGE QUICK HELP"
    COLOR cCore, _RGBA32(0, 0, 0, 0)
    _PRINTSTRING (110, 94), _
        "ARROWS / WASD : Aim angle & power (SHIFT=fine)"
    _PRINTSTRING (110, 114), _
        "0-9 + TAB     : Type exact ANG or PWR directly"
    _PRINTSTRING (110, 134), _
        "MOUSE DRAG    : Pull aim vector, release fires"
    _PRINTSTRING (110, 154), "SPACE / ENTER : Throw floppy disk"
    _PRINTSTRING (110, 180), _
        "Z/X/V/B       : 360K / 1.44M / RAID / ZIP skip"
    _PRINTSTRING (110, 200), _
        "P / C / G / M : Palette / CRT / Ghost / Mute"
    _PRINTSTRING (110, 220), "F11 / H / ESC : Fullscreen / Help / Menu"
    _PRINTSTRING (110, 240), _
        "F             : Full or reduced motion"
    COLOR cMid, _RGBA32(0, 0, 0, 0)
    _PRINTSTRING (110, 266), _
        "ZIP DISK: Bounces ONCE off buildings (e=0.72)!"
    _PRINTSTRING (110, 286), _
        "WIND: Tailwind favors >45 deg; headwind <45."
    COLOR cHi, _RGBA32(0, 0, 0, 0)
    _PRINTSTRING (212, 316), "PRESS [H] OR [ESC] TO CLOSE"
END SUB

SUB DrawRoundBanner
    LINE (148, 72)-(492, 122), _RGBA32(0, 0, 0, 218), BF
    LINE (148, 72)-(492, 122), cCore, B
    COLOR cHi, _RGBA32(0, 0, 0, 0)
    DIM msg AS STRING
    msg = "ROOFTOP " + _TRIM$(STR$(hitP)) + " OFFLINE - P"
    msg = msg + _TRIM$(STR$(3 - hitP)) + " SCORES!"
    _PRINTSTRING (194, 82), msg
    COLOR cMid, _RGBA32(0, 0, 0, 0)
    _PRINTSTRING (214, 102), "PRESS [SPACE] FOR NEXT ROUND"
END SUB

SUB DrawMatchEndOverlay
    LINE (112, 86)-(528, 286), _RGBA32(0, 0, 0, 228), BF
    LINE (112, 86)-(528, 286), cHi, B
    LINE (116, 90)-(524, 282), cDim, B
    COLOR cHi, _RGBA32(0, 0, 0, 0)
    DIM w AS STRING
    IF pScore(1) >= WINSCORE THEN w = "PLAYER 1" ELSE w = "PLAYER 2"
    _PRINTSTRING (222, 104), w + " OWNS THE SKYLINE!"
    COLOR cCore, _RGBA32(0, 0, 0, 0)
    DIM scStr AS STRING
    scStr = _TRIM$(STR$(pScore(1))) + " - " + _TRIM$(STR$(pScore(2)))
    _PRINTSTRING (248, 128), "FINAL SCORE: " + scStr
    LINE (136, 150)-(504, 150), cDim
    _PRINTSTRING (142, 162), "SHOTS FIRED  : P1=" + _
        _TRIM$(STR$(statShots(1))) + "   P2=" + _
        _TRIM$(STR$(statShots(2)))
    _PRINTSTRING (142, 182), "DIRECT HITS  : P1=" + _
        _TRIM$(STR$(statDirect(1))) + "   P2=" + _
        _TRIM$(STR$(statDirect(2)))
    _PRINTSTRING (142, 202), "CRATERS CARVED: " + _
        _TRIM$(STR$(statCraters)) + "   SEED: " + _
        _TRIM$(STR$(matchSeed))
    COLOR cHi, _RGBA32(0, 0, 0, 0)
    _PRINTSTRING (144, 246), _
        "[R] REMATCH  [N] SEED  [L] SAVE LOG  [ESC] MENU"
END SUB

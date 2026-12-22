' test/starter_driver.bas - drives the real STARTER.BAS routines without a
' window. test/make_game_test.mjs joins this file and the listing. It also
' joins it with the last add-on in steps/, filling in the two @ lines.
DIM fails, canvas AS LONG, city, n, a, p, hits(1 TO 2), x, want, got
canvas = _NEWIMAGE(640, 400, 32)
_DEST canvas: _SOURCE canvas
SetColors

' 1. On a flat city the crater sits where the formula says
FOR a = 30 TO 70 STEP 10
    LINE (0, 0)-(639, 399), night, BF
    LINE (0, 300)-(639, 399), wall, BF
    roofX(1) = 95: roofY(1) = 300: roofX(2) = 600: roofY(2) = 100
    wind = a - 50
    loser = Throw(1, a, 70)
    want = Landing(a, 70)
    got = -1
    FOR x = 110 TO 639
        IF POINT(x, 300) = night THEN got = x: EXIT FOR
    NEXT x
    IF ABS(got + 14 - want) > 2.5 OR loser <> 0 THEN fails = fails + 1: Tell "FAIL: angle" + STR$(a) + " lands at" + STR$(got + 14) + ", formula" + STR$(want)
NEXT a

' 2. In every city each player can win the round
FOR city = 1 TO 12
    FOR who = 1 TO 2
        ' @next city
        BuildCity
        IF ABS(wind) > GUST THEN fails = fails + 1: Tell "FAIL: wind"
        loser = 0: n = 0
        FOR a = 40 TO 80 STEP 4
            FOR p = 40 TO 100 STEP 2
                IF loser <> 3 - who THEN n = n + 1: loser = Throw(who, a, p)
            NEXT p
        NEXT a
        IF loser = 3 - who THEN hits(who) = hits(who) + 1
    NEXT who
NEXT city
IF hits(1) < 12 OR hits(2) < 12 THEN fails = fails + 1: Tell "FAIL: winnable cities" + STR$(hits(1)) + STR$(hits(2))

' 3. A dropped floppy costs your own roof
BuildCity
IF Throw(1, 45, 0) <> 1 THEN fails = fails + 1: Tell "FAIL: zero power should hit yourself"

IF _COMMANDCOUNT > 0 THEN
    RANDOMIZE 7: BuildCity
    loser = Throw(1, 60, 80): loser = Throw(2, 55, 70)
    ShowTop "PLAYER 1": LOCATE 2, 2: PRINT "ANGLE (1-89)? 62";
    _SAVEIMAGE COMMAND$(1), canvas
END IF
' @more tests
IF fails > 0 THEN SYSTEM 1
Tell "STARTER TESTS PASS (real STARTER.BAS: 5 landings, 24 rounds won, own goal)"
SYSTEM 0

' === DRIVER ROUTINES ===
SUB Tell (msg AS STRING)
    DIM d AS LONG
    d = _DEST: _DEST _CONSOLE: PRINT msg: _DEST d
END SUB

FUNCTION Landing (angle, power)
    ' Closed form of docs/math.md 1.1 down to the flat roof at y = 300
    DIM a, v, t
    a = angle * 3.14159 / 180: v = FULLPOWER * power / 100
    t = (v * SIN(a) + SQR((v * SIN(a)) ^ 2 + 2 * GRAVITY * 15)) / GRAVITY
    Landing = 95 + 9 + v * COS(a) * t + wind * t * t / 2
END FUNCTION

OPTION _EXPLICIT
' STEP4.BAS - Aim with the arrow keys and see where you point.
' You are player 1. Arrows aim, Enter throws, Esc quits.

CONST GRAVITY = 200, GUST = 40, BLAST = 14, GOAL = 3
CONST FULLPOWER = 357.77

DIM SHARED roofX(1 TO 2), roofY(1 TO 2), score(1 TO 2), wind
DIM SHARED ink AS _UNSIGNED LONG, wall AS _UNSIGNED LONG
DIM SHARED trail AS _UNSIGNED LONG, night AS _UNSIGNED LONG
DIM SHARED lamp AS _UNSIGNED LONG, cityNo, roundNo
DIM SHARED tries, aimA, aimP, landX, wasX
DIM who, angle, power, loser, myA, myP

SCREEN _NEWIMAGE(640, 400, 32)
_TITLE "qbarrage starter"
SetColors
COLOR ink, night: CLS
LOCATE 2, 2: INPUT "CITY NUMBER (1-9999)"; cityNo
who = 1: myA = 45: myP = 60
DO
    roundNo = roundNo + 1
    BuildCity
    tries = 0
    DO
        ShowTop "PLAYER" + STR$(who)
        IF who = 1 THEN
            Aim myA, myP
            angle = myA: power = myP
        ELSE
            Rival angle, power
            LOCATE 2, 2: PRINT "THROWS AT"; angle; "WITH POWER"; power;
            _DELAY 1
        END IF
        loser = Throw(who, angle, power)
        who = 3 - who
    LOOP UNTIL loser > 0
    score(3 - loser) = score(3 - loser) + 1
    ShowTop "ROOFTOP" + STR$(loser) + " IS OFFLINE!"
    SOUND 440, 4: SOUND 660, 8
    _DELAY 2
LOOP UNTIL score(1) = GOAL OR score(2) = GOAL
ShowTop "PLAYER" + STR$(3 - loser) + " OWNS THE SKYLINE!"
END

SUB SetColors
    ink = _RGB32(56, 248, 110)
    wall = _RGB32(24, 100, 48)
    trail = _RGB32(12, 60, 26)
    night = _RGB32(2, 9, 4)
    lamp = _RGB32(150, 255, 178)
END SUB

SUB BuildCity
    ' Ten towers. The players stand on the second and the ninth.
    DIM i, top, p, x, y
    RANDOMIZE USING cityNo * 100 + roundNo
    LINE (0, 0)-(639, 399), night, BF
    FOR i = 0 TO 9
        top = 200 + INT(RND * 130)
        LINE (i * 64, top)-(i * 64 + 62, 399), wall, BF
        FOR y = top + 8 TO 385 STEP 14
            FOR x = i * 64 + 8 TO i * 64 + 50 STEP 11
                IF RND < .5 THEN LINE (x, y)-(x + 4, y + 6), lamp, BF
            NEXT x
        NEXT y
        IF i = 1 OR i = 8 THEN
            IF i = 1 THEN p = 1 ELSE p = 2
            x = i * 64 + 31
            roofX(p) = x: roofY(p) = top
            LINE (x - 4, top - 12)-(x + 4, top - 1), ink, BF
        END IF
    NEXT i
    wind = INT(RND * (2 * GUST + 1)) - GUST
END SUB

SUB ShowTop (msg AS STRING)
    ' Two lines of text above the city
    DIM w AS STRING
    IF wind < 0 THEN w = "<-" ELSE w = "->"
    LINE (0, 0)-(639, 33), night, BF
    COLOR ink, night
    LOCATE 1, 2: PRINT msg; "   WIND "; w; ABS(wind);
    PRINT "  SCORE"; score(1); "-"; score(2); "  CITY"; cityNo;
END SUB

FUNCTION Throw (who, angle, power)
    ' Flies one floppy. Returns the player who was hit, or 0.
    DIM side, a, v, t, x, y, p, dx, dy, n, c AS _UNSIGNED LONG
    IF who = 1 THEN side = 1 ELSE side = -1
    a = angle * 3.14159 / 180
    v = FULLPOWER * power / 100
    DO
        n = n + 1: t = n / 240
        x = roofX(who) + side * 9
        x = x + side * v * COS(a) * t + wind * t * t / 2
        y = roofY(who) - 15 - v * SIN(a) * t + GRAVITY * t * t / 2
        IF who = 2 THEN landX = x
        IF x < 0 OR x > 639 OR y > 399 THEN EXIT FUNCTION
        IF y > 34 THEN
            c = POINT(INT(x), INT(y))
            IF c = wall OR c = ink OR c = lamp THEN EXIT DO
            PSET (x, y), trail
        END IF
        IF n MOD 4 = 0 THEN _LIMIT 60
    LOOP

    ' Bang: a bright disc, then a hole in the skyline
    Disc x, y, ink
    _DELAY .15
    Disc x, y, night
    FOR p = 1 TO 2
        dx = x - roofX(p): dy = y - (roofY(p) - 6)
        IF SQR(dx * dx + dy * dy) < BLAST + 4 THEN Throw = p
    NEXT p
END FUNCTION

SUB Aim (a, p)
    ' Waits for keys. Changes a and p, which belong to the caller.
    DIM k AS LONG
    _KEYCLEAR ' forget keys from before this turn
    DO
        LOCATE 2, 2: PRINT "ANGLE"; a; " POWER"; p; "  ";
        Pointer a, p, ink
        DO
            _LIMIT 60: k = _KEYHIT
        LOOP UNTIL k > 0
        Pointer a, p, night
        IF k = 19200 AND a < 89 THEN a = a + 1
        IF k = 19712 AND a > 1 THEN a = a - 1
        IF k = 18432 AND p < 100 THEN p = p + 1
        IF k = 20480 AND p > 1 THEN p = p - 1
        IF k = 27 THEN SYSTEM
    LOOP UNTIL k = 13
END SUB

SUB Pointer (a, p, c AS _UNSIGNED LONG)
    ' A short line from the hand. More power makes it longer.
    DIM x, y, r, t
    x = roofX(1) + 9: y = roofY(1) - 15: r = 6 + p / 8
    t = a * 3.14159 / 180
    LINE (x, y)-(x + r * COS(t), y - r * SIN(t)), c
END SUB

SUB Rival (angle, power)
    ' Too short: push harder. Too far: ease off. Stuck: try another arc.
    IF tries = 0 THEN
        aimA = 45: aimP = 60 + INT(RND * 25)
    ELSEIF tries > 1 AND ABS(landX - wasX) < 10 THEN
        aimA = 40 + INT(RND * 30): aimP = 90
    ELSE
        aimP = aimP + (landX - roofX(1)) / 10
        IF aimP > 100 THEN aimP = 100
    END IF
    tries = tries + 1: wasX = landX
    angle = aimA: power = INT(aimP + .5)
END SUB

SUB Disc (x, y, c AS _UNSIGNED LONG)
    DIM row, half
    FOR row = -BLAST TO BLAST
        half = INT(SQR(BLAST * BLAST - row * row))
        LINE (x - half, y + row)-(x + half, y + row), c
    NEXT row
END SUB

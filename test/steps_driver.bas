
' 4. A city number fixes the towers, the windows and the wind
DIM sum(1 TO 3), y, k, slow
FOR k = 1 TO 3
    cityNo = 7: roundNo = 2: IF k = 3 THEN cityNo = 8
    p = RND * k: BuildCity ' the draw before it must not matter
    sum(k) = wind
    FOR x = 0 TO 639 STEP 3
        FOR y = 40 TO 399 STEP 3
            IF POINT(x, y) = lamp THEN sum(k) = sum(k) + x * y
            IF POINT(x, y) = wall THEN sum(k) = sum(k) + x + y
        NEXT y
    NEXT x
NEXT k
' The same number on Windows, Linux and macOS
IF STR$(sum(1)) <> " 7.410771E+07" THEN fails = fails + 1: Tell "FAIL: city 7 is different here:" + STR$(sum(1))
IF sum(1) <> sum(2) OR sum(1) = sum(3) THEN fails = fails + 1: Tell "FAIL: city numbers"

DIM seen(1 TO 5)
FOR k = 1 TO 5
    cityNo = 9999: roundNo = k: BuildCity
    seen(k) = roofY(1) * 1000 + roofY(2) + wind / 100
    FOR n = 1 TO k - 1
        IF seen(n) = seen(k) THEN fails = fails + 1: Tell "FAIL: city 9999 repeats a round"
    NEXT n
NEXT k

' 5. A floppy stops at a lit window too
LINE (0, 0)-(639, 399), night, BF
LINE (300, 40)-(320, 399), lamp, BF
wind = 0: roofX(1) = 95: roofY(1) = 300: roofX(2) = 600: roofY(2) = 300
loser = Throw(1, 45, 100)
IF POINT(300, 60) <> lamp OR POINT(310, 398) <> lamp THEN fails = fails + 1: Tell "FAIL: window wall"
FOR x = 330 TO 639
    FOR y = 40 TO 399
        IF POINT(x, y) = trail THEN fails = fails + 1: Tell "FAIL: flew through a window": SYSTEM 1
    NEXT y
NEXT x

' 6. The computer finds the other roof, usually within a few throws
FOR k = 1 TO 200
    cityNo = k: roundNo = 1: BuildCity
    tries = 0: loser = 0
    DO
        Rival a, p
        IF a < 1 OR a > 89 OR p < 0 OR p > 100 THEN fails = fails + 1: Tell "FAIL: impossible throw" + STR$(a) + STR$(p)
        loser = Throw(2, a, p)
    LOOP UNTIL loser > 0 OR tries = 20
    IF loser <> 1 THEN slow = slow + 1
NEXT k
IF slow > 40 THEN fails = fails + 1: Tell "FAIL: the computer needs over 20 throws in" + STR$(slow) + " of 200 cities"
Tell "[ok] add-ons: city numbers, windows, computer done within 20 throws in" + STR$(200 - slow) + " of 200 cities"

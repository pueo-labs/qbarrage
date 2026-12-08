$CONSOLE:ONLY
OPTION _EXPLICIT
' NETPLAY.BAS - Network chapter for qbarrage (docs/protocol.md v1).
' The ONLY file in qbarrage allowed to open TCP sockets.
' Modes:
'   --serve [port]  Headless authoritative TCP server (default port 4000)
'   --host  [port]  Alias for --serve
'   --join host:port  Terminal TCP client with live ASCII skyline
'   --bot  host:port  Automated AI TCP client (protocol v1)
'   --test-policy   Unit self-test for peer policy and IAC framing

CONST SCRW = 640, SCRH = 400
CONST GRAV = 200.0#, VMAX = 357.7708763999664#
CONST DT = 1.0# / 60.0#, PI = 3.141592653589793#
CONST MAXWIND = 60, CRATER_R = 12, MAXLINE = 120
CONST MAXSLOTS = 8

CONST POL_LOOPBACK = 0
CONST POL_LAN = 1
CONST POL_INTERNET = 2

DIM SHARED prng AS _INTEGER64, matchSeed AS LONG
DIM SHARED sky(0 TO 639, 0 TO 399) AS _BYTE
DIM SHARED bCount AS INTEGER
DIM SHARED bX(1 TO 14) AS INTEGER, bW(1 TO 14) AS INTEGER
DIM SHARED bH(1 TO 14) AS INTEGER
DIM SHARED pX(1 TO 2) AS INTEGER, pY(1 TO 2) AS INTEGER
DIM SHARED pScore(1 TO 2) AS INTEGER, pName(1 TO 2) AS STRING
DIM SHARED wind AS INTEGER, curP AS INTEGER, roundNum AS INTEGER
DIM SHARED winScore AS INTEGER, matchActive AS INTEGER
DIM SHARED matchDone AS INTEGER, turnStart AS DOUBLE
DIM SHARED turnTimeout AS DOUBLE, vsAiTier AS INTEGER, aiTurn AS INTEGER
DIM SHARED keepAlive AS INTEGER, logPath AS STRING
DIM SHARED ansiMode AS INTEGER ' 0=plain, 1=green, 2=amber
DIM SHARED trailGrid(0 TO 61, 0 TO 13) AS _BYTE

DIM SHARED slotH(1 TO MAXSLOTS) AS LONG
DIM SHARED slotRole(1 TO MAXSLOTS) AS INTEGER ' 0=free, 1=P1, 2=P2, 3=SPEC
DIM SHARED slotBuf(1 TO MAXSLOTS) AS STRING
DIM SHARED slotIac(1 TO MAXSLOTS) AS INTEGER
DIM SHARED slotSbLen(1 TO MAXSLOTS) AS INTEGER
DIM SHARED slotLong(1 TO MAXSLOTS) AS INTEGER
DIM SHARED slotBad(1 TO MAXSLOTS) AS INTEGER
DIM SHARED slotAddr(1 TO MAXSLOTS) AS STRING
DIM SHARED slotCmdSec(1 TO MAXSLOTS) AS LONG
DIM SHARED slotCmdCnt(1 TO MAXSLOTS) AS INTEGER

CHDIR _STARTDIR$

DIM mode AS STRING, portNum AS LONG, joinSpec AS STRING
DIM policy AS INTEGER, botTier AS INTEGER, benchRounds AS INTEGER
DIM benchT1 AS INTEGER, benchT2 AS INTEGER
mode = "help": portNum = 4000: policy = POL_LOOPBACK
winScore = 3: turnTimeout = 60.0#: vsAiTier = 0: botTier = 2
keepAlive = 0: logPath = "": ansiMode = 0
benchRounds = 10: benchT1 = 2: benchT2 = 3
matchSeed = (INT(TIMER * 100) MOD 89999) + 10000

DIM i AS LONG, arg AS STRING
i = 1
DO WHILE i <= _COMMANDCOUNT
    arg = COMMAND$(i)
    IF arg = "--serve" OR arg = "--host" THEN
        mode = "serve"
        IF i < _COMMANDCOUNT AND LEFT$(COMMAND$(i + 1), 1) <> "-" THEN
            i = i + 1: portNum = VAL(COMMAND$(i))
        END IF
    ELSEIF arg = "--join" AND i < _COMMANDCOUNT THEN
        mode = "join": i = i + 1: joinSpec = COMMAND$(i)
    ELSEIF arg = "--bot" AND i < _COMMANDCOUNT THEN
        mode = "bot": i = i + 1: joinSpec = COMMAND$(i)
    ELSEIF arg = "--watch" AND i < _COMMANDCOUNT THEN
        mode = "watch": i = i + 1: joinSpec = COMMAND$(i)
    ELSEIF arg = "--bench" THEN
        mode = "bench"
        IF i < _COMMANDCOUNT AND LEFT$(COMMAND$(i + 1), 1) <> "-" THEN
            i = i + 1: benchRounds = VAL(COMMAND$(i))
            IF benchRounds < 1 THEN benchRounds = 1
        END IF
    ELSEIF arg = "--t1" AND i < _COMMANDCOUNT THEN
        i = i + 1: benchT1 = VAL(COMMAND$(i))
    ELSEIF arg = "--t2" AND i < _COMMANDCOUNT THEN
        i = i + 1: benchT2 = VAL(COMMAND$(i))
    ELSEIF arg = "--test-policy" THEN
        mode = "test-policy"
    ELSEIF arg = "--lan" THEN
        policy = POL_LAN
    ELSEIF arg = "--internet" THEN
        policy = POL_INTERNET
    ELSEIF arg = "--seed" AND i < _COMMANDCOUNT THEN
        i = i + 1: matchSeed = VAL(COMMAND$(i))
        IF matchSeed <= 0 THEN matchSeed = 1337
    ELSEIF arg = "--win-score" AND i < _COMMANDCOUNT THEN
        i = i + 1: winScore = VAL(COMMAND$(i))
        IF winScore < 1 THEN winScore = 1
    ELSEIF arg = "--vs-ai" THEN
        vsAiTier = 2
        IF i < _COMMANDCOUNT AND LEFT$(COMMAND$(i + 1), 1) <> "-" THEN
            i = i + 1: vsAiTier = VAL(COMMAND$(i))
        END IF
        IF vsAiTier < 1 THEN vsAiTier = 1
        IF vsAiTier > 3 THEN vsAiTier = 3
    ELSEIF arg = "--tier" AND i < _COMMANDCOUNT THEN
        i = i + 1: botTier = VAL(COMMAND$(i))
    ELSEIF arg = "--turn-timeout" AND i < _COMMANDCOUNT THEN
        i = i + 1: turnTimeout = VAL(COMMAND$(i))
        IF turnTimeout < 2.0# THEN turnTimeout = 2.0#
    ELSEIF arg = "--keep-alive" THEN
        keepAlive = -1
    ELSEIF arg = "--log" AND i < _COMMANDCOUNT THEN
        i = i + 1: logPath = COMMAND$(i)
    ELSEIF arg = "--ansi" THEN
        ansiMode = 1
    ELSEIF arg = "--amber" THEN
        ansiMode = 2
    END IF
    i = i + 1
LOOP

SELECT CASE mode
    CASE "test-policy"
        IF RunPolicySelfTest% THEN SYSTEM 0 ELSE SYSTEM 1
    CASE "serve"
        RunServer portNum, policy
    CASE "join"
        RunClient joinSpec, 0, 0
    CASE "watch"
        RunClient joinSpec, 2, 0
    CASE "bot"
        RunClient joinSpec, 1, botTier
    CASE "bench"
        RunArenaBench benchRounds, benchT1, benchT2
    CASE ELSE
        PrintUsage
END SELECT
SYSTEM 0

SUB PrintUsage
    PRINT "qbarrage NETPLAY (protocol v1)"
    PRINT "Usage:"
    PRINT "  netplay --serve [port] [--seed N] [--vs-ai 1|2|3] [--keep-alive] [--log file] [--lan|--internet]"
    PRINT "  netplay --join  host:port [--ansi|--amber]"
    PRINT "  netplay --watch host:port [--ansi|--amber]"
    PRINT "  netplay --bot   host:port [--tier 1|2|3]"
    PRINT "  netplay --bench [rounds] [--t1 1|2|3] [--t2 1|2|3] [--seed N]"
    PRINT "  netplay --test-policy"
END SUB

SUB RunArenaBench (rounds AS INTEGER, t1 AS INTEGER, t2 AS INTEGER)
    IF t1 < 1 THEN t1 = 1
    IF t1 > 3 THEN t1 = 3
    IF t2 < 1 THEN t2 = 1
    IF t2 > 3 THEN t2 = 3
    SeedPrng matchSeed
    DIM r AS INTEGER, w1 AS INTEGER, w2 AS INTEGER, totalTurns AS LONG
    DIM curSeat AS INTEGER, turnIdx AS INTEGER, s1Turn AS INTEGER, s2Turn AS INTEGER
    DIM ang AS INTEGER, pwr AS INTEGER, ix AS INTEGER, iy AS INTEGER
    DIM whatS AS STRING, hitP AS INTEGER
    FOR r = 1 TO rounds
        BuildSkyline
        wind = RandRange%(-MAXWIND, MAXWIND)
        curSeat = ((r - 1) MOD 2) + 1
        s1Turn = 0: s2Turn = 0
        FOR turnIdx = 1 TO 30
            totalTurns = totalTurns + 1
            IF curSeat = 1 THEN
                ComputeAiForSeat 1, t1, s1Turn, ang, pwr
                s1Turn = s1Turn + 1
            ELSE
                ComputeAiForSeat 2, t2, s2Turn, ang, pwr
                s2Turn = s2Turn + 1
            END IF
            SimThrow curSeat, ang, pwr, ix, iy, whatS, hitP
            IF whatS <> "OFF" THEN CarveCrater ix, iy, CRATER_R
            IF hitP = 1 THEN w2 = w2 + 1: EXIT FOR
            IF hitP = 2 THEN w1 = w1 + 1: EXIT FOR
            curSeat = 3 - curSeat
        NEXT turnIdx
    NEXT r
    PRINT "=== QBARRAGE ARENA BENCHMARK (SEED=" + _TRIM$(STR$(matchSeed)) + ") ==="
    PRINT "ROUNDS=" + _TRIM$(STR$(rounds)) + "  P1(T" + _TRIM$(STR$(t1)) + ") WINS=" + _TRIM$(STR$(w1)) + "  P2(T" + _TRIM$(STR$(t2)) + ") WINS=" + _TRIM$(STR$(w2))
    PRINT "AVG TURNS/ROUND=" + _TRIM$(STR$(INT((totalTurns * 10) / rounds) / 10))
    PRINT "BENCHMARK COMPLETE"
END SUB

SUB AppendLog (lineText AS STRING)
    IF LEN(logPath) = 0 THEN EXIT SUB
    DIM fh AS LONG
    fh = FREEFILE
    OPEN logPath FOR APPEND AS #fh
    PRINT #fh, lineText
    CLOSE #fh
END SUB

' --- PEER ADDRESS EXTRACTION AND ACCEPT POLICY ---

FUNCTION ExtractPeerIp$ (connAddr AS STRING)
    ' Strictly require QB64-PE "TCP/IP:port:ip" format; fail closed otherwise.
    IF LEFT$(UCASE$(connAddr), 7) <> "TCP/IP:" THEN
        ExtractPeerIp$ = "": EXIT FUNCTION
    END IF
    DIM p2 AS LONG
    p2 = INSTR(8, connAddr, ":")
    IF p2 = 0 THEN ExtractPeerIp$ = "": EXIT FUNCTION
    ExtractPeerIp$ = _TRIM$(MID$(connAddr, p2 + 1))
END FUNCTION

FUNCTION ParseIpv4% (ip AS STRING, o1 AS INTEGER, o2 AS INTEGER, o3 AS INTEGER, o4 AS INTEGER)
    DIM parts(1 TO 4) AS LONG, idx AS INTEGER, startP AS LONG, dotP AS LONG
    DIM octStr AS STRING
    startP = 1
    FOR idx = 1 TO 4
        IF idx < 4 THEN
            dotP = INSTR(startP, ip, ".")
            IF dotP = 0 THEN ParseIpv4% = 0: EXIT FUNCTION
            octStr = MID$(ip, startP, dotP - startP)
            startP = dotP + 1
        ELSE
            IF INSTR(startP, ip, ".") > 0 THEN ParseIpv4% = 0: EXIT FUNCTION
            octStr = MID$(ip, startP)
        END IF
        IF NOT ParseIntStrict%(octStr, parts(idx)) THEN ParseIpv4% = 0: EXIT FUNCTION
        IF parts(idx) < 0 OR parts(idx) > 255 THEN ParseIpv4% = 0: EXIT FUNCTION
    NEXT idx
    o1 = parts(1): o2 = parts(2): o3 = parts(3): o4 = parts(4)
    ParseIpv4% = -1
END FUNCTION

FUNCTION IsLoopbackIp% (ip AS STRING)
    IF ip = "127.0.0.1" OR ip = "::1" OR LCASE$(ip) = "::ffff:127.0.0.1" THEN
        IsLoopbackIp% = -1
    ELSE
        IsLoopbackIp% = 0
    END IF
END FUNCTION

FUNCTION IsLanIp% (ip AS STRING)
    IF IsLoopbackIp%(ip) THEN IsLanIp% = -1: EXIT FUNCTION
    DIM o1 AS INTEGER, o2 AS INTEGER, o3 AS INTEGER, o4 AS INTEGER
    IF ParseIpv4%(ip, o1, o2, o3, o4) THEN
        IF o1 = 10 THEN IsLanIp% = -1: EXIT FUNCTION
        IF o1 = 192 AND o2 = 168 THEN IsLanIp% = -1: EXIT FUNCTION
        IF o1 = 172 AND o2 >= 16 AND o2 <= 31 THEN IsLanIp% = -1: EXIT FUNCTION
        IsLanIp% = 0: EXIT FUNCTION
    END IF
    IF LCASE$(LEFT$(ip, 5)) = "fe80:" THEN IsLanIp% = -1: EXIT FUNCTION
    IsLanIp% = 0
END FUNCTION

FUNCTION IsPeerAllowed% (connAddr AS STRING, policy AS INTEGER)
    DIM ip AS STRING
    ip = ExtractPeerIp$(connAddr)
    IF LEN(ip) = 0 THEN IsPeerAllowed% = 0: EXIT FUNCTION
    IF policy = POL_INTERNET THEN
        IsPeerAllowed% = -1
    ELSEIF policy = POL_LAN THEN
        IsPeerAllowed% = IsLanIp%(ip)
    ELSE
        IsPeerAllowed% = IsLoopbackIp%(ip)
    END IF
END FUNCTION

FUNCTION RunPolicySelfTest% ()
    DIM ok AS INTEGER: ok = -1
    IF NOT IsPeerAllowed%("TCP/IP:4000:127.0.0.1", POL_LOOPBACK) THEN ok = 0
    IF NOT IsPeerAllowed%("TCP/IP:4000:::1", POL_LOOPBACK) THEN ok = 0
    IF IsPeerAllowed%("127.0.0.1", POL_LOOPBACK) THEN ok = 0
    IF IsPeerAllowed%("", POL_LOOPBACK) THEN ok = 0
    IF IsPeerAllowed%("TCP/IP:4000:192.168.1.50", POL_LOOPBACK) THEN ok = 0
    IF IsPeerAllowed%("TCP/IP:4000:10.0.0.5", POL_LOOPBACK) THEN ok = 0
    IF IsPeerAllowed%("TCP/IP:4000:203.0.113.9", POL_LOOPBACK) THEN ok = 0
    IF NOT IsPeerAllowed%("TCP/IP:4000:192.168.1.50", POL_LAN) THEN ok = 0
    IF NOT IsPeerAllowed%("TCP/IP:4000:172.20.1.4", POL_LAN) THEN ok = 0
    IF IsPeerAllowed%("TCP/IP:4000:172.32.0.1", POL_LAN) THEN ok = 0
    IF IsPeerAllowed%("TCP/IP:4000:10.evil.0.1", POL_LAN) THEN ok = 0
    IF IsPeerAllowed%("TCP/IP:4000:192.168.1.999", POL_LAN) THEN ok = 0
    IF IsPeerAllowed%("TCP/IP:4000:203.0.113.9", POL_LAN) THEN ok = 0
    IF NOT IsPeerAllowed%("TCP/IP:4000:203.0.113.9", POL_INTERNET) THEN ok = 0
    IF ok THEN
        PRINT "NETPLAY POLICY SELFTEST PASS"
    ELSE
        PRINT "NETPLAY POLICY SELFTEST FAIL"
    END IF
    RunPolicySelfTest% = ok
END FUNCTION

' --- PORTABLE PRNG, SKYLINE, PHYSICS, AND AI ---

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

SUB ClearSky
    DIM x AS INTEGER, y AS INTEGER
    FOR x = 0 TO SCRW - 1
        FOR y = 0 TO SCRH - 1
            sky(x, y) = 0
        NEXT y
    NEXT x
END SUB

SUB AddBuilding (bx AS INTEGER, bw AS INTEGER, bh AS INTEGER)
    DIM x AS INTEGER, y AS INTEGER
    FOR x = bx TO bx + bw - 1
        IF x >= 0 AND x < SCRW THEN
            FOR y = 0 TO bh - 1
                IF y >= 0 AND y < SCRH THEN sky(x, y) = 1
            NEXT y
        END IF
    NEXT x
END SUB

SUB BuildSkyline
    DIM bx AS INTEGER, bw AS INTEGER, bh AS INTEGER
    ClearSky
    bCount = 0: bx = 0
    DO WHILE bx < SCRW AND bCount < 14
        bw = RandRange%(44, 68)
        IF bx + bw > SCRW THEN bw = SCRW - bx
        IF SCRW - (bx + bw) < 36 THEN bw = SCRW - bx
        bh = RandRange%(85, 225)
        bCount = bCount + 1
        bX(bCount) = bx: bW(bCount) = bw: bH(bCount) = bh
        AddBuilding bx, bw, bh
        bx = bx + bw
    LOOP
    DIM b1 AS INTEGER, b2 AS INTEGER
    b1 = 2: IF b1 > bCount THEN b1 = 1
    b2 = bCount - 1: IF b2 <= b1 THEN b2 = bCount
    pX(1) = bX(b1) + bW(b1) \ 2: pY(1) = bH(b1)
    pX(2) = bX(b2) + bW(b2) \ 2: pY(2) = bH(b2)
END SUB

SUB CarveCrater (xc AS INTEGER, yc AS INTEGER, rad AS INTEGER)
    DIM x AS INTEGER, y AS INTEGER, dx AS LONG, dy AS LONG, r2 AS LONG
    r2 = CLNG(rad) * CLNG(rad)
    FOR y = yc - rad TO yc + rad
        IF y >= 0 AND y < SCRH THEN
            dy = y - yc
            FOR x = xc - rad TO xc + rad
                IF x >= 0 AND x < SCRW THEN
                    dx = x - xc
                    IF dx * dx + dy * dy <= r2 THEN sky(x, y) = 0
                END IF
            NEXT x
        END IF
    NEXT y
END SUB

SUB SimThrow (p AS INTEGER, ang AS INTEGER, pwr AS INTEGER, impX AS INTEGER, impY AS INTEGER, whatOut AS STRING, hitPlayer AS INTEGER)
    DIM s AS DOUBLE, x0 AS DOUBLE, y0 AS DOUBLE, v AS DOUBLE, rad AS DOUBLE
    DIM t AS DOUBLE, nx AS DOUBLE, ny AS DOUBLE
    DIM cx AS INTEGER, cy AS INTEGER, tx AS INTEGER, ty AS INTEGER
    DIM dx AS LONG, dy AS LONG, sx AS INTEGER, sy AS INTEGER
    DIM tMaxX AS DOUBLE, tMaxY AS DOUBLE, tDX AS DOUBLE, tDY AS DOUBLE
    DIM q AS INTEGER
    IF p = 1 THEN s = 1.0# ELSE s = -1.0#
    x0 = pX(p) + s * 8.0#: y0 = pY(p) + 14.0#
    v = VMAX * pwr / 100.0#: rad = ang * PI / 180.0#
    cx = INT(x0 + 0.5#): cy = INT(y0 + 0.5#)
    hitPlayer = 0: whatOut = "OFF": impX = cx: impY = cy
    t = 0.0#
    DO WHILE t < 15.0#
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
            IF cx < 0 OR cx >= SCRW OR cy < 0 THEN
                impX = cx: impY = cy: whatOut = "OFF": EXIT SUB
            END IF
            IF cy < SCRH THEN
                FOR q = 1 TO 2
                    IF cx >= pX(q) - 6 AND cx <= pX(q) + 6 AND cy >= pY(q) AND cy <= pY(q) + 16 THEN
                        impX = cx: impY = cy
                        hitPlayer = q: whatOut = "PLAYER " + _TRIM$(STR$(q))
                        EXIT SUB
                    END IF
                NEXT q
                IF sky(cx, cy) > 0 THEN
                    impX = cx: impY = cy
                    FOR q = 1 TO 2
                        IF CLNG(pX(q) - cx) * (pX(q) - cx) + CLNG(pY(q) + 8 - cy) * (pY(q) + 8 - cy) <= CLNG(CRATER_R + 4) * (CRATER_R + 4) THEN
                            hitPlayer = q: whatOut = "PLAYER " + _TRIM$(STR$(q))
                            EXIT SUB
                        END IF
                    NEXT q
                    whatOut = "SKY": EXIT SUB
                END IF
            END IF
        LOOP
    LOOP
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

SUB ComputeAiForSeat (seat AS INTEGER, tier AS INTEGER, turnNo AS INTEGER, outA AS INTEGER, outP AS INTEGER)
    DIM s AS DOUBLE, opp AS INTEGER
    opp = 3 - seat
    IF seat = 1 THEN s = 1.0# ELSE s = -1.0#
    DIM x0 AS DOUBLE, y0 AS DOUBLE, xt AS DOUBLE, yt AS DOUBLE
    x0 = pX(seat) + s * 8.0#: y0 = pY(seat) + 14.0#
    xt = pX(opp): yt = pY(opp) + 8.0#

    DIM optA AS DOUBLE, bestA AS DOUBLE, bestP AS DOUBLE
    DIM tryA AS DOUBLE, tryP AS DOUBLE, aOff AS INTEGER
    IF wind = 0 THEN
        optA = 45.0#
    ELSE
        optA = 0.5# * ATN(-GRAV / (s * wind)) * 180.0# / PI
        IF optA < 15.0# THEN optA = optA + 90.0#
        IF optA > 75.0# THEN optA = 75.0#
    END IF
    bestA = optA: bestP = 55.0#
    FOR aOff = 0 TO 36 STEP 4
        tryA = optA + aOff
        IF tryA >= 20.0# AND tryA <= 82.0# THEN
            tryP = SolvePower#(x0, y0, xt, yt, s, wind, tryA)
            IF tryP >= 10.0# AND tryP <= 100.0# THEN
                IF tier = 1 OR ArcClearsSky%(x0, y0, s, wind, tryA, tryP, xt) THEN
                    bestA = tryA: bestP = tryP: EXIT FOR
                END IF
            END IF
        END IF
    NEXT aOff

    DIM eA0 AS DOUBLE, eP0 AS DOUBLE, dec AS DOUBLE, sc AS DOUBLE
    IF tier = 1 THEN
        eA0 = 10.0#: eP0 = 14.0#: dec = 0.8#
    ELSEIF tier = 2 THEN
        eA0 = 6.0#: eP0 = 8.0#: dec = 0.65#
    ELSE
        eA0 = 2.0#: eP0 = 3.0#: dec = 0.5#
    END IF
    sc = dec ^ turnNo
    outA = INT(bestA + ((Next15& / 16383.5#) - 1.0#) * eA0 * sc + 0.5#)
    outP = INT(bestP + ((Next15& / 16383.5#) - 1.0#) * eP0 * sc + 0.5#)
    IF outA < 1 THEN outA = 1
    IF outA > 89 THEN outA = 89
    IF outP < 1 THEN outP = 1
    IF outP > 100 THEN outP = 100
END SUB

' --- SERVER TRANSPORT HELPERS ---

SUB SendLine (slot AS INTEGER, lineText AS STRING)
    IF slotH(slot) = 0 THEN EXIT SUB
    IF _CONNECTED(slotH(slot)) = 0 THEN EXIT SUB
    DIM payload AS STRING
    payload = lineText + CHR$(10)
    PUT #slotH(slot), , payload
END SUB

SUB Broadcast (lineText AS STRING)
    DIM k AS INTEGER
    FOR k = 1 TO MAXSLOTS
        IF slotH(k) <> 0 THEN SendLine k, lineText
    NEXT k
END SUB

SUB CloseSlot (slot AS INTEGER)
    IF slotH(slot) <> 0 THEN
        CLOSE #slotH(slot)
        slotH(slot) = 0
    END IF
    slotRole(slot) = 0
    slotBuf(slot) = ""
    slotIac(slot) = 0
    slotSbLen(slot) = 0
    slotLong(slot) = 0
    slotBad(slot) = 0
    slotAddr(slot) = ""
    slotCmdSec(slot) = 0
    slotCmdCnt(slot) = 0
END SUB

FUNCTION FindSeatSlot% (seat AS INTEGER)
    DIM k AS INTEGER
    FOR k = 1 TO MAXSLOTS
        IF slotH(k) <> 0 AND slotRole(k) = seat THEN
            FindSeatSlot% = k: EXIT FUNCTION
        END IF
    NEXT k
    FindSeatSlot% = 0
END FUNCTION

SUB SendSkyState (slot AS INTEGER)
    DIM i AS INTEGER
    SendLine slot, "SEED " + _TRIM$(STR$(matchSeed))
    FOR i = 1 TO bCount
        SendLine slot, "SKY " + _TRIM$(STR$(bX(i))) + " " + _TRIM$(STR$(bW(i))) + " " + _TRIM$(STR$(bH(i)))
    NEXT i
    SendLine slot, "SKYEND"
    SendLine slot, "POS 1 " + _TRIM$(STR$(pX(1))) + " " + _TRIM$(STR$(pY(1)))
    SendLine slot, "POS 2 " + _TRIM$(STR$(pX(2))) + " " + _TRIM$(STR$(pY(2)))
    SendLine slot, "WIND " + _TRIM$(STR$(wind))
    SendLine slot, "SCORE " + _TRIM$(STR$(pScore(1))) + " " + _TRIM$(STR$(pScore(2)))
    IF matchActive THEN SendLine slot, "TURN " + _TRIM$(STR$(curP))
END SUB

SUB SendAsciiMap (slot AS INTEGER)
    DIM row AS INTEGER, col AS INTEGER, wx AS INTEGER, wy AS INTEGER
    DIM lineS AS STRING, ch AS STRING
    SendLine slot, "INFO === QBARRAGE SKYLINE (WIND=" + _TRIM$(STR$(wind)) + " SCORE=" + _TRIM$(STR$(pScore(1))) + "-" + _TRIM$(STR$(pScore(2))) + ") ==="
    FOR row = 15 TO 0 STEP -1
        lineS = ""
        wy = row * 22
        FOR col = 0 TO 63
            wx = col * 10 + 5
            ch = "."
            IF ABS(wx - pX(1)) <= 6 AND ABS(wy - pY(1)) <= 12 THEN
                ch = "1"
            ELSEIF ABS(wx - pX(2)) <= 6 AND ABS(wy - pY(2)) <= 12 THEN
                ch = "2"
            ELSEIF wy < SCRH THEN
                IF sky(wx, wy) > 0 THEN ch = "#"
            END IF
            lineS = lineS + ch
        NEXT col
        SendLine slot, "INFO " + lineS
    NEXT row
    SendLine slot, "INFO ================================================================"
END SUB

SUB StartServerRound
    roundNum = roundNum + 1
    BuildSkyline
    wind = RandRange%(-MAXWIND, MAXWIND)
    curP = ((roundNum - 1) MOD 2) + 1
    aiTurn = 0
    matchActive = -1
    turnStart = TIMER
    AppendLog "ROUND " + _TRIM$(STR$(roundNum)) + " SEED=" + _TRIM$(STR$(matchSeed)) + " WIND=" + _TRIM$(STR$(wind))
    DIM k AS INTEGER
    FOR k = 1 TO MAXSLOTS
        IF slotH(k) <> 0 THEN SendSkyState k
    NEXT k
END SUB

SUB ExecuteServerShot (seat AS INTEGER, ang AS INTEGER, pwr AS INTEGER)
    DIM shotMsg AS STRING
    shotMsg = "SHOT " + _TRIM$(STR$(seat)) + " " + _TRIM$(STR$(ang)) + " " + _TRIM$(STR$(pwr))
    Broadcast shotMsg
    AppendLog shotMsg
    DIM ix AS INTEGER, iy AS INTEGER, whatS AS STRING, hitP AS INTEGER
    SimThrow seat, ang, pwr, ix, iy, whatS, hitP
    DIM impMsg AS STRING
    impMsg = "IMPACT " + _TRIM$(STR$(ix)) + " " + _TRIM$(STR$(iy)) + " " + whatS
    Broadcast impMsg
    AppendLog impMsg
    IF whatS <> "OFF" THEN
        CarveCrater ix, iy, CRATER_R
        Broadcast "CRATER " + _TRIM$(STR$(ix)) + " " + _TRIM$(STR$(iy)) + " " + _TRIM$(STR$(CRATER_R))
    END IF

    IF hitP > 0 THEN
        DIM winner AS INTEGER
        winner = 3 - hitP
        pScore(winner) = pScore(winner) + 1
        Broadcast "SCORE " + _TRIM$(STR$(pScore(1))) + " " + _TRIM$(STR$(pScore(2)))
        AppendLog "SCORE " + _TRIM$(STR$(pScore(1))) + " " + _TRIM$(STR$(pScore(2)))
        IF pScore(winner) >= winScore THEN
            Broadcast "INFO MATCH WINNER PLAYER " + _TRIM$(STR$(winner)) + " (" + pName(winner) + ")"
            Broadcast "BYE match complete"
            matchActive = 0
            matchDone = -1
        ELSE
            StartServerRound
        END IF
    ELSE
        curP = 3 - curP
        turnStart = TIMER
        Broadcast "TURN " + _TRIM$(STR$(curP))
    END IF
END SUB

FUNCTION ParseIntStrict% (s AS STRING, outVal AS LONG)
    DIM t AS STRING, i AS LONG, a AS INTEGER, neg AS INTEGER
    t = _TRIM$(s)
    IF LEN(t) = 0 THEN ParseIntStrict% = 0: EXIT FUNCTION
    i = 1: neg = 0
    IF LEFT$(t, 1) = "-" THEN neg = -1: i = 2
    IF i > LEN(t) THEN ParseIntStrict% = 0: EXIT FUNCTION
    DIM acc AS LONG: acc = 0
    DO WHILE i <= LEN(t)
        a = ASC(MID$(t, i, 1))
        IF a < 48 OR a > 57 THEN ParseIntStrict% = 0: EXIT FUNCTION
        acc = acc * 10 + (a - 48)
        IF acc > 100000 THEN ParseIntStrict% = 0: EXIT FUNCTION
        i = i + 1
    LOOP
    IF neg THEN outVal = -acc ELSE outVal = acc
    ParseIntStrict% = -1
END FUNCTION

SUB HandleClientLine (slot AS INTEGER, lineIn AS STRING)
    DIM raw AS STRING, cmd AS STRING, rest AS STRING, sp AS LONG
    DIM nowSec AS LONG
    nowSec = INT(TIMER)
    IF slotCmdSec(slot) <> nowSec THEN
        slotCmdSec(slot) = nowSec: slotCmdCnt(slot) = 0
    END IF
    slotCmdCnt(slot) = slotCmdCnt(slot) + 1
    IF slotCmdCnt(slot) > 30 THEN
        SendLine slot, "ERR rate limit exceeded"
        EXIT SUB
    END IF

    raw = _TRIM$(lineIn)
    IF LEN(raw) = 0 THEN EXIT SUB
    sp = INSTR(raw, " ")
    IF sp > 0 THEN
        cmd = UCASE$(LEFT$(raw, sp - 1))
        rest = _TRIM$(MID$(raw, sp + 1))
    ELSE
        cmd = UCASE$(raw)
        rest = ""
    END IF

    SELECT CASE cmd
        CASE "PING"
            SendLine slot, "PONG"
        CASE "HELP"
            SendLine slot, "INFO COMMANDS: NAME <text> | FIRE <0..90> <1..100> | SAY <text> | MAP | STATUS | PING | WATCH | QUIT"
        CASE "STATUS"
            DIM remSec AS LONG
            IF matchActive THEN
                remSec = INT(turnTimeout - (TIMER - turnStart))
                IF remSec < 0 THEN remSec = 0
                SendLine slot, "INFO STATUS ROUND=" + _TRIM$(STR$(roundNum)) + " TURN=P" + _TRIM$(STR$(curP)) + " WIND=" + _TRIM$(STR$(wind)) + " SCORE=" + _TRIM$(STR$(pScore(1))) + "-" + _TRIM$(STR$(pScore(2))) + " REMAIN=" + _TRIM$(STR$(remSec)) + "s"
            ELSE
                SendLine slot, "INFO STATUS WAITING FOR PLAYERS"
            END IF
        CASE "MAP"
            IF matchActive THEN SendAsciiMap slot ELSE SendLine slot, "INFO waiting for match start"
        CASE "QUIT"
            DIM qRole AS INTEGER: qRole = slotRole(slot)
            SendLine slot, "BYE goodbye"
            CloseSlot slot
            IF matchActive AND (qRole = 1 OR qRole = 2) THEN
                Broadcast "BYE player " + _TRIM$(STR$(qRole)) + " quit"
                matchActive = 0: matchDone = -1
            END IF
        CASE "WATCH"
            IF matchActive THEN
                SendLine slot, "ERR match already started"
            ELSE
                slotRole(slot) = 3
                SendLine slot, "SPEC"
            END IF
        CASE "NAME"
            IF slotRole(slot) <> 1 AND slotRole(slot) <> 2 THEN
                SendLine slot, "ERR spectators cannot set player name"
            ELSEIF LEN(rest) = 0 OR LEN(rest) > 16 THEN
                SendLine slot, "ERR name must be 1 to 16 printable chars"
            ELSE
                pName(slotRole(slot)) = rest
                Broadcast "INFO P" + _TRIM$(STR$(slotRole(slot))) + " IS " + rest
            END IF
        CASE "SAY"
            IF slotRole(slot) <> 1 AND slotRole(slot) <> 2 THEN
                SendLine slot, "ERR spectators cannot chat"
            ELSEIF LEN(rest) = 0 OR LEN(rest) > 80 THEN
                SendLine slot, "ERR say must be 1 to 80 printable chars"
            ELSE
                Broadcast "SAY " + _TRIM$(STR$(slotRole(slot))) + " " + rest
            END IF
        CASE "FIRE"
            IF slotRole(slot) <> 1 AND slotRole(slot) <> 2 THEN
                SendLine slot, "ERR spectators cannot fire"
            ELSEIF NOT matchActive THEN
                SendLine slot, "ERR match not active"
            ELSEIF slotRole(slot) <> curP THEN
                SendLine slot, "ERR not your turn"
            ELSE
                DIM sp2 AS LONG, aStr AS STRING, pStr AS STRING
                DIM aVal AS LONG, pVal AS LONG
                sp2 = INSTR(rest, " ")
                IF sp2 = 0 THEN
                    SendLine slot, "ERR usage: FIRE angle power"
                ELSE
                    aStr = LEFT$(rest, sp2 - 1)
                    pStr = _TRIM$(MID$(rest, sp2 + 1))
                    IF INSTR(pStr, " ") > 0 OR NOT ParseIntStrict%(aStr, aVal) OR NOT ParseIntStrict%(pStr, pVal) THEN
                        SendLine slot, "ERR angle and power must be integers"
                    ELSEIF aVal < 0 OR aVal > 90 OR pVal < 1 OR pVal > 100 THEN
                        SendLine slot, "ERR range: angle 0..90 power 1..100"
                    ELSE
                        ExecuteServerShot curP, aVal, pVal
                    END IF
                END IF
            END IF
        CASE ELSE
            SendLine slot, "ERR unknown command"
    END SELECT
END SUB

SUB FeedServerBytes (slot AS INTEGER, chunk AS STRING)
    ' Strips Telnet IAC sequences (0xFF) with proper 4-state FSM and
    ' frames LF-terminated lines <= 120 bytes (capped per tick).
    DIM i AS LONG, b AS INTEGER, lim AS LONG
    lim = LEN(chunk): IF lim > 4096 THEN lim = 4096
    FOR i = 1 TO lim
        IF slotH(slot) = 0 THEN EXIT SUB
        b = ASC(MID$(chunk, i, 1))
        IF slotIac(slot) = 1 THEN
            IF b = 255 THEN
                slotIac(slot) = 0
            ELSEIF b = 251 OR b = 252 OR b = 253 OR b = 254 THEN
                slotIac(slot) = 2 ' WILL/WONT/DO/DONT + 1 option byte
            ELSEIF b = 250 THEN
                slotIac(slot) = 3: slotSbLen(slot) = 0 ' SB subnegotiation
            ELSE
                slotIac(slot) = 0
            END IF
        ELSEIF slotIac(slot) = 2 THEN
            slotIac(slot) = 0
        ELSEIF slotIac(slot) = 3 THEN
            slotSbLen(slot) = slotSbLen(slot) + 1
            IF b = 255 THEN
                slotIac(slot) = 4 ' Expect SE (240)
            ELSEIF slotSbLen(slot) > 64 THEN
                slotIac(slot) = 0 ' Cap runaway SB subnegotiation
            END IF
        ELSEIF slotIac(slot) = 4 THEN
            IF b = 240 THEN slotIac(slot) = 0 ELSE slotIac(slot) = 3
        ELSE
            IF b = 255 THEN
                slotIac(slot) = 1
            ELSEIF b = 13 THEN
                ' Ignore CR before LF
            ELSEIF b = 10 THEN
                IF slotLong(slot) THEN
                    SendLine slot, "ERR line exceeds 120 bytes"
                ELSEIF slotBad(slot) THEN
                    SendLine slot, "ERR non-printable byte in line"
                ELSE
                    HandleClientLine slot, slotBuf(slot)
                END IF
                slotBuf(slot) = ""
                slotLong(slot) = 0
                slotBad(slot) = 0
            ELSEIF b < 32 OR b > 126 THEN
                slotBad(slot) = -1
            ELSE
                IF LEN(slotBuf(slot)) >= MAXLINE THEN
                    slotLong(slot) = -1
                ELSE
                    slotBuf(slot) = slotBuf(slot) + CHR$(b)
                END IF
            END IF
        END IF
    NEXT i
END SUB

SUB RunServer (portNum AS LONG, policy AS INTEGER)
    DIM hostH AS LONG
    hostH = _OPENHOST("TCP/IP:" + _TRIM$(STR$(portNum)))
    IF hostH = 0 THEN
        PRINT "ERROR: failed to open TCP host on port " + _TRIM$(STR$(portNum))
        SYSTEM 1
    END IF

    PRINT "QBARRAGE SERVER LISTENING ON PORT " + _TRIM$(STR$(portNum)) + " (SEED=" + _TRIM$(STR$(matchSeed)) + ")"
    PRINT "NOTICE: OS sees port " + _TRIM$(STR$(portNum)) + " as open; telnet-style protocol is cleartext."
    IF policy = POL_LOOPBACK THEN
        PRINT "POLICY: loopback-only accept (127.0.0.1 / ::1 only; others dropped before HELLO)"
    ELSEIF policy = POL_LAN THEN
        PRINT "POLICY: LAN opt-in (loopback + RFC1918 private addresses)"
    ELSE
        PRINT "POLICY: INTERNET opt-in (all peers accepted; cleartext warning acknowledged)"
    END IF
    IF vsAiTier > 0 THEN PRINT "MODE: 1P vs built-in AI (tier " + _TRIM$(STR$(vsAiTier)) + ")"

    SeedPrng matchSeed
    pName(1) = "SYSOP-1": pName(2) = "SYSOP-2"
    IF vsAiTier > 0 THEN pName(2) = "BOT-T" + _TRIM$(STR$(vsAiTier))
    pScore(1) = 0: pScore(2) = 0
    roundNum = 0: matchActive = 0: matchDone = 0

    DIM conn AS LONG, addr AS STRING, k AS INTEGER, freeS AS INTEGER
    DIM chunk AS STRING
    DO
        ' 1. Accept new connections and enforce accept policy BEFORE sending a single byte
        conn = _OPENCONNECTION(hostH)
        IF conn <> 0 THEN
            addr = _CONNECTIONADDRESS(conn)
            IF NOT IsPeerAllowed%(addr, policy) THEN
                PRINT "[drop] non-allowed peer before HELLO: " + addr
                CLOSE #conn
            ELSE
                freeS = 0
                FOR k = 1 TO MAXSLOTS
                    IF slotH(k) = 0 THEN freeS = k: EXIT FOR
                NEXT k
                IF freeS = 0 THEN
                    CLOSE #conn
                ELSE
                    slotH(freeS) = conn
                    slotAddr(freeS) = addr
                    slotBuf(freeS) = "": slotIac(freeS) = 0: slotSbLen(freeS) = 0
                    slotLong(freeS) = 0: slotBad(freeS) = 0
                    slotCmdSec(freeS) = 0: slotCmdCnt(freeS) = 0
                    IF FindSeatSlot%(1) = 0 THEN
                        slotRole(freeS) = 1
                    ELSEIF vsAiTier = 0 AND FindSeatSlot%(2) = 0 THEN
                        slotRole(freeS) = 2
                    ELSE
                        slotRole(freeS) = 3
                    END IF
                    PRINT "[accept] slot=" + _TRIM$(STR$(freeS)) + " role=" + _TRIM$(STR$(slotRole(freeS))) + " peer=" + addr
                    SendLine freeS, "HELLO qbarrage 1"
                    IF slotRole(freeS) = 1 OR slotRole(freeS) = 2 THEN
                        SendLine freeS, "SEAT " + _TRIM$(STR$(slotRole(freeS)))
                    ELSE
                        SendLine freeS, "SPEC"
                    END IF
                    IF matchActive THEN SendSkyState freeS
                END IF
            END IF
        END IF

        ' 2. Start match once seats are filled
        IF NOT matchActive AND NOT matchDone THEN
            IF FindSeatSlot%(1) > 0 AND (vsAiTier > 0 OR FindSeatSlot%(2) > 0) THEN
                StartServerRound
            END IF
        END IF

        ' 3. Built-in server AI turn if --vs-ai enabled
        IF matchActive AND vsAiTier > 0 AND curP = 2 THEN
            DIM aiA AS INTEGER, aiP AS INTEGER
            ComputeAiForSeat 2, vsAiTier, aiTurn, aiA, aiP
            aiTurn = aiTurn + 1
            ExecuteServerShot 2, aiA, aiP
        END IF

        ' 4. Read incoming TCP chunks from every connected slot
        FOR k = 1 TO MAXSLOTS
            IF slotH(k) <> 0 THEN
                IF _CONNECTED(slotH(k)) = 0 THEN
                    PRINT "[disconnect] slot=" + _TRIM$(STR$(k)) + " role=" + _TRIM$(STR$(slotRole(k)))
                    DIM lostRole AS INTEGER: lostRole = slotRole(k)
                    CloseSlot k
                    IF matchActive AND (lostRole = 1 OR lostRole = 2) THEN
                        Broadcast "BYE player " + _TRIM$(STR$(lostRole)) + " disconnected"
                        matchActive = 0: matchDone = -1
                    END IF
                ELSE
                    chunk = ""
                    GET #slotH(k), , chunk
                    IF LEN(chunk) > 0 THEN FeedServerBytes k, chunk
                END IF
            END IF
        NEXT k

        ' 5. Turn timeout check (60s default)
        IF matchActive THEN
            DIM elapsed AS DOUBLE
            elapsed = TIMER - turnStart
            IF elapsed < 0 THEN elapsed = elapsed + 86400.0#
            IF elapsed >= turnTimeout THEN
                Broadcast "INFO P" + _TRIM$(STR$(curP)) + " FORFEITED TURN (TIMEOUT)"
                curP = 3 - curP
                turnStart = TIMER
                Broadcast "TURN " + _TRIM$(STR$(curP))
            END IF
        END IF

        ' 6. Exit or reset once a match ends and all clients drain
        IF matchDone THEN
            _DELAY 0.25
            FOR k = 1 TO MAXSLOTS
                CloseSlot k
            NEXT k
            IF keepAlive THEN
                matchSeed = ((matchSeed * 73 + 1337) MOD 89999) + 10000
                SeedPrng matchSeed
                pScore(1) = 0: pScore(2) = 0
                pName(1) = "SYSOP-1": pName(2) = "SYSOP-2"
                IF vsAiTier > 0 THEN pName(2) = "BOT-T" + _TRIM$(STR$(vsAiTier))
                roundNum = 0: matchActive = 0: matchDone = 0
                PRINT "[keep-alive] ready for next match (SEED=" + _TRIM$(STR$(matchSeed)) + ")"
            ELSE
                EXIT DO
            END IF
        END IF

        _LIMIT 60
    LOOP

    CLOSE #hostH
    PRINT "SERVER SHUTDOWN CLEAN"
END SUB

' --- TERMINAL CLIENT (--join) AND AUTOMATED BOT CLIENT (--bot) ---

SUB RunClient (hostPort AS STRING, isBot AS INTEGER, tier AS INTEGER)
    DIM colPos AS LONG, host AS STRING, portS AS STRING
    colPos = INSTR(hostPort, ":")
    IF colPos = 0 THEN
        host = hostPort: portS = "4000"
    ELSE
        host = LEFT$(hostPort, colPos - 1)
        portS = MID$(hostPort, colPos + 1)
    END IF

    DIM c AS LONG
    c = _OPENCLIENT("TCP/IP:" + portS + ":" + host)
    IF c = 0 THEN
        PRINT "ERROR: could not connect to " + host + ":" + portS
        SYSTEM 1
    END IF

    PRINT "CONNECTED TO " + host + ":" + portS
    SeedPrng (INT(TIMER * 100) MOD 89999) + 10000
    DIM rx AS STRING, chunk AS STRING, nl AS LONG, lineIn AS STRING
    DIM mySeat AS INTEGER, botTurn AS INTEGER, myTurn AS INTEGER
    mySeat = 0: botTurn = 0: myTurn = 0
    ClearSky

    DIM outMsg AS STRING
    IF isBot = 1 THEN
        outMsg = "NAME QBOT-" + _TRIM$(STR$(tier)) + CHR$(10)
        PUT #c, , outMsg
    ELSEIF isBot = 2 THEN
        outMsg = "WATCH" + CHR$(10)
        PUT #c, , outMsg
    END IF

    DO WHILE _CONNECTED(c) <> 0
        chunk = ""
        GET #c, , chunk
        IF LEN(chunk) > 0 THEN
            rx = rx + chunk
            IF LEN(rx) > 8192 THEN rx = RIGHT$(rx, 4096)
            DO
                nl = INSTR(rx, CHR$(10))
                IF nl = 0 THEN EXIT DO
                lineIn = LEFT$(rx, nl - 1)
                rx = MID$(rx, nl + 1)
                IF LEN(lineIn) > 0 AND RIGHT$(lineIn, 1) = CHR$(13) THEN
                    lineIn = LEFT$(lineIn, LEN(lineIn) - 1)
                END IF
                PRINT "< " + lineIn
                ProcessClientLine lineIn, mySeat, myTurn, botTurn
                IF isBot <> 1 AND (lineIn = "SKYEND" OR LEFT$(lineIn, 7) = "CRATER ") THEN
                    PrintLocalAsciiMap
                END IF
                IF LEFT$(lineIn, 4) = "BYE " OR lineIn = "BYE" THEN EXIT DO
            LOOP
        END IF

        IF myTurn AND mySeat > 0 AND isBot <> 2 THEN
            myTurn = 0
            IF isBot = 1 THEN
                DIM bA AS INTEGER, bP AS INTEGER
                ComputeAiForSeat mySeat, tier, botTurn, bA, bP
                botTurn = botTurn + 1
                outMsg = "FIRE " + _TRIM$(STR$(bA)) + " " + _TRIM$(STR$(bP)) + CHR$(10)
                PRINT "> FIRE " + _TRIM$(STR$(bA)) + " " + _TRIM$(STR$(bP))
                PUT #c, , outMsg
            ELSE
                DIM cmdIn AS STRING, tmpA AS LONG
                LINE INPUT "cmd (ang pwr | FIRE a p | SAY msg | MAP | QUIT)> ", cmdIn
                cmdIn = _TRIM$(cmdIn)
                IF LEN(cmdIn) > 0 THEN
                    DIM sp0 AS LONG: sp0 = INSTR(cmdIn, " ")
                    IF sp0 > 0 AND ParseIntStrict%(LEFT$(cmdIn, sp0 - 1), tmpA) THEN
                        cmdIn = "FIRE " + cmdIn
                    END IF
                    outMsg = cmdIn + CHR$(10)
                    PUT #c, , outMsg
                END IF
            END IF
        END IF

        _LIMIT 60
    LOOP

    CLOSE #c
    PRINT "DISCONNECTED"
END SUB

SUB ProcessClientLine (lineIn AS STRING, mySeat AS INTEGER, myTurn AS INTEGER, botTurn AS INTEGER)
    DIM sp AS LONG, tok AS STRING, rest AS STRING
    sp = INSTR(lineIn, " ")
    IF sp > 0 THEN
        tok = LEFT$(lineIn, sp - 1)
        rest = _TRIM$(MID$(lineIn, sp + 1))
    ELSE
        tok = lineIn: rest = ""
    END IF

    SELECT CASE tok
        CASE "SEAT"
            mySeat = VAL(rest)
        CASE "SEED"
            ClearSky: ClearTrailGrid: botTurn = 0
        CASE "SHOT"
            DIM s1 AS LONG, s2 AS LONG
            s1 = INSTR(rest, " "): s2 = INSTR(s1 + 1, rest, " ")
            IF s1 > 0 AND s2 > s1 THEN
                TraceClientShot VAL(LEFT$(rest, s1 - 1)), VAL(MID$(rest, s1 + 1, s2 - s1 - 1)), VAL(MID$(rest, s2 + 1))
            END IF
        CASE "SKY"
            DIM p1 AS LONG, p2 AS LONG, bx AS INTEGER, bw AS INTEGER, bh AS INTEGER
            p1 = INSTR(rest, " "): p2 = INSTR(p1 + 1, rest, " ")
            IF p1 > 0 AND p2 > p1 THEN
                bx = VAL(LEFT$(rest, p1 - 1))
                bw = VAL(MID$(rest, p1 + 1, p2 - p1 - 1))
                bh = VAL(MID$(rest, p2 + 1))
                AddBuilding bx, bw, bh
            END IF
        CASE "POS"
            DIM q1 AS LONG, q2 AS LONG, sn AS INTEGER
            q1 = INSTR(rest, " "): q2 = INSTR(q1 + 1, rest, " ")
            IF q1 > 0 AND q2 > q1 THEN
                sn = VAL(LEFT$(rest, q1 - 1))
                IF sn = 1 OR sn = 2 THEN
                    pX(sn) = VAL(MID$(rest, q1 + 1, q2 - q1 - 1))
                    pY(sn) = VAL(MID$(rest, q2 + 1))
                END IF
            END IF
        CASE "WIND"
            wind = VAL(rest)
        CASE "CRATER"
            DIM r1 AS LONG, r2 AS LONG, cx AS INTEGER, cy AS INTEGER, cr AS INTEGER
            r1 = INSTR(rest, " "): r2 = INSTR(r1 + 1, rest, " ")
            IF r1 > 0 AND r2 > r1 THEN
                cx = VAL(LEFT$(rest, r1 - 1))
                cy = VAL(MID$(rest, r1 + 1, r2 - r1 - 1))
                cr = VAL(MID$(rest, r2 + 1))
                CarveCrater cx, cy, cr
            END IF
        CASE "TURN"
            IF VAL(rest) = mySeat THEN myTurn = -1
    END SELECT
END SUB

SUB ClearTrailGrid
    DIM r AS INTEGER, c AS INTEGER
    FOR c = 0 TO 61
        FOR r = 0 TO 13
            trailGrid(c, r) = 0
        NEXT r
    NEXT c
END SUB

SUB TraceClientShot (seat AS INTEGER, ang AS INTEGER, pwr AS INTEGER)
    ClearTrailGrid
    DIM s AS DOUBLE, x0 AS DOUBLE, y0 AS DOUBLE, v AS DOUBLE, rad AS DOUBLE
    DIM t AS DOUBLE, nx AS DOUBLE, ny AS DOUBLE, gc AS INTEGER, gr AS INTEGER
    IF seat = 1 THEN s = 1.0# ELSE s = -1.0#
    x0 = pX(seat) + s * 8.0#: y0 = pY(seat) + 14.0#
    v = VMAX * pwr / 100.0#: rad = ang * PI / 180.0#
    t = DT
    DO WHILE t < 10.0#
        nx = x0 + s * v * COS(rad) * t + 0.5# * wind * t * t
        ny = y0 + v * SIN(rad) * t - 0.5# * GRAV * t * t
        IF nx < 0 OR nx >= SCRW OR ny < 0 THEN EXIT DO
        gc = INT((nx - 10) / 10.0#): gr = INT(ny / 24.0#)
        IF gc >= 0 AND gc <= 61 AND gr >= 0 AND gr <= 13 THEN
            trailGrid(gc, gr) = 1
        END IF
        IF ny < SCRH THEN
            IF sky(INT(nx), INT(ny)) > 0 THEN
                IF gc >= 0 AND gc <= 61 AND gr >= 0 AND gr <= 13 THEN trailGrid(gc, gr) = 2
                EXIT DO
            END IF
        END IF
        t = t + DT * 2.0#
    LOOP
END SUB

SUB PrintLocalAsciiMap
    DIM row AS INTEGER, col AS INTEGER, wx AS INTEGER, wy AS INTEGER
    DIM lineS AS STRING, ch AS STRING
    DIM cPre AS STRING, cRst AS STRING
    IF ansiMode = 1 THEN
        cPre = CHR$(27) + "[92m": cRst = CHR$(27) + "[0m"
    ELSEIF ansiMode = 2 THEN
        cPre = CHR$(27) + "[93m": cRst = CHR$(27) + "[0m"
    ELSE
        cPre = "": cRst = ""
    END IF
    PRINT cPre + "+--- SKYLINE (WIND=" + _TRIM$(STR$(wind)) + ") --------------------------------------+" + cRst
    FOR row = 13 TO 0 STEP -1
        lineS = "|"
        wy = row * 24
        FOR col = 0 TO 61
            wx = col * 10 + 10
            ch = " "
            IF ABS(wx - pX(1)) <= 6 AND ABS(wy - pY(1)) <= 14 THEN
                ch = "1"
            ELSEIF ABS(wx - pX(2)) <= 6 AND ABS(wy - pY(2)) <= 14 THEN
                ch = "2"
            ELSEIF trailGrid(col, row) = 2 THEN
                ch = "*"
            ELSEIF wy < SCRH THEN
                IF sky(wx, wy) > 0 THEN
                    ch = "#"
                ELSEIF trailGrid(col, row) = 1 THEN
                    ch = "."
                END IF
            ELSEIF trailGrid(col, row) = 1 THEN
                ch = "."
            END IF
            lineS = lineS + ch
        NEXT col
        PRINT cPre + lineS + "|" + cRst
    NEXT row
    PRINT cPre + "+--------------------------------------------------------------+" + cRst
END SUB

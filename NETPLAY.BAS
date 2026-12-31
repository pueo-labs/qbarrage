$CONSOLE:ONLY
OPTION _EXPLICIT
' NETPLAY.BAS - Network chapter for qbarrage (docs/protocol.md v1).
' The ONLY file in qbarrage allowed to open TCP sockets.
' Modes:
'   --serve [port]  Headless authoritative TCP server (default port 4000)
'   --host  [port]  Alias for --serve
'   --join host:port  Terminal TCP client with live ASCII skyline
'   --bot  host:port  Automated AI TCP client (protocol v1)
'   --watch host:port  Read-only spectator terminal
'   --test-policy   Unit self-test for peer policy and the Windows key table

CONST SCRW = 640, SCRH = 400
CONST GRAV = 200.0#, VMAX = 357.7708763999664#
CONST TICKS_PER_SEC = 60, DT = 1.0# / TICKS_PER_SEC, PI = 3.141592653589793#
CONST LAUNCH_DX = 8, LAUNCH_DY = 14
CONST BOX_HALF_W = 6, BOX_Y_MIN = 0, BOX_Y_MAX = 16
CONST SPLASH_DX = 0, SPLASH_DY = 8
CONST FLIGHT_MAX = 15.0#
CONST MAXWIND = 60, CRATER_R = 12, SPLASH_R = CRATER_R + 4, MAXLINE = 120
CONST DEFAULT_WINSCORE = 3, DEFAULT_TURNTIMEOUT = 60.0#
CONST MAXSLOTS = 8
CONST FLOODLINES = 300, MAXFORFEIT = 3
CONST MAXPART = 24, PARTTIME = 0.25#
CONST MAXOUTBUF = 65536 ' per-slot outbox flush cap (well above 1300-crater snapshot)
CONST ARENA_MAXTURNS = 30
CONST REF_FLOOR = -1, REF_CEILING = -2
CONST SEQ_STOP_THRESHOLD = 40.0#

' Slot roles. A new connection is PENDING until it asks for a role or its
' wait runs out, so a watcher never holds a seat even for one frame.
CONST ROLE_SPEC = 3, ROLE_PENDING = 4

' Crater centers in one round are more than CRATER_R apart, because each one
' lands on a pixel no earlier crater cleared. Disc packing then allows at most
' 1239 of them on the tallest skyline (docs/protocol.md), so this never fills.
CONST MAXCRATERS = 1300

' Terminal client states
CONST CS_HELLO = 0 ' waiting for the server greeting
CONST CS_LOBBY = 1 ' connected, no round yet
CONST CS_SYNC = 2 ' receiving a round snapshot
CONST CS_IDLE = 3 ' round running, someone else throws
CONST CS_DRAFT = 4 ' this seat throws, nothing sent
CONST CS_VERDICT = 5 ' FIRE sent, server has not answered
CONST CS_BYE = 6 ' server said goodbye

' Where the terminal client reads local commands
CONST IN_NONE = 0, IN_KEYS = 1, IN_FILE = 2, IN_LINE = 3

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
DIM SHARED slotSince(1 TO MAXSLOTS) AS DOUBLE
DIM SHARED slotLnSec(1 TO MAXSLOTS) AS LONG, slotLnCnt(1 TO MAXSLOTS) AS INTEGER
DIM SHARED idleTurns(1 TO 2) AS INTEGER, lobbyWait AS DOUBLE
DIM SHARED slotRest(1 TO MAXSLOTS) AS STRING ' received, not yet handled
DIM SHARED slotOut(1 TO MAXSLOTS) AS STRING ' queued outgoing lines, flushed per tick
DIM SHARED partH(1 TO MAXPART) AS LONG, partT(1 TO MAXPART) AS DOUBLE
DIM SHARED logErr AS INTEGER ' set by the LogTrouble trap
DIM SHARED seatWait AS DOUBLE
DIM SHARED cratN AS INTEGER
DIM SHARED cratX(1 TO MAXCRATERS) AS INTEGER, cratY(1 TO MAXCRATERS) AS INTEGER
DIM SHARED arenaPairs AS INTEGER, arenaPair AS INTEGER, arenaLeg AS INTEGER
DIM SHARED arenaAgentSeat AS INTEGER, arenaAiSeat AS INTEGER, arenaAgentSlot AS INTEGER
DIM SHARED arenaAgentName AS STRING, arenaSkyPrng AS _INTEGER64
DIM SHARED arenaWins AS LONG, arenaLosses AS LONG, arenaUnfinished AS LONG
DIM SHARED arenaRoundTurns AS INTEGER, arenaTotalTurns AS LONG
DIM SHARED saveBCount AS INTEGER
DIM SHARED saveBX(1 TO 14) AS INTEGER, saveBW(1 TO 14) AS INTEGER, saveBH(1 TO 14) AS INTEGER
DIM SHARED savePX(1 TO 2) AS INTEGER, savePY(1 TO 2) AS INTEGER, saveWind AS INTEGER
DIM SHARED arenaStop AS INTEGER, refRows AS INTEGER
DIM SHARED arenaStoppedEarly AS INTEGER, arenaPairsDone AS INTEGER
DIM SHARED arenaLeg1Outcome AS INTEGER
DIM SHARED seqPos(1 TO 3) AS DOUBLE, seqNeg(1 TO 3) AS DOUBLE
DIM SHARED arenaSeqE AS DOUBLE

DIM SHARED cliState AS INTEGER, cliSeat AS INTEGER, cliConn AS LONG
DIM SHARED cliError AS STRING, cliBot AS INTEGER, cliTier AS INTEGER
DIM SHARED cliBotTurn AS INTEGER, cliGot AS INTEGER, cliSkyN AS INTEGER
DIM SHARED shotP AS INTEGER, shotA AS INTEGER, shotPw AS INTEGER
DIM SHARED shotStep AS INTEGER ' 0 none, 1 SHOT seen, 2 needs CRATER
DIM SHARED shotX AS INTEGER, shotY AS INTEGER
DIM SHARED inMode AS INTEGER, inPath AS STRING, inPos AS LONG, inPart AS STRING
DIM SHARED draft AS STRING, promptOn AS INTEGER, promptLen AS INTEGER
DIM SHARED ttyH AS LONG, escSkip AS INTEGER, shiftOn AS INTEGER

CHDIR _STARTDIR$

DIM puzzlePair(1 TO 2) AS LONG
DIM puzzleSeat AS INTEGER, seatVal AS LONG
DIM mode AS STRING, portNum AS LONG, joinSpec AS STRING
DIM policy AS INTEGER, botTier AS INTEGER, benchRounds AS INTEGER
DIM benchT1 AS INTEGER, benchT2 AS INTEGER
mode = "help": portNum = 4000: policy = POL_LOOPBACK: puzzleSeat = 1
winScore = DEFAULT_WINSCORE: turnTimeout = DEFAULT_TURNTIMEOUT: vsAiTier = 0: botTier = 2
keepAlive = 0: logPath = "": ansiMode = 0: seatWait = 3.0#: lobbyWait = 900.0#
inMode = IN_KEYS: inPath = ""
benchRounds = 10: benchT1 = 2: benchT2 = 3
arenaPairs = 0: arenaAgentSeat = 1: arenaAiSeat = 2
arenaStop = 0: refRows = 0
matchSeed = (INT(TIMER * 100) MOD 89999) + 10000

DIM i AS LONG, arg AS STRING, arenaVal AS LONG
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
    ELSEIF arg = "--puzzle" THEN
        IF i + 2 > _COMMANDCOUNT THEN PRINT "Puzzle needs angle and power": SYSTEM 2
        IF NOT ReadInts%(COMMAND$(i + 1) + " " + COMMAND$(i + 2), 2, puzzlePair()) THEN PRINT "Invalid puzzle guess": SYSTEM 2
        IF puzzlePair(1) < 0 OR puzzlePair(1) > 90 OR puzzlePair(2) < 1 OR puzzlePair(2) > 100 THEN PRINT "Use angle 0..90, power 1..100": SYSTEM 2
        i = i + 2: mode = "puzzle"
    ELSEIF arg = "--seat" THEN
        IF i + 1 > _COMMANDCOUNT THEN PRINT "Seat needs 1 or 2": SYSTEM 2
        IF NOT ParseIntStrict%(COMMAND$(i + 1), seatVal) THEN PRINT "Seat must be 1 or 2": SYSTEM 2
        IF seatVal <> 1 AND seatVal <> 2 THEN PRINT "Seat must be 1 or 2": SYSTEM 2
        i = i + 1: puzzleSeat = CINT(seatVal)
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
    ELSEIF arg = "--arena" THEN
        IF i >= _COMMANDCOUNT THEN PRINT "Arena needs a skyline pair count >= 1": SYSTEM 2
        i = i + 1
        IF NOT ParseIntStrict%(COMMAND$(i), arenaVal) THEN PRINT "Invalid --arena count": SYSTEM 2
        IF arenaVal < 1 OR arenaVal > 10000 THEN PRINT "Arena count must be 1..10000": SYSTEM 2
        arenaPairs = CINT(arenaVal)
    ELSEIF arg = "--arena-stop" THEN
        arenaStop = -1
    ELSEIF arg = "--ref-rows" THEN
        refRows = -1
    ELSEIF arg = "--tier" AND i < _COMMANDCOUNT THEN
        i = i + 1: botTier = VAL(COMMAND$(i))
    ELSEIF arg = "--turn-timeout" AND i < _COMMANDCOUNT THEN
        i = i + 1: turnTimeout = VAL(COMMAND$(i))
        IF turnTimeout < 2.0# THEN turnTimeout = 2.0#
    ELSEIF arg = "--lobby-wait" AND i < _COMMANDCOUNT THEN
        i = i + 1: lobbyWait = VAL(COMMAND$(i))
        IF lobbyWait < 1.0# THEN lobbyWait = 1.0#
        IF lobbyWait > 86400.0# THEN lobbyWait = 86400.0#
    ELSEIF arg = "--seat-wait" AND i < _COMMANDCOUNT THEN
        i = i + 1: seatWait = VAL(COMMAND$(i))
        ' Leave time for a WATCH that is already on its way
        IF seatWait < 0.25# THEN seatWait = 0.25#
        IF seatWait > 60.0# THEN seatWait = 60.0#
    ELSEIF arg = "--input" AND i < _COMMANDCOUNT THEN
        i = i + 1: inPath = COMMAND$(i): inMode = IN_FILE
    ELSEIF arg = "--line-input" THEN
        inMode = IN_LINE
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

IF arenaPairs > 0 THEN
    IF mode <> "serve" THEN
        PRINT "ERROR: --arena requires --serve and --vs-ai 1|2|3"
        SYSTEM 2
    END IF
    IF vsAiTier = 0 THEN
        PRINT "ERROR: --arena requires --vs-ai 1|2|3"
        SYSTEM 2
    END IF
END IF
IF arenaStop AND arenaPairs = 0 THEN
    PRINT "ERROR: --arena-stop requires --arena K"
    SYSTEM 2
END IF
IF refRows AND arenaPairs = 0 AND mode <> "bench" THEN
    PRINT "ERROR: --ref-rows requires --arena K or --bench"
    SYSTEM 2
END IF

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
    CASE "puzzle"
        PuzzleMap CINT(puzzlePair(1)), CINT(puzzlePair(2)), puzzleSeat
    CASE "bench"
        RunArenaBench benchRounds, benchT1, benchT2
    CASE ELSE
        PrintUsage
END SELECT
SYSTEM 0

LogTrouble:
logErr = ERR
RESUME NEXT

SUB PrintUsage
    PRINT "qbarrage NETPLAY (protocol v1)"
    PRINT "Usage:"
    PRINT "  netplay --serve [port] [--seed N] [--vs-ai 1|2|3] [--arena K] [--arena-stop] [--ref-rows] [--seat-wait sec] [--lobby-wait sec] [--keep-alive] [--log file] [--lan|--internet]"
    PRINT "  netplay --join  host:port [--ansi|--amber] [--input file|--line-input]"
    PRINT "  netplay --watch host:port [--ansi|--amber] [--input file]"
    PRINT "  netplay --bot   host:port [--tier 1|2|3]"
    PRINT "  netplay --puzzle angle power [--seed N] [--seat 1|2]"
    PRINT "  netplay --bench [rounds] [--t1 1|2|3] [--t2 1|2|3] [--seed N] [--ref-rows]"
    PRINT "  netplay --test-policy"
END SUB

SUB RunArenaBench (rounds AS INTEGER, t1 AS INTEGER, t2 AS INTEGER)
    ' Side A (tier t1) meets side B (tier t2). Every skyline and wind is
    ' played twice with the rooftops swapped, so neither side can profit from
    ' the better rooftop or from throwing first. See docs/math.md 1.9.
    IF t1 < 1 THEN t1 = 1
    IF t1 > 3 THEN t1 = 3
    IF t2 < 1 THEN t2 = 1
    IF t2 > 3 THEN t2 = 3
    DIM pair AS INTEGER, pairs AS INTEGER, leg AS INTEGER, won AS INTEGER
    DIM winA AS LONG, winB AS LONG, unfinished AS LONG, totalTurns AS LONG
    DIM skyPrng AS _INTEGER64, savedPrng AS _INTEGER64
    DIM score AS DOUBLE, lo AS DOUBLE, hi AS DOUBLE
    pairs = (rounds + 1) \ 2
    SeedPrng matchSeed
    skyPrng = prng
    FOR pair = 1 TO pairs
        savedPrng = prng
        prng = skyPrng
        OpeningSkyline
        skyPrng = prng
        IF pair = 1 THEN prng = skyPrng ELSE prng = savedPrng
        SaveArenaSkyline
        FOR leg = 0 TO 1
            IF leg THEN
                RestoreArenaSkyline
                won = BenchRound%(t2, t1, 2 - pair MOD 2, totalTurns)
                IF won > 0 THEN won = 3 - won
            ELSE
                won = BenchRound%(t1, t2, 2 - pair MOD 2, totalTurns)
            END IF
            IF won = 1 THEN winA = winA + 1
            IF won = 2 THEN winB = winB + 1
            IF won = 0 THEN unfinished = unfinished + 1
        NEXT leg
    NEXT pair
    score = (winA + 0.5# * unfinished) / (2 * pairs)
    ScoreInterval score, pairs, lo, hi
    PRINT "=== QBARRAGE ARENA BENCHMARK (SEED=" + NumS$(matchSeed) + ") ==="
    PRINT "ROUNDS=" + NumS$(2 * pairs) + "  SKYLINES=" + NumS$(pairs) + "  (each played twice, rooftops swapped)"
    PRINT "A(T" + NumS$(t1) + ") WINS=" + NumS$(winA) + "  B(T" + NumS$(t2) + ") WINS=" + NumS$(winB) + "  UNFINISHED=" + NumS$(unfinished)
    PRINT "A SCORE=" + Pct$(score) + "  95% INTERVAL=" + Pct$(lo) + " TO " + Pct$(hi)
    IF lo > 0.5# THEN
        PRINT "VERDICT: A is stronger"
    ELSEIF hi < 0.5# THEN
        PRINT "VERDICT: B is stronger"
    ELSE
        PRINT "VERDICT: too close to call, try more rounds"
    END IF
    totalTurns = (totalTurns * 10) \ (2 * pairs)
    PRINT "AVG TURNS/ROUND=" + NumS$(totalTurns \ 10) + "." + NumS$(totalTurns MOD 10)
    IF refRows THEN
        DIM rw AS LONG, rl AS LONG, ru AS LONG
        DIM rRate AS DOUBLE, rLo AS DOUBLE, rHi AS DOUBLE
        DIM rMeth AS STRING, rVerd AS STRING
        RunRefBench pairs, REF_FLOOR, t2, rw, rl, ru, rRate, rLo, rHi, rMeth, rVerd
        PRINT "REF FLOOR(55-DEG) WINS=" + NumS$(rw) + "  B(T" + NumS$(t2) + ") WINS=" + NumS$(rl) + "  UNFINISHED=" + NumS$(ru) + "  SCORE=" + Pct$(rRate) + "  95% INTERVAL=" + Pct$(rLo) + " TO " + Pct$(rHi) + " (" + rMeth + ")"
        RunRefBench pairs, REF_CEILING, t2, rw, rl, ru, rRate, rLo, rHi, rMeth, rVerd
        PRINT "REF CEILING(EXACT) WINS=" + NumS$(rw) + "  B(T" + NumS$(t2) + ") WINS=" + NumS$(rl) + "  UNFINISHED=" + NumS$(ru) + "  SCORE=" + Pct$(rRate) + "  95% INTERVAL=" + Pct$(rLo) + " TO " + Pct$(rHi) + " (" + rMeth + ")"
    END IF
    PRINT "BENCHMARK COMPLETE"
END SUB

SUB RunRefBench (pairs AS INTEGER, refKind AS INTEGER, oppTier AS INTEGER, outW AS LONG, outL AS LONG, outU AS LONG, outRate AS DOUBLE, outLo AS DOUBLE, outHi AS DOUBLE, outMethod AS STRING, outVerdict AS STRING)
    ' Evaluates a benchmark reference row (floor or exact-solver ceiling) on
    ' the exact same paired skyline/wind sequence as --arena and --bench.
    DIM pair AS INTEGER, leg AS INTEGER, won AS INTEGER, turns AS LONG
    DIM skyPrng AS _INTEGER64, savedPrng AS _INTEGER64
    outW = 0: outL = 0: outU = 0: turns = 0
    SeedPrng matchSeed
    skyPrng = prng
    FOR pair = 1 TO pairs
        savedPrng = prng
        prng = skyPrng
        OpeningSkyline
        skyPrng = prng
        IF pair = 1 THEN prng = skyPrng ELSE prng = savedPrng
        SaveArenaSkyline
        FOR leg = 0 TO 1
            IF leg THEN
                RestoreArenaSkyline
                won = BenchRound%(oppTier, refKind, 2 - pair MOD 2, turns)
                IF won > 0 THEN won = 3 - won
            ELSE
                won = BenchRound%(refKind, oppTier, 2 - pair MOD 2, turns)
            END IF
            IF won = 1 THEN outW = outW + 1
            IF won = 2 THEN outL = outL + 1
            IF won = 0 THEN outU = outU + 1
        NEXT leg
    NEXT pair
    ArenaScoreInterval outW, outL, outRate, outLo, outHi, outMethod, outVerdict
END SUB

FUNCTION BenchRound% (tierL AS INTEGER, tierR AS INTEGER, first AS INTEGER, totalTurns AS LONG)
    ' One round without sockets: the winning rooftop, or 0 after 30 throws.
    DIM turnIdx AS INTEGER, seat AS INTEGER, tier AS INTEGER, thrown(1 TO 2) AS INTEGER
    DIM lastAng(1 TO 2) AS INTEGER
    DIM ang AS INTEGER, pwr AS INTEGER, ix AS INTEGER, iy AS INTEGER
    DIM whatS AS STRING, hitP AS INTEGER
    lastAng(1) = -1: lastAng(2) = -1
    seat = first
    FOR turnIdx = 1 TO ARENA_MAXTURNS
        totalTurns = totalTurns + 1
        IF seat = 1 THEN tier = tierL ELSE tier = tierR
        IF tier = REF_FLOOR THEN
            ComputeFloorMove seat, ang, pwr
        ELSEIF tier = REF_CEILING THEN
            ComputeCeilingMove seat, thrown(seat), lastAng(seat), ang, pwr
        ELSE
            ComputeAiForSeat seat, tier, thrown(seat), ang, pwr
        END IF
        lastAng(seat) = ang
        thrown(seat) = thrown(seat) + 1
        SimThrow seat, ang, pwr, ix, iy, whatS, hitP
        IF whatS <> "OFF" THEN CarveCrater ix, iy, CRATER_R
        IF hitP > 0 THEN BenchRound% = 3 - hitP: EXIT FUNCTION
        seat = 3 - seat
    NEXT turnIdx
    BenchRound% = 0
END FUNCTION

SUB ScoreInterval (m AS DOUBLE, n AS INTEGER, lo AS DOUBLE, hi AS DOUBLE)
    ' Wilson 95% interval, with one skyline (two rounds) as the unit.
    CONST Z = 1.96#
    DIM d AS DOUBLE, c AS DOUBLE, h AS DOUBLE
    d = 1.0# + Z * Z / n
    c = (m + Z * Z / (2.0# * n)) / d
    h = Z * SQR(m * (1.0# - m) / n + Z * Z / (4.0# * n * n)) / d
    lo = c - h: hi = c + h
    IF lo < 0.0# THEN lo = 0.0#
    IF hi > 1.0# THEN hi = 1.0#
END SUB

FUNCTION Pct$ (v AS DOUBLE)
    DIM tenths AS LONG
    tenths = INT(v * 1000.0# + 0.5#)
    Pct$ = NumS$(tenths \ 10) + "." + NumS$(tenths MOD 10) + "%"
END FUNCTION

FUNCTION EValS$ (v AS DOUBLE)
    DIM capped AS DOUBLE, tenths AS LONG
    capped = v
    IF capped < 0.0# THEN capped = 0.0#
    IF capped > 999999.0# THEN capped = 999999.0#
    tenths = INT(capped * 10.0# + 0.5#)
    EValS$ = NumS$(tenths \ 10) + "." + NumS$(tenths MOD 10)
END FUNCTION

SUB ResetArenaSeq
    DIM j AS INTEGER
    FOR j = 1 TO 3
        seqPos(j) = 1.0#: seqNeg(j) = 1.0#
    NEXT j
    arenaSeqE = 1.0#
    arenaStoppedEarly = 0
    arenaPairsDone = 0
    arenaLeg1Outcome = 0
END SUB

SUB UpdateSeqE (pairDiff AS DOUBLE, sPos() AS DOUBLE, sNeg() AS DOUBLE, ePos AS DOUBLE, eNeg AS DOUBLE)
    ' Anytime-valid paired betting e-process (Ville's inequality).
    ' pairDiff in {-1, -0.5, 0, +0.5, +1} is symmetric around 0 under equal
    ' opponents because rooftops and first-thrower order are swapped.
    DIM lam(1 TO 3) AS DOUBLE, j AS INTEGER
    lam(1) = 0.25#: lam(2) = 0.5#: lam(3) = 0.75#
    ePos = 0.0#: eNeg = 0.0#
    FOR j = 1 TO 3
        sPos(j) = sPos(j) * (1.0# + lam(j) * pairDiff)
        sNeg(j) = sNeg(j) * (1.0# - lam(j) * pairDiff)
        ePos = ePos + sPos(j)
        eNeg = eNeg + sNeg(j)
    NEXT j
    ePos = ePos / 3.0#
    eNeg = eNeg / 3.0#
END SUB

SUB ArenaScoreInterval (wins AS LONG, losses AS LONG, rate AS DOUBLE, lo AS DOUBLE, hi AS DOUBLE, ciMethod AS STRING, verdict AS STRING)
    ' Paired TCP arena interval using one skyline (two rounds) as the unit.
    ' Excludes unfinished rounds from decisive w + l; uses exact one-sided 95%
    ' Clopper-Pearson bound at 0% / 100% and Wilson 95% (docs/math.md 1.9) inside.
    DIM decisive AS LONG, nEff AS DOUBLE
    decisive = wins + losses
    IF decisive <= 0 THEN
        rate = 0.5#: lo = 0.0#: hi = 1.0#
        ciMethod = "wilson95": verdict = "inconclusive"
        EXIT SUB
    END IF
    nEff = decisive / 2.0#
    IF wins = 0 THEN
        rate = 0.0#
        lo = 0.0#
        hi = 1.0# - 0.05# ^ (1.0# / nEff)
        ciMethod = "clopper_pearson_upper95"
    ELSEIF losses = 0 THEN
        rate = 1.0#
        lo = 0.05# ^ (1.0# / nEff)
        hi = 1.0#
        ciMethod = "clopper_pearson_upper95"
    ELSE
        rate = wins / decisive
        CONST AZ = 1.96#
        DIM d AS DOUBLE, c AS DOUBLE, h AS DOUBLE
        d = 1.0# + AZ * AZ / nEff
        c = (rate + AZ * AZ / (2.0# * nEff)) / d
        h = AZ * SQR(rate * (1.0# - rate) / nEff + AZ * AZ / (4.0# * nEff * nEff)) / d
        lo = c - h: hi = c + h
        IF lo < 0.0# THEN lo = 0.0#
        IF hi > 1.0# THEN hi = 1.0#
        ciMethod = "wilson95"
    END IF
    IF lo > 0.5# THEN
        verdict = "A_stronger"
    ELSEIF hi < 0.5# THEN
        verdict = "B_stronger"
    ELSE
        verdict = "inconclusive"
    END IF
END SUB

FUNCTION TryLog% (lineText AS STRING)
    ' Appends one line, or only opens the file when lineText is empty. An
    ' untrapped file error would stop the whole server and wait for a key.
    DIM fh AS LONG
    logErr = 0
    ON ERROR GOTO LogTrouble
    fh = FREEFILE
    OPEN logPath FOR APPEND AS #fh
    IF logErr = 0 THEN
        IF LEN(lineText) > 0 THEN PRINT #fh, lineText
        CLOSE #fh
    END IF
    ON ERROR GOTO 0
    TryLog% = (logErr = 0)
END FUNCTION

SUB AppendLog (lineText AS STRING)
    ' The match matters more than its log: warn once and play on.
    IF LEN(logPath) = 0 THEN EXIT SUB
    IF NOT TryLog%(lineText) THEN
        PRINT "WARNING: cannot write " + logPath + ", logging is off"
        logPath = ""
    END IF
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
    ' The Windows key table: digits, letters and editing keys, no arrows
    DIM k AS LONG
    IF ConsoleKey$(2, 0) <> "1" OR ConsoleKey$(11, 0) <> "0" THEN ok = 0
    IF ConsoleKey$(30, 0) <> "a" OR ConsoleKey$(30, -1) <> "A" THEN ok = 0
    IF ConsoleKey$(28, 0) <> CHR$(13) OR ConsoleKey$(14, 0) <> CHR$(8) THEN ok = 0
    FOR k = 71 TO 83
        IF ConsoleKey$(k, 0) <> "" THEN ok = 0
    NEXT k
    ' Arena interval math (boundary Clopper-Pearson + interior Wilson)
    DIM r AS DOUBLE, lo AS DOUBLE, hi AS DOUBLE, meth AS STRING, verd AS STRING
    ArenaScoreInterval 0, 20, r, lo, hi, meth, verd
    IF meth <> "clopper_pearson_upper95" OR verd <> "B_stronger" OR lo <> 0.0# OR hi >= 0.5# THEN ok = 0
    ArenaScoreInterval 20, 0, r, lo, hi, meth, verd
    IF meth <> "clopper_pearson_upper95" OR verd <> "A_stronger" OR hi <> 1.0# OR lo <= 0.5# THEN ok = 0
    ArenaScoreInterval 10, 10, r, lo, hi, meth, verd
    IF meth <> "wilson95" OR verd <> "inconclusive" OR lo >= 0.5# OR hi <= 0.5# THEN ok = 0
    ArenaScoreInterval 0, 0, r, lo, hi, meth, verd
    IF meth <> "wilson95" OR verd <> "inconclusive" THEN ok = 0
    ' Sequential paired e-process (never stops before 9 sweeps; stops on 9th; stays low on balanced)
    DIM sp(1 TO 3) AS DOUBLE, sn(1 TO 3) AS DOUBLE, ep AS DOUBLE, en AS DOUBLE
    sp(1) = 1.0#: sp(2) = 1.0#: sp(3) = 1.0#
    sn(1) = 1.0#: sn(2) = 1.0#: sn(3) = 1.0#
    FOR k = 1 TO 8
        UpdateSeqE 1.0#, sp(), sn(), ep, en
    NEXT k
    IF ep >= SEQ_STOP_THRESHOLD THEN ok = 0
    UpdateSeqE 1.0#, sp(), sn(), ep, en
    IF ep < SEQ_STOP_THRESHOLD OR en >= 0.1# THEN ok = 0
    sp(1) = 1.0#: sp(2) = 1.0#: sp(3) = 1.0#
    sn(1) = 1.0#: sn(2) = 1.0#: sn(3) = 1.0#
    FOR k = 1 TO 20
        IF (k MOD 2) = 1 THEN UpdateSeqE 1.0#, sp(), sn(), ep, en ELSE UpdateSeqE -1.0#, sp(), sn(), ep, en
        IF ep >= SEQ_STOP_THRESHOLD OR en >= SEQ_STOP_THRESHOLD THEN ok = 0
    NEXT k
    ' Floor and ceiling reference solvers on known solvable opening (seed 1023)
    DIM fA AS INTEGER, fP AS INTEGER, cA AS INTEGER, cP AS INTEGER
    DIM cIx AS INTEGER, cIy AS INTEGER, cWhat AS STRING, cHit AS INTEGER
    SeedPrng 1023
    OpeningSkyline
    ComputeFloorMove 1, fA, fP
    IF fA <> 55 OR fP < 10 OR fP > 100 THEN ok = 0
    ComputeCeilingMove 1, 0, -1, cA, cP
    SimThrow 1, cA, cP, cIx, cIy, cWhat, cHit
    IF cHit <> 2 THEN ok = 0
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
    x0 = pX(p) + s * LAUNCH_DX: y0 = pY(p) + LAUNCH_DY
    v = VMAX * pwr / 100.0#: rad = ang * PI / 180.0#
    cx = INT(x0 + 0.5#): cy = INT(y0 + 0.5#)
    hitPlayer = 0: whatOut = "OFF": impX = cx: impY = cy
    t = 0.0#
    DO WHILE t < FLIGHT_MAX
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
                    IF cx >= pX(q) - BOX_HALF_W AND cx <= pX(q) + BOX_HALF_W AND cy >= pY(q) + BOX_Y_MIN AND cy <= pY(q) + BOX_Y_MAX THEN
                        impX = cx: impY = cy
                        hitPlayer = q: whatOut = "PLAYER " + _TRIM$(STR$(q))
                        EXIT SUB
                    END IF
                NEXT q
                IF sky(cx, cy) > 0 THEN
                    impX = cx: impY = cy
                    FOR q = 1 TO 2
                        IF CLNG(pX(q) + SPLASH_DX - cx) * (pX(q) + SPLASH_DX - cx) + CLNG(pY(q) + SPLASH_DY - cy) * (pY(q) + SPLASH_DY - cy) <= CLNG(SPLASH_R) * SPLASH_R THEN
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
    x0 = pX(seat) + s * LAUNCH_DX: y0 = pY(seat) + LAUNCH_DY
    xt = pX(opp) + SPLASH_DX: yt = pY(opp) + SPLASH_DY

    DIM optA AS DOUBLE, bestA AS DOUBLE, bestP AS DOUBLE
    DIM tryA AS DOUBLE, tryP AS DOUBLE, aOff AS INTEGER, found AS INTEGER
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
                    bestA = tryA: bestP = tryP: found = -1: EXIT FOR
                END IF
            END IF
        END IF
    NEXT aOff
    IF NOT found THEN
        ' No clear arc: a new angle each turn digs through or finds a way over
        FOR aOff = 1 TO 12
            bestA = RandRange%(30, 82)
            bestP = SolvePower#(x0, y0, xt, yt, s, wind, bestA)
            IF bestP >= 10.0# AND bestP <= 100.0# THEN EXIT FOR
            bestP = 100.0#
        NEXT aOff
    END IF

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

SUB ComputeFloorMove (seat AS INTEGER, outA AS INTEGER, outP AS INTEGER)
    ' Benchmark floor reference row: always-55-degrees fallback thrower.
    DIM s AS DOUBLE, opp AS INTEGER
    DIM x0 AS DOUBLE, y0 AS DOUBLE, xt AS DOUBLE, yt AS DOUBLE, fb AS DOUBLE
    opp = 3 - seat
    IF seat = 1 THEN s = 1.0# ELSE s = -1.0#
    x0 = pX(seat) + s * LAUNCH_DX: y0 = pY(seat) + LAUNCH_DY
    xt = pX(opp) + SPLASH_DX: yt = pY(opp) + SPLASH_DY
    fb = SolvePower#(x0, y0, xt, yt, s, wind, 55.0#)
    outA = 55
    IF fb > 0.0# THEN outP = INT(fb + 0.5#) ELSE outP = 65
    IF outP < 10 THEN outP = 10
    IF outP > 100 THEN outP = 100
END SUB

SUB ComputeCeilingMove (seat AS INTEGER, turnNo AS INTEGER, lastA AS INTEGER, outA AS INTEGER, outP AS INTEGER)
    ' Benchmark ceiling reference row (not an AI tier): exact SimThrow search
    ' over every legal integer (angle, power) pair, hitting first try whenever
    ' any legal hit exists, and digging the closest safe on-arc crater when blocked.
    DIM s AS DOUBLE, opp AS INTEGER
    DIM x0 AS DOUBLE, y0 AS DOUBLE, xt AS DOUBLE, yt AS DOUBLE
    DIM a AS INTEGER, p AS INTEGER, pMid AS INTEGER, dp AS INTEGER, pTry AS INTEGER
    DIM ix AS INTEGER, iy AS INTEGER, whatS AS STRING, hitP AS INTEGER
    DIM solved AS DOUBLE, dx AS LONG, dy AS LONG, dist2 AS LONG, rank AS DOUBLE
    DIM bestRank AS DOUBLE, bestA AS INTEGER, bestP AS INTEGER, hasDig AS INTEGER
    opp = 3 - seat
    IF seat = 1 THEN s = 1.0# ELSE s = -1.0#
    x0 = pX(seat) + s * LAUNCH_DX: y0 = pY(seat) + LAUNCH_DY
    xt = pX(opp) + SPLASH_DX: yt = pY(opp) + SPLASH_DY

    ' Fast pass: check SolvePower# neighborhood for an exact hit and rank on-arc
    ' crater-digging throws (aimed at the target) in case every arc is blocked.
    bestRank = 1E15: hasDig = 0: bestA = 55: bestP = 100
    FOR a = 10 TO 86
        solved = SolvePower#(x0, y0, xt, yt, s, wind, a)
        IF solved > 0.0# THEN
            pMid = INT(solved + 0.5#)
            IF pMid < 1 THEN pMid = 1
            IF pMid > 100 THEN pMid = 100
        ELSE
            pMid = 100
        END IF
        SimThrow seat, a, pMid, ix, iy, whatS, hitP
        IF hitP = opp THEN outA = a: outP = pMid: EXIT SUB
        IF hitP = 0 AND whatS = "SKY" AND a <> lastA THEN
            dx = ix - INT(xt + 0.5#): dy = iy - INT(yt + 0.5#)
            dist2 = dx * dx + dy * dy
            rank = dist2
            IF NOT (solved > 0.0# AND solved <= 100.0#) THEN rank = rank + 1000000.0#
            IF rank < bestRank THEN
                bestRank = rank: bestA = a: bestP = pMid: hasDig = -1
            END IF
        END IF
        IF solved >= 1.0# AND solved <= 100.0# THEN
            FOR dp = 1 TO 2
                pTry = pMid + dp
                IF pTry <= 100 THEN
                    SimThrow seat, a, pTry, ix, iy, whatS, hitP
                    IF hitP = opp THEN outA = a: outP = pTry: EXIT SUB
                END IF
                pTry = pMid - dp
                IF pTry >= 1 THEN
                    SimThrow seat, a, pTry, ix, iy, whatS, hitP
                    IF hitP = opp THEN outA = a: outP = pTry: EXIT SUB
                END IF
            NEXT dp
        END IF
    NEXT a

    ' Exhaustive pass: check every legal integer (0..90, 1..100) with SimThrow
    FOR a = 0 TO 90
        FOR p = 1 TO 100
            SimThrow seat, a, p, ix, iy, whatS, hitP
            IF hitP = opp THEN outA = a: outP = p: EXIT SUB
        NEXT p
    NEXT a

    IF hasDig THEN
        outA = bestA: outP = bestP
    ELSE
        outA = 30 + (turnNo * 13) MOD 53
        IF outA = lastA THEN
            IF outA = 82 THEN outA = 30 ELSE outA = outA + 1
        END IF
        outP = 100
    END IF
END SUB

' --- SERVER TRANSPORT HELPERS ---

SUB SendLine (slot AS INTEGER, lineText AS STRING)
    IF slotH(slot) = 0 THEN EXIT SUB
    IF _CONNECTED(slotH(slot)) = 0 THEN EXIT SUB
    DIM addS AS STRING
    addS = lineText + CHR$(10)
    IF LEN(slotOut(slot)) > 0 AND LEN(slotOut(slot)) + LEN(addS) > MAXOUTBUF THEN
        FlushSlot slot
        IF slotH(slot) = 0 THEN EXIT SUB
        IF _CONNECTED(slotH(slot)) = 0 THEN EXIT SUB
    END IF
    slotOut(slot) = slotOut(slot) + addS
END SUB

SUB FlushSlot (slot AS INTEGER)
    IF slotH(slot) = 0 OR LEN(slotOut(slot)) = 0 THEN
        slotOut(slot) = ""
        EXIT SUB
    END IF
    IF _CONNECTED(slotH(slot)) <> 0 THEN
        DIM payload AS STRING
        payload = slotOut(slot)
        PUT #slotH(slot), , payload
    END IF
    slotOut(slot) = ""
END SUB

SUB FlushAll ()
    DIM k AS INTEGER
    FOR k = 1 TO MAXSLOTS
        IF LEN(slotOut(k)) > 0 THEN FlushSlot k
    NEXT k
END SUB

SUB Broadcast (lineText AS STRING)
    DIM k AS INTEGER
    FOR k = 1 TO MAXSLOTS
        IF slotH(k) <> 0 AND slotRole(k) <> ROLE_PENDING THEN SendLine k, lineText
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
    slotLnSec(slot) = 0: slotLnCnt(slot) = 0
    slotRest(slot) = ""
    slotOut(slot) = ""
END SUB

SUB PartWith (h AS LONG, last AS INTEGER)
    ' Closes a connection after its BYE. Closing one that still has unread
    ' input resets it, and the reset can destroy the BYE on its way. So read
    ' and ignore input for a moment first. last limits the places to use.
    DIM i AS INTEGER
    FOR i = 1 TO last
        IF partH(i) = 0 THEN
            partH(i) = h: partT(i) = TIMER(.001)
            EXIT SUB
        END IF
    NEXT i
    CLOSE #h
END SUB

SUB PartSlot (slot AS INTEGER)
    FlushSlot slot
    IF slotH(slot) <> 0 THEN PartWith slotH(slot), MAXPART: slotH(slot) = 0
    CloseSlot slot
END SUB

FUNCTION StillParting% ()
    ' Serves the connections being closed. Returns how many are left.
    DIM i AS INTEGER, n AS INTEGER, junk AS STRING
    FOR i = 1 TO MAXPART
        IF partH(i) <> 0 THEN
            junk = ""
            IF _CONNECTED(partH(i)) THEN GET #partH(i), , junk
            IF _CONNECTED(partH(i)) = 0 OR Since#(partT(i)) >= PARTTIME THEN
                CLOSE #partH(i): partH(i) = 0
            ELSE
                n = n + 1
            END IF
        END IF
    NEXT i
    StillParting% = n
END FUNCTION

FUNCTION NumS$ (v AS LONG)
    NumS$ = _TRIM$(STR$(v))
END FUNCTION

FUNCTION Since# (t0 AS DOUBLE)
    ' Seconds since t0, across midnight.
    DIM d AS DOUBLE
    d = TIMER(.001) - t0
    IF d < 0.0# THEN d = d + 86400.0#
    Since# = d
END FUNCTION

' --- ADMISSION: every connection becomes a player or a spectator once ---

FUNCTION OpenSeat% ()
    ' The next free seat, or 0. The built-in opponent owns seat 2.
    IF FindSeatSlot%(1) = 0 THEN OpenSeat% = 1: EXIT FUNCTION
    IF vsAiTier = 0 AND FindSeatSlot%(2) = 0 THEN OpenSeat% = 2: EXIT FUNCTION
    OpenSeat% = 0
END FUNCTION

SUB AdmitPlayer (slot AS INTEGER)
    DIM seat AS INTEGER
    seat = OpenSeat%
    IF matchActive OR seat = 0 THEN AdmitSpectator slot: EXIT SUB
    slotRole(slot) = seat
    slotSince(slot) = TIMER(.001) ' the wait for an opponent starts here
    pName(seat) = "SYSOP-" + NumS$(seat) ' not the last player's name
    IF arenaPairs > 0 THEN
        arenaAgentSlot = slot
        arenaAgentName = pName(seat)
    END IF
    PRINT "[seat] slot=" + NumS$(slot) + " player=" + NumS$(seat)
    SendLine slot, "SEAT " + NumS$(seat)
END SUB

SUB AdmitSpectator (slot AS INTEGER)
    ' Spectators never take the slots the players still need.
    DIM k AS INTEGER, specs AS INTEGER, seats AS INTEGER
    IF vsAiTier > 0 THEN seats = 1 ELSE seats = 2
    FOR k = 1 TO MAXSLOTS
        IF slotH(k) <> 0 AND slotRole(k) = ROLE_SPEC THEN specs = specs + 1
    NEXT k
    IF specs >= MAXSLOTS - seats THEN
        SendLine slot, "BYE spectator seats are full"
        PartSlot slot
        EXIT SUB
    END IF
    slotRole(slot) = ROLE_SPEC
    PRINT "[watch] slot=" + NumS$(slot)
    SendLine slot, "SPEC"
    IF matchActive THEN SendSkyState slot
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
    ' One complete picture of the round. The server is single threaded, so no
    ' event can land between these lines.
    DIM i AS INTEGER
    SendLine slot, "SEED " + NumS$(matchSeed)
    SendLine slot, "ROUND " + NumS$(roundNum)
    FOR i = 1 TO bCount
        SendLine slot, "SKY " + NumS$(bX(i)) + " " + NumS$(bW(i)) + " " + NumS$(bH(i))
    NEXT i
    FOR i = 1 TO cratN
        SendLine slot, "CRATER " + NumS$(cratX(i)) + " " + NumS$(cratY(i)) + " " + NumS$(CRATER_R)
    NEXT i
    SendLine slot, "SKYEND"
    SendLine slot, "POS 1 " + NumS$(pX(1)) + " " + NumS$(pY(1))
    SendLine slot, "POS 2 " + NumS$(pX(2)) + " " + NumS$(pY(2))
    SendLine slot, "WIND " + NumS$(wind)
    SendLine slot, "SCORE " + NumS$(pScore(1)) + " " + NumS$(pScore(2))
    SendLine slot, "TURN " + NumS$(curP)
END SUB

SUB SendRules (slot AS INTEGER)
    ' Printed directly from the constants and active match settings SimThrow reads.
    SendLine slot, "RULE grid " + NumS$(SCRW) + " " + NumS$(SCRH)
    SendLine slot, "RULE launch " + NumS$(LAUNCH_DX) + " " + NumS$(LAUNCH_DY)
    SendLine slot, "RULE box " + NumS$(BOX_HALF_W) + " " + NumS$(BOX_Y_MIN) + " " + NumS$(BOX_Y_MAX)
    SendLine slot, "RULE splash " + NumS$(SPLASH_R) + " " + NumS$(SPLASH_DX) + " " + NumS$(SPLASH_DY)
    SendLine slot, "RULE physics " + _TRIM$(STR$(GRAV)) + " " + _TRIM$(STR$(VMAX)) + " " + NumS$(TICKS_PER_SEC)
    SendLine slot, "RULE flight " + _TRIM$(STR$(FLIGHT_MAX))
    SendLine slot, "RULE crater " + NumS$(CRATER_R)
    SendLine slot, "RULE wind " + NumS$(MAXWIND)
    SendLine slot, "RULE winscore " + NumS$(winScore)
    SendLine slot, "RULE turntimeout " + _TRIM$(STR$(turnTimeout))
    SendLine slot, "RULE end"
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

' First throw only. Use the server origin and collision path. Never carve.
SUB OpeningSkyline
    BuildSkyline
    wind = RandRange%(-MAXWIND, MAXWIND)
END SUB

SUB SaveArenaSkyline
    DIM i AS INTEGER
    saveBCount = bCount
    FOR i = 1 TO bCount
        saveBX(i) = bX(i): saveBW(i) = bW(i): saveBH(i) = bH(i)
    NEXT i
    savePX(1) = pX(1): savePY(1) = pY(1)
    savePX(2) = pX(2): savePY(2) = pY(2)
    saveWind = wind
END SUB

SUB RestoreArenaSkyline
    DIM i AS INTEGER
    ClearSky
    bCount = saveBCount
    FOR i = 1 TO saveBCount
        bX(i) = saveBX(i): bW(i) = saveBW(i): bH(i) = saveBH(i)
        AddBuilding bX(i), bW(i), bH(i)
    NEXT i
    pX(1) = savePX(1): pY(1) = savePY(1)
    pX(2) = savePX(2): pY(2) = savePY(2)
    wind = saveWind
END SUB

SUB PuzzleMap (guessA AS INTEGER, guessP AS INTEGER, seat AS INTEGER)
    DIM a AS INTEGER, p AS INTEGER, i AS INTEGER, j AS INTEGER, x AS INTEGER, y AS INTEGER
    DIM opp AS INTEGER, dir AS INTEGER, hit AS INTEGER
    DIM what AS STRING, cell AS STRING, rowText AS STRING, answer AS STRING
    DIM wins AS LONG, best AS LONG, delta AS LONG, bestA AS INTEGER, bestP AS INTEGER, bestCell AS STRING
    DIM guessX AS INTEGER, guessY AS INTEGER, guessCell AS STRING
    DIM cntD AS LONG, cntS AS LONG, cntX AS LONG, cntSky AS LONG, cntOff AS LONG
    DIM isWin(0 TO 90, 1 TO 100) AS _BYTE, vis(0 TO 90, 1 TO 100) AS _BYTE
    DIM dp(0 TO 91, 0 TO 100) AS INTEGER
    DIM m AS INTEGER, bestSq AS INTEGER, sqA AS INTEGER, sqP AS INTEGER
    DIM qA(1 TO 9100) AS INTEGER, qP(1 TO 9100) AS INTEGER
    DIM sp AS LONG, ca AS INTEGER, cp AS INTEGER
    DIM regSz(1 TO 4550) AS INTEGER, regN AS INTEGER, sz AS INTEGER, keySz AS INTEGER
    DIM regStr AS STRING, explain AS STRING, where AS STRING
    DIM r2 AS LONG, relX AS LONG, dA AS LONG, dP AS LONG, dAS AS STRING, dPS AS STRING
    opp = 3 - seat
    IF seat = 1 THEN dir = 1 ELSE dir = -1
    SeedPrng matchSeed
    OpeningSkyline
    PRINT "SEED " + NumS$(matchSeed)
    FOR i = 1 TO bCount
        PRINT "SKY " + NumS$(bX(i)) + " " + NumS$(bW(i)) + " " + NumS$(bH(i))
    NEXT i
    FOR i = 1 TO 2
        PRINT "POS " + NumS$(i) + " " + NumS$(pX(i)) + " " + NumS$(pY(i))
    NEXT i
    PRINT "WIND " + NumS$(wind)
    best = 30000
    FOR a = 0 TO 90
        rowText = ""
        FOR p = 1 TO 100
            SimThrow seat, a, p, x, y, what, hit
            IF hit = opp THEN
                cell = "D"
                IF y < pY(opp) + BOX_Y_MIN OR y > pY(opp) + BOX_Y_MAX OR ABS(x - pX(opp)) > BOX_HALF_W THEN cell = "S"
                IF cell = "D" THEN cntD = cntD + 1 ELSE cntS = cntS + 1
                wins = wins + 1
                isWin(a, p) = 1
                delta = CLNG(a - guessA) * (a - guessA) + CLNG(p - guessP) * (p - guessP)
                IF delta < best THEN best = delta: bestA = a: bestP = p: bestCell = cell
            ELSEIF hit = seat THEN
                cell = "X"
                cntX = cntX + 1
            ELSE
                IF what = "SKY" THEN
                    cell = "#"
                    cntSky = cntSky + 1
                ELSE
                    cell = "."
                    cntOff = cntOff + 1
                END IF
            END IF
            IF a = guessA AND p = guessP THEN
                guessX = x: guessY = y: guessCell = cell
                answer = cell + " AT " + NumS$(x) + " " + NumS$(y)
            END IF
            rowText = rowText + cell
        NEXT p
        PRINT "ARC " + NumS$(a) + " " + rowText
    NEXT a
    bestSq = 0: sqA = 0: sqP = 0
    FOR a = 0 TO 90
        FOR p = 1 TO 100
            IF isWin(a, p) <> 0 THEN
                m = dp(a, p)
                IF dp(a, p - 1) < m THEN m = dp(a, p - 1)
                IF dp(a + 1, p - 1) < m THEN m = dp(a + 1, p - 1)
                dp(a + 1, p) = m + 1
                IF dp(a + 1, p) > bestSq THEN bestSq = dp(a + 1, p): sqA = a: sqP = p
            END IF
        NEXT p
    NEXT a
    regN = 0
    FOR a = 0 TO 90
        FOR p = 1 TO 100
            IF isWin(a, p) <> 0 AND vis(a, p) = 0 THEN
                vis(a, p) = 1
                sp = 1: qA(1) = a: qP(1) = p: sz = 0
                DO WHILE sp > 0
                    ca = qA(sp): cp = qP(sp): sp = sp - 1
                    sz = sz + 1
                    IF ca > 0 THEN
                        IF isWin(ca - 1, cp) <> 0 AND vis(ca - 1, cp) = 0 THEN vis(ca - 1, cp) = 1: sp = sp + 1: qA(sp) = ca - 1: qP(sp) = cp
                    END IF
                    IF ca < 90 THEN
                        IF isWin(ca + 1, cp) <> 0 AND vis(ca + 1, cp) = 0 THEN vis(ca + 1, cp) = 1: sp = sp + 1: qA(sp) = ca + 1: qP(sp) = cp
                    END IF
                    IF cp > 1 THEN
                        IF isWin(ca, cp - 1) <> 0 AND vis(ca, cp - 1) = 0 THEN vis(ca, cp - 1) = 1: sp = sp + 1: qA(sp) = ca: qP(sp) = cp - 1
                    END IF
                    IF cp < 100 THEN
                        IF isWin(ca, cp + 1) <> 0 AND vis(ca, cp + 1) = 0 THEN vis(ca, cp + 1) = 1: sp = sp + 1: qA(sp) = ca: qP(sp) = cp + 1
                    END IF
                LOOP
                regN = regN + 1: regSz(regN) = sz
            END IF
        NEXT p
    NEXT a
    FOR i = 2 TO regN
        keySz = regSz(i): j = i - 1
        DO WHILE j >= 1
            IF regSz(j) >= keySz THEN EXIT DO
            regSz(j + 1) = regSz(j): j = j - 1
        LOOP
        regSz(j + 1) = keySz
    NEXT i
    IF regN = 0 THEN
        regStr = "0"
    ELSE
        regStr = NumS$(regSz(1))
        FOR i = 2 TO regN
            regStr = regStr + "+" + NumS$(regSz(i))
        NEXT i
    END IF
    IF guessCell = "D" THEN
        explain = "direct hit on P" + NumS$(opp) + " at " + NumS$(guessX) + "," + NumS$(guessY)
    ELSEIF guessCell = "S" THEN
        r2 = CLNG(pX(opp) + SPLASH_DX - guessX) * (pX(opp) + SPLASH_DX - guessX) + CLNG(pY(opp) + SPLASH_DY - guessY) * (pY(opp) + SPLASH_DY - guessY)
        explain = "splash hit on P" + NumS$(opp) + " at " + NumS$(guessX) + "," + NumS$(guessY) + " (r2=" + NumS$(r2) + " <= " + NumS$(CLNG(SPLASH_R) * SPLASH_R) + ")"
    ELSEIF guessCell = "X" THEN
        explain = "self-hit on P" + NumS$(seat) + " at " + NumS$(guessX) + "," + NumS$(guessY)
    ELSEIF guessCell = "#" THEN
        relX = CLNG(dir) * (guessX - pX(opp))
        IF relX < -BOX_HALF_W THEN
            where = "short of P" + NumS$(opp)
        ELSEIF relX > BOX_HALF_W THEN
            where = "past P" + NumS$(opp)
        ELSE
            where = "below P" + NumS$(opp)
        END IF
        explain = "hit building " + where + " at " + NumS$(guessX) + "," + NumS$(guessY)
    ELSE
        IF guessX < 0 THEN
            where = "off left"
        ELSEIF guessX >= SCRW THEN
            where = "off right"
        ELSEIF guessY < 0 THEN
            where = "below ground"
        ELSE
            where = "out of time"
        END IF
        explain = "flew " + where + " at " + NumS$(guessX) + "," + NumS$(guessY)
    END IF
    IF guessCell <> "D" AND guessCell <> "S" THEN
        IF wins > 0 THEN
            dA = bestA - guessA: dP = bestP - guessP
            IF dA > 0 THEN dAS = "+" + NumS$(dA) ELSE dAS = NumS$(dA)
            IF dP > 0 THEN dPS = "+" + NumS$(dP) ELSE dPS = NumS$(dP)
            explain = explain + "; nearest win " + NumS$(bestA) + " " + NumS$(bestP) + " (" + bestCell + ", dA=" + dAS + " dP=" + dPS + ")"
        ELSE
            explain = explain + "; no winning opening throw on this skyline"
        END IF
    END IF
    PRINT "P" + NumS$(seat) + " | D direct  S splash  X self  # building  . off"
    PRINT "GUESS " + NumS$(guessA) + " " + NumS$(guessP) + " " + answer
    PRINT "WINS " + NumS$(wins)
    IF wins > 0 THEN PRINT "NEAREST " + NumS$(bestA) + " " + NumS$(bestP)
    PRINT "COUNTS D " + NumS$(cntD) + " S " + NumS$(cntS) + " X " + NumS$(cntX) + " # " + NumS$(cntSky) + " . " + NumS$(cntOff)
    PRINT "REGIONS " + NumS$(regN) + " " + regStr
    IF bestSq > 0 THEN
        PRINT "SQUARE " + NumS$(bestSq) + " " + NumS$(sqA - bestSq + 1) + " " + NumS$(sqP - bestSq + 1)
    ELSE
        PRINT "SQUARE 0"
    END IF
    PRINT "EXPLAIN " + explain
END SUB

SUB StartServerRound
    IF arenaPairs > 0 THEN
        StartArenaRound
        EXIT SUB
    END IF
    roundNum = roundNum + 1
    OpeningSkyline
    curP = ((roundNum - 1) MOD 2) + 1
    IF roundNum = 1 THEN idleTurns(1) = 0: idleTurns(2) = 0
    aiTurn = 0: cratN = 0
    matchActive = -1
    turnStart = TIMER(.001)
    AppendLog "ROUND " + _TRIM$(STR$(roundNum)) + " SEED=" + _TRIM$(STR$(matchSeed)) + " WIND=" + _TRIM$(STR$(wind))
    DIM k AS INTEGER
    FOR k = 1 TO MAXSLOTS
        IF slotH(k) <> 0 AND slotRole(k) <> ROLE_PENDING THEN SendSkyState k
    NEXT k
END SUB

SUB StartArenaRound
    DIM k AS INTEGER, savedPrng AS _INTEGER64
    IF arenaPair = 0 THEN
        arenaPair = 1: arenaLeg = 1
    ELSEIF arenaLeg = 1 THEN
        arenaLeg = 2
    ELSE
        arenaPair = arenaPair + 1: arenaLeg = 1
    END IF
    roundNum = roundNum + 1
    IF arenaLeg = 1 THEN
        savedPrng = prng
        prng = arenaSkyPrng
        OpeningSkyline
        arenaSkyPrng = prng
        IF arenaPair = 1 THEN prng = arenaSkyPrng ELSE prng = savedPrng
        SaveArenaSkyline
        arenaAgentSeat = 1: arenaAiSeat = 2
    ELSE
        RestoreArenaSkyline
        arenaAgentSeat = 2: arenaAiSeat = 1
    END IF
    IF arenaAgentSlot > 0 AND slotH(arenaAgentSlot) <> 0 THEN
        slotRole(arenaAgentSlot) = arenaAgentSeat
    END IF
    pName(arenaAgentSeat) = arenaAgentName
    pName(arenaAiSeat) = "BOT-T" + NumS$(vsAiTier)
    curP = 2 - (arenaPair MOD 2)
    idleTurns(1) = 0: idleTurns(2) = 0
    aiTurn = 0: cratN = 0: arenaRoundTurns = 0
    pScore(1) = arenaWins: pScore(2) = arenaLosses
    matchActive = -1
    turnStart = TIMER(.001)
    AppendLog "ROUND " + NumS$(roundNum) + " SEED=" + NumS$(matchSeed) + " WIND=" + NumS$(wind) + " PAIR=" + NumS$(arenaPair) + " LEG=" + NumS$(arenaLeg) + " AGENT_SEAT=" + NumS$(arenaAgentSeat)
    IF roundNum > 1 AND arenaAgentSlot > 0 AND slotH(arenaAgentSlot) <> 0 THEN
        SendLine arenaAgentSlot, "SEAT " + NumS$(arenaAgentSeat)
    END IF
    FOR k = 1 TO MAXSLOTS
        IF slotH(k) <> 0 AND slotRole(k) <> ROLE_PENDING THEN SendSkyState k
    NEXT k
END SUB

SUB FinishArenaRound (winSeat AS INTEGER, reason AS STRING)
    DIM winTag AS STRING, resLine AS STRING, outcome AS INTEGER
    IF winSeat = 0 THEN
        winTag = "DRAW": outcome = 0
        arenaUnfinished = arenaUnfinished + 1
    ELSEIF winSeat = arenaAgentSeat THEN
        winTag = "A": outcome = 1
        arenaWins = arenaWins + 1
    ELSE
        winTag = "B": outcome = -1
        arenaLosses = arenaLosses + 1
    END IF
    IF winSeat > 0 THEN
        pScore(1) = arenaWins: pScore(2) = arenaLosses
        Broadcast "SCORE " + NumS$(pScore(1)) + " " + NumS$(pScore(2))
        AppendLog "SCORE " + NumS$(pScore(1)) + " " + NumS$(pScore(2))
    END IF
    resLine = "RESULT round " + NumS$(roundNum) + " pair " + NumS$(arenaPair) + " leg " + NumS$(arenaLeg) + " agent_seat " + NumS$(arenaAgentSeat) + " winner " + winTag + " reason " + reason
    Broadcast resLine
    AppendLog resLine

    DIM rate AS DOUBLE, lo AS DOUBLE, hi AS DOUBLE
    DIM ciMethod AS STRING, verdict AS STRING
    IF arenaLeg = 1 THEN
        arenaLeg1Outcome = outcome
    ELSE
        arenaPairsDone = arenaPair
        DIM pairDiff AS DOUBLE, ePos AS DOUBLE, eNeg AS DOUBLE
        pairDiff = (arenaLeg1Outcome + outcome) / 2.0#
        UpdateSeqE pairDiff, seqPos(), seqNeg(), ePos, eNeg
        IF arenaStop AND arenaPair < arenaPairs THEN
            ArenaScoreInterval arenaWins, arenaLosses, rate, lo, hi, ciMethod, verdict
            IF ePos >= SEQ_STOP_THRESHOLD AND verdict = "A_stronger" THEN
                arenaStoppedEarly = -1: arenaSeqE = ePos
            ELSEIF eNeg >= SEQ_STOP_THRESHOLD AND verdict = "B_stronger" THEN
                arenaStoppedEarly = -1: arenaSeqE = eNeg
            END IF
        END IF
    END IF

    IF (arenaPair >= arenaPairs AND arenaLeg = 2) OR arenaStoppedEarly THEN
        DIM sumLine AS STRING, verdLine AS STRING, stopLine AS STRING
        DIM totalRounds AS LONG
        totalRounds = 2 * arenaPairsDone
        ArenaScoreInterval arenaWins, arenaLosses, rate, lo, hi, ciMethod, verdict
        sumLine = "RESULT arena wins " + NumS$(arenaWins) + " losses " + NumS$(arenaLosses) + " unfinished " + NumS$(arenaUnfinished) + " total " + NumS$(totalRounds) + " rate " + Pct$(rate) + " ci " + Pct$(lo) + " " + Pct$(hi)
        verdLine = "RESULT verdict " + verdict + " ci_method " + ciMethod
        Broadcast sumLine: AppendLog sumLine
        Broadcast verdLine: AppendLog verdLine
        IF arenaStoppedEarly THEN
            stopLine = "RESULT stop pairs " + NumS$(arenaPairsDone) + " max " + NumS$(arenaPairs) + " evalue " + EValS$(arenaSeqE)
            Broadcast stopLine: AppendLog stopLine
        END IF
        DIM fw AS LONG, fl AS LONG, fu AS LONG, cw AS LONG, cl AS LONG, cu AS LONG
        DIM fRate AS DOUBLE, fLo AS DOUBLE, fHi AS DOUBLE, fMeth AS STRING, fVerd AS STRING
        DIM cRate AS DOUBLE, cLo AS DOUBLE, cHi AS DOUBLE, cMeth AS STRING, cVerd AS STRING
        IF refRows THEN
            DIM refLine AS STRING
            RunRefBench arenaPairsDone, REF_FLOOR, vsAiTier, fw, fl, fu, fRate, fLo, fHi, fMeth, fVerd
            refLine = "RESULT ref floor wins " + NumS$(fw) + " losses " + NumS$(fl) + " unfinished " + NumS$(fu) + " total " + NumS$(totalRounds) + " rate " + Pct$(fRate) + " ci " + Pct$(fLo) + " " + Pct$(fHi)
            Broadcast refLine: AppendLog refLine
            RunRefBench arenaPairsDone, REF_CEILING, vsAiTier, cw, cl, cu, cRate, cLo, cHi, cMeth, cVerd
            refLine = "RESULT ref ceiling wins " + NumS$(cw) + " losses " + NumS$(cl) + " unfinished " + NumS$(cu) + " total " + NumS$(totalRounds) + " rate " + Pct$(cRate) + " ci " + Pct$(cLo) + " " + Pct$(cHi)
            Broadcast refLine: AppendLog refLine
        END IF
        PrintArenaSummary rate, lo, hi, ciMethod, verdict, fw, fl, fu, fRate, fLo, fHi, fMeth, cw, cl, cu, cRate, cLo, cHi, cMeth
        Broadcast "BYE match complete"
        matchActive = 0
        matchDone = -1
    ELSE
        StartServerRound
    END IF
END SUB

SUB PrintArenaSummary (rate AS DOUBLE, lo AS DOUBLE, hi AS DOUBLE, ciMethod AS STRING, verdict AS STRING, fw AS LONG, fl AS LONG, fu AS LONG, fRate AS DOUBLE, fLo AS DOUBLE, fHi AS DOUBLE, fMeth AS STRING, cw AS LONG, cl AS LONG, cu AS LONG, cRate AS DOUBLE, cLo AS DOUBLE, cHi AS DOUBLE, cMeth AS STRING)
    DIM avgTenths AS LONG, totalRounds AS LONG
    totalRounds = 2 * arenaPairsDone
    PRINT "=== QBARRAGE TCP ARENA (SEED=" + NumS$(matchSeed) + ") ==="
    PRINT "ROUNDS=" + NumS$(totalRounds) + "  SKYLINES=" + NumS$(arenaPairsDone) + "  (each played twice, rooftops swapped)"
    IF arenaStoppedEarly THEN
        PRINT "EARLY STOP: paired e-process reached " + EValS$(arenaSeqE) + " at " + NumS$(arenaPairsDone) + "/" + NumS$(arenaPairs) + " pairs"
    END IF
    PRINT "A(" + arenaAgentName + ") WINS=" + NumS$(arenaWins) + "  B(T" + NumS$(vsAiTier) + ") WINS=" + NumS$(arenaLosses) + "  UNFINISHED=" + NumS$(arenaUnfinished)
    PRINT "A SCORE=" + Pct$(rate) + "  95% INTERVAL=" + Pct$(lo) + " TO " + Pct$(hi) + " (" + ciMethod + ")"
    IF verdict = "A_stronger" THEN
        PRINT "VERDICT: A is stronger"
    ELSEIF verdict = "B_stronger" THEN
        PRINT "VERDICT: B is stronger"
    ELSE
        PRINT "VERDICT: too close to call, try more rounds"
    END IF
    IF refRows THEN
        PRINT "REF FLOOR(55-DEG) WINS=" + NumS$(fw) + "  B(T" + NumS$(vsAiTier) + ") WINS=" + NumS$(fl) + "  UNFINISHED=" + NumS$(fu) + "  SCORE=" + Pct$(fRate) + "  95% INTERVAL=" + Pct$(fLo) + " TO " + Pct$(fHi) + " (" + fMeth + ")"
        PRINT "REF CEILING(EXACT) WINS=" + NumS$(cw) + "  B(T" + NumS$(vsAiTier) + ") WINS=" + NumS$(cl) + "  UNFINISHED=" + NumS$(cu) + "  SCORE=" + Pct$(cRate) + "  95% INTERVAL=" + Pct$(cLo) + " TO " + Pct$(cHi) + " (" + cMeth + ")"
    END IF
    avgTenths = (arenaTotalTurns * 10) \ totalRounds
    PRINT "AVG TURNS/ROUND=" + NumS$(avgTenths \ 10) + "." + NumS$(avgTenths MOD 10)
    PRINT "ARENA COMPLETE"
END SUB

SUB ExecuteServerShot (seat AS INTEGER, ang AS INTEGER, pwr AS INTEGER)
    DIM shotMsg AS STRING
    idleTurns(seat) = 0
    IF arenaPairs > 0 THEN
        arenaRoundTurns = arenaRoundTurns + 1
        arenaTotalTurns = arenaTotalTurns + 1
    END IF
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
        cratN = cratN + 1: cratX(cratN) = ix: cratY(cratN) = iy
        Broadcast "CRATER " + _TRIM$(STR$(ix)) + " " + _TRIM$(STR$(iy)) + " " + _TRIM$(STR$(CRATER_R))
    END IF

    IF hitP > 0 THEN
        DIM winner AS INTEGER
        winner = 3 - hitP
        IF arenaPairs > 0 THEN
            FinishArenaRound winner, "hit"
        ELSE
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
        END IF
    ELSEIF arenaPairs > 0 AND arenaRoundTurns >= ARENA_MAXTURNS THEN
        FinishArenaRound 0, "unfinished"
    ELSE
        curP = 3 - curP
        turnStart = TIMER(.001)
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

FUNCTION FireProblem$ (slot AS INTEGER, rest AS STRING, aVal AS LONG, pVal AS LONG)
    ' Why this throw is refused, or "" with its angle and power.
    DIM sp AS LONG, aStr AS STRING, pStr AS STRING
    IF slotRole(slot) <> 1 AND slotRole(slot) <> 2 THEN
        FireProblem$ = "spectators cannot fire"
    ELSEIF NOT matchActive THEN
        FireProblem$ = "match not active"
    ELSEIF slotRole(slot) <> curP THEN
        FireProblem$ = "not your turn"
    ELSE
        sp = INSTR(rest, " ")
        IF sp = 0 THEN FireProblem$ = "usage: FIRE angle power": EXIT FUNCTION
        aStr = LEFT$(rest, sp - 1)
        pStr = _TRIM$(MID$(rest, sp + 1))
        IF INSTR(pStr, " ") > 0 OR NOT ParseIntStrict%(aStr, aVal) OR NOT ParseIntStrict%(pStr, pVal) THEN
            FireProblem$ = "angle and power must be integers"
        ELSEIF aVal < 0 OR aVal > 90 OR pVal < 1 OR pVal > 100 THEN
            FireProblem$ = "range: angle 0..90 power 1..100"
        ELSE
            FireProblem$ = ""
        END IF
    END IF
END FUNCTION

SUB EndForSeat (slot AS INTEGER, what AS STRING)
    ' Closes a connection for cause. If a player leaves, the match is over.
    DIM r AS INTEGER
    r = slotRole(slot)
    PRINT "[drop] slot=" + NumS$(slot) + " " + what
    SendLine slot, "BYE " + what
    PartSlot slot
    IF matchActive AND (r = 1 OR r = 2) THEN
        Broadcast "BYE player " + NumS$(r) + " dropped"
        matchActive = 0: matchDone = -1
    END IF
END SUB

SUB HandleClientLine (slot AS INTEGER, lineIn AS STRING)
    DIM raw AS STRING, cmd AS STRING, rest AS STRING, sp AS LONG
    DIM nowSec AS LONG, aVal AS LONG, pVal AS LONG
    raw = _TRIM$(lineIn)
    sp = INSTR(raw, " ")
    IF sp > 0 THEN
        cmd = UCASE$(LEFT$(raw, sp - 1))
        rest = _TRIM$(MID$(raw, sp + 1))
    ELSE
        cmd = UCASE$(raw)
        rest = ""
    END IF

    ' A web page can make a browser send a request to this port, and its
    ' address is then a trusted one. The request line always comes first.
    IF slotRole(slot) = ROLE_PENDING AND INSTR(UCASE$(rest), "HTTP/") > 0 THEN
        EndForSeat slot, "this is not a web server"
        EXIT SUB
    END IF

    ' A legal throw always counts. Turns already limit how many there are,
    ' and losing one to the rate limit would cost the player the turn.
    IF cmd = "FIRE" THEN
        IF FireProblem$(slot, rest, aVal, pVal) = "" THEN
            ExecuteServerShot curP, CINT(aVal), CINT(pVal)
            EXIT SUB
        END IF
    END IF

    nowSec = INT(TIMER)
    IF slotCmdSec(slot) <> nowSec THEN
        slotCmdSec(slot) = nowSec: slotCmdCnt(slot) = 0
    END IF
    slotCmdCnt(slot) = slotCmdCnt(slot) + 1
    IF slotCmdCnt(slot) > 30 THEN
        SendLine slot, "ERR rate limit exceeded"
        EXIT SUB
    END IF
    IF LEN(raw) = 0 THEN EXIT SUB

    ' Acting like a player asks for a seat. Asking questions does not.
    IF slotRole(slot) = ROLE_PENDING THEN
        IF cmd = "PLAY" OR cmd = "NAME" OR cmd = "FIRE" OR cmd = "SAY" THEN
            AdmitPlayer slot
            IF cmd = "PLAY" OR slotH(slot) = 0 THEN EXIT SUB
        END IF
    END IF

    SELECT CASE cmd
        CASE "PING"
            SendLine slot, "PONG"
        CASE "HELP"
            SendLine slot, "INFO COMMANDS: PLAY | WATCH | NAME text | FIRE 0..90 1..100 | SAY text | MAP | STATUS | RULES | PING | QUIT"
        CASE "RULES"
            SendRules slot
        CASE "STATUS"
            DIM remSec AS LONG
            IF matchActive THEN
                remSec = INT(turnTimeout - Since#(turnStart))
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
            PartSlot slot
            IF matchActive AND (qRole = 1 OR qRole = 2) THEN
                Broadcast "BYE player " + _TRIM$(STR$(qRole)) + " quit"
                matchActive = 0: matchDone = -1
            END IF
        CASE "WATCH"
            IF slotRole(slot) = ROLE_SPEC THEN
                SendLine slot, "ERR already watching"
            ELSEIF matchActive AND slotRole(slot) <> ROLE_PENDING THEN
                SendLine slot, "ERR match already started"
            ELSE
                AdmitSpectator slot
            END IF
        CASE "PLAY"
            IF slotRole(slot) = ROLE_SPEC THEN
                SendLine slot, "ERR spectators cannot take a seat, reconnect to play"
            ELSE
                SendLine slot, "ERR already seated"
            END IF
        CASE "NAME"
            IF slotRole(slot) <> 1 AND slotRole(slot) <> 2 THEN
                SendLine slot, "ERR spectators cannot set player name"
            ELSEIF LEN(rest) = 0 OR LEN(rest) > 16 THEN
                SendLine slot, "ERR name must be 1 to 16 printable chars"
            ELSE
                pName(slotRole(slot)) = rest
                IF arenaPairs > 0 AND slot = arenaAgentSlot THEN arenaAgentName = rest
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
            SendLine slot, "ERR " + FireProblem$(slot, rest, aVal, pVal)
        CASE ELSE
            SendLine slot, "ERR unknown command"
    END SELECT
END SUB

SUB FeedServerBytes (slot AS INTEGER, chunk AS STRING)
    ' Strips Telnet IAC sequences (0xFF) with proper 4-state FSM and
    ' frames LF-terminated lines <= 120 bytes. One tick handles 4096 bytes;
    ' the rest waits its turn.
    DIM i AS LONG, b AS INTEGER, lim AS LONG
    lim = LEN(chunk): IF lim > 4096 THEN lim = 4096
    slotRest(slot) = MID$(chunk, lim + 1)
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
                ' Answering a flood would slow the game for everyone else
                IF slotLnSec(slot) <> INT(TIMER) THEN slotLnSec(slot) = INT(TIMER): slotLnCnt(slot) = 0
                slotLnCnt(slot) = slotLnCnt(slot) + 1
                IF slotLnCnt(slot) > FLOODLINES THEN EndForSeat slot, "too many lines": EXIT SUB
                IF slotRole(slot) <> ROLE_PENDING THEN slotSince(slot) = TIMER(.001)
                ' A web address can push HTTP past the end of the kept line
                IF slotLong(slot) AND slotRole(slot) = ROLE_PENDING THEN EndForSeat slot, "the first line is too long": EXIT SUB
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
    IF LEN(logPath) > 0 THEN
        IF NOT TryLog%("") THEN
            PRINT "ERROR: cannot write the log file " + logPath
            SYSTEM 1
        END IF
    END IF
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
    IF arenaPairs > 0 THEN PRINT "MODE: TCP ARENA (" + NumS$(arenaPairs) + " paired skylines = " + NumS$(2 * arenaPairs) + " rounds vs AI tier " + NumS$(vsAiTier) + ")"

    SeedPrng matchSeed
    arenaSkyPrng = prng
    arenaPair = 0: arenaLeg = 0: arenaAgentSeat = 1: arenaAiSeat = 2: arenaAgentSlot = 0
    arenaWins = 0: arenaLosses = 0: arenaUnfinished = 0: arenaTotalTurns = 0: arenaRoundTurns = 0
    ResetArenaSeq
    arenaAgentName = "SYSOP-1"
    pName(1) = "SYSOP-1": pName(2) = "SYSOP-2"
    IF vsAiTier > 0 THEN pName(2) = "BOT-T" + _TRIM$(STR$(vsAiTier))
    pScore(1) = 0: pScore(2) = 0
    roundNum = 0: matchActive = 0: matchDone = 0

    DIM conn AS LONG, addr AS STRING, k AS INTEGER, freeS AS INTEGER
    DIM chunk AS STRING, leaving AS INTEGER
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
                    PRINT "[full] peer=" + addr
                    chunk = "HELLO qbarrage 1" + CHR$(10) + "BYE server is full" + CHR$(10)
                    PUT #conn, , chunk
                    PartWith conn, MAXPART - MAXSLOTS
                ELSE
                    CloseSlot freeS ' clears every per-connection field
                    slotH(freeS) = conn
                    slotAddr(freeS) = addr
                    slotRole(freeS) = ROLE_PENDING
                    slotSince(freeS) = TIMER(.001)
                    PRINT "[accept] slot=" + NumS$(freeS) + " peer=" + addr
                    SendLine freeS, "HELLO qbarrage 1"
                    SendLine freeS, "INFO PLAY takes a seat, WATCH only looks. No answer in " + _TRIM$(STR$(seatWait)) + "s means PLAY."
                END IF
            END IF
        END IF

        ' 2. A connection that never answers plays, as plain telnet always has
        IF NOT matchDone THEN
            FOR k = 1 TO MAXSLOTS
                IF slotH(k) <> 0 AND slotRole(k) = ROLE_PENDING THEN
                    IF Since#(slotSince(k)) >= seatWait THEN AdmitPlayer k
                END IF
            NEXT k
        END IF

        ' 3. Start match once seats are filled
        IF NOT matchActive AND NOT matchDone THEN
            IF FindSeatSlot%(1) > 0 AND (vsAiTier > 0 OR FindSeatSlot%(2) > 0) THEN
                StartServerRound
            END IF
        END IF

        ' 4. Built-in server AI turn if --vs-ai enabled
        IF matchActive AND vsAiTier > 0 AND curP = arenaAiSeat THEN
            DIM aiA AS INTEGER, aiP AS INTEGER
            ComputeAiForSeat arenaAiSeat, vsAiTier, aiTurn, aiA, aiP
            aiTurn = aiTurn + 1
            ExecuteServerShot arenaAiSeat, aiA, aiP
        END IF

        ' 5. Read incoming TCP chunks from every connected slot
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
                ELSEIF matchDone = 0 OR slotRole(k) <> ROLE_PENDING THEN
                    ' A PLAY for the next match stays unread until it can count
                    chunk = slotRest(k)
                    IF LEN(chunk) = 0 THEN GET #slotH(k), , chunk
                    IF LEN(chunk) > 0 THEN FeedServerBytes k, chunk
                END IF
            END IF
        NEXT k

        ' 6. Turn timeout check (60s default)
        IF matchActive THEN
            IF Since#(turnStart) >= turnTimeout THEN
                Broadcast "INFO P" + _TRIM$(STR$(curP)) + " FORFEITED TURN (TIMEOUT)"
                IF arenaPairs > 0 THEN
                    FinishArenaRound 3 - curP, "forfeit"
                ELSE
                    idleTurns(curP) = idleTurns(curP) + 1
                    IF idleTurns(curP) >= MAXFORFEIT THEN
                        ' Nobody is there. Ending the match frees every seat.
                        Broadcast "BYE player " + NumS$(curP) + " is away"
                        matchActive = 0: matchDone = -1
                    ELSE
                        curP = 3 - curP
                        turnStart = TIMER(.001)
                        Broadcast "TURN " + _TRIM$(STR$(curP))
                    END IF
                END IF
            END IF
        ELSEIF matchDone = 0 THEN
            ' A seat is not kept forever for someone who may be gone
            FOR k = 1 TO MAXSLOTS
                IF slotRole(k) = 1 OR slotRole(k) = 2 THEN
                    IF Since#(slotSince(k)) >= lobbyWait THEN EndForSeat k, "nobody came, connect again to keep waiting"
                END IF
            NEXT k
        END IF

        ' 7. Exit or reset once a match ends and all clients drain
        IF matchDone THEN
            FOR k = 1 TO MAXSLOTS
                IF slotRole(k) <> ROLE_PENDING THEN
                    PartSlot k
                ELSEIF keepAlive THEN
                    ' Undecided: stays for the next match, with a fresh wait
                    slotSince(k) = TIMER(.001)
                ELSE
                    SendLine k, "BYE match complete": PartSlot k
                END IF
            NEXT k
            IF keepAlive THEN
                matchSeed = ((matchSeed * 73 + 1337) MOD 89999) + 10000
                SeedPrng matchSeed
                arenaSkyPrng = prng
                arenaPair = 0: arenaLeg = 0: arenaAgentSeat = 1: arenaAiSeat = 2: arenaAgentSlot = 0
                arenaWins = 0: arenaLosses = 0: arenaUnfinished = 0: arenaTotalTurns = 0: arenaRoundTurns = 0
                ResetArenaSeq
                arenaAgentName = "SYSOP-1"
                pScore(1) = 0: pScore(2) = 0
                pName(1) = "SYSOP-1": pName(2) = "SYSOP-2"
                IF vsAiTier > 0 THEN pName(2) = "BOT-T" + _TRIM$(STR$(vsAiTier))
                roundNum = 0: matchActive = 0: matchDone = 0
                PRINT "[keep-alive] ready for next match (SEED=" + _TRIM$(STR$(matchSeed)) + ")"
            ELSE
                FlushAll
                EXIT DO
            END IF
        END IF

        FlushAll
        leaving = StillParting%
        _LIMIT 60
    LOOP

    DO WHILE StillParting%
        _LIMIT 60
    LOOP
    CLOSE #hostH
    PRINT "SERVER SHUTDOWN CLEAN"
END SUB

' --- TERMINAL CLIENT (--join, --watch) AND AUTOMATED BOT CLIENT (--bot) ---

SUB RunClient (hostPort AS STRING, kind AS INTEGER, tier AS INTEGER)
    ' kind 0 = player, 1 = bot, 2 = spectator
    DIM colPos AS LONG, host AS STRING, portS AS STRING
    colPos = INSTR(hostPort, ":")
    IF colPos = 0 THEN
        host = hostPort: portS = "4000"
    ELSE
        host = LEFT$(hostPort, colPos - 1)
        portS = MID$(hostPort, colPos + 1)
    END IF

    cliConn = _OPENCLIENT("TCP/IP:" + portS + ":" + host)
    IF cliConn = 0 THEN
        PRINT "ERROR: could not connect to " + host + ":" + portS
        SYSTEM 1
    END IF
    PRINT "CONNECTED TO " + host + ":" + portS

    SeedPrng (INT(TIMER * 100) MOD 89999) + 10000
    cliState = CS_HELLO: cliSeat = 0: cliError = ""
    cliBot = (kind = 1): cliTier = tier: cliBotTurn = 0
    IF cliBot THEN inMode = IN_NONE
    OpenKeys kind
    ClearSky

    DIM rx AS STRING, chunk AS STRING, live AS INTEGER
    IF kind = 0 THEN
        SendCommand "PLAY"
    ELSEIF kind = 1 THEN
        SendCommand "NAME QBOT-" + NumS$(tier)
    ELSE
        SendCommand "WATCH"
    END IF

    DO
        live = _CONNECTED(cliConn)
        chunk = ""
        GET #cliConn, , chunk
        IF LEN(chunk) > 0 THEN FeedClientBytes rx, chunk
        IF LEN(cliError) > 0 OR cliState = CS_BYE THEN EXIT DO
        IF live = 0 AND LEN(chunk) = 0 THEN EXIT DO

        IF cliBot AND cliState = CS_DRAFT THEN
            DIM bA AS INTEGER, bP AS INTEGER
            ComputeAiForSeat cliSeat, cliTier, cliBotTurn, bA, bP
            cliBotTurn = cliBotTurn + 1
            RunLocalCommand NumS$(bA) + " " + NumS$(bP)
        END IF
        PollInput
        RefreshPrompt
        _LIMIT 60
    LOOP

    ErasePrompt
    CloseKeys
    CLOSE #cliConn
    IF LEN(cliError) > 0 THEN
        PRINT "PROTOCOL ERROR: " + cliError
        PRINT "DISCONNECTED"
        SYSTEM 3
    END IF
    IF cliState <> CS_BYE THEN PRINT "CONNECTION LOST"
    PRINT "DISCONNECTED"
END SUB

SUB SendCommand (lineText AS STRING)
    DIM payload AS STRING
    payload = lineText + CHR$(10)
    IF _CONNECTED(cliConn) THEN PUT #cliConn, , payload
END SUB

SUB FeedClientBytes (rx AS STRING, chunk AS STRING)
    ' Splits the stream into lines. A partial line may hold MAXLINE bytes plus
    ' a CR; anything longer is not this protocol.
    DIM p0 AS LONG, nl AS LONG, lineIn AS STRING
    rx = rx + chunk
    p0 = 1
    DO
        nl = INSTR(p0, rx, CHR$(10))
        IF nl = 0 THEN EXIT DO
        lineIn = MID$(rx, p0, nl - p0)
        p0 = nl + 1
        IF RIGHT$(lineIn, 1) = CHR$(13) THEN lineIn = LEFT$(lineIn, LEN(lineIn) - 1)
        IF LEN(lineIn) > MAXLINE THEN cliError = "line longer than 120 bytes": EXIT SUB
        ProcessRecord lineIn
        IF LEN(cliError) > 0 OR cliState = CS_BYE THEN EXIT SUB
    LOOP
    rx = MID$(rx, p0)
    IF LEN(rx) > MAXLINE + 1 THEN cliError = "line longer than 120 bytes"
END SUB

FUNCTION PlainText$ (s AS STRING)
    ' Remote bytes are text. Whatever is not printable ASCII shows as "?", so
    ' the only terminal control codes on screen are this program's own.
    DIM i AS LONG, a AS INTEGER, o AS STRING
    o = s
    FOR i = 1 TO LEN(o)
        a = ASC(o, i)
        IF a < 32 OR a > 126 THEN ASC(o, i) = 63
    NEXT i
    PlainText$ = o
END FUNCTION

FUNCTION ReadInts% (rest AS STRING, want AS INTEGER, v() AS LONG)
    ' Reads exactly want integers separated by single spaces.
    DIM p0 AS LONG, sp AS LONG, k AS INTEGER, i AS LONG, a AS INTEGER, tok AS STRING
    ReadInts% = 0
    p0 = 1
    FOR k = 1 TO want
        sp = INSTR(p0, rest, " ")
        IF k = want THEN
            IF sp > 0 THEN EXIT FUNCTION
            sp = LEN(rest) + 1
        ELSEIF sp = 0 THEN
            EXIT FUNCTION
        END IF
        tok = MID$(rest, p0, sp - p0)
        IF LEN(tok) = 0 OR LEN(tok) > 10 THEN EXIT FUNCTION
        FOR i = 1 TO LEN(tok)
            a = ASC(tok, i)
            IF a < 48 OR a > 57 THEN
                IF NOT (i = 1 AND a = 45 AND LEN(tok) > 1) THEN EXIT FUNCTION
            END IF
        NEXT i
        IF ABS(VAL(tok)) > 2147483647# THEN EXIT FUNCTION
        v(k) = VAL(tok)
        p0 = sp + 1
    NEXT k
    ReadInts% = -1
END FUNCTION

SUB ProcessRecord (lineIn AS STRING)
    ' Checks one server record completely before it touches the terrain, the
    ' turn or the screen. A bad record sets cliError and changes nothing else.
    DIM sp AS LONG, tok AS STRING, rest AS STRING, v(1 TO 3) AS LONG, ok AS INTEGER
    sp = INSTR(lineIn, " ")
    IF sp > 0 THEN
        tok = LEFT$(lineIn, sp - 1): rest = MID$(lineIn, sp + 1)
    ELSE
        tok = lineIn: rest = ""
    END IF

    IF cliState = CS_HELLO THEN
        IF lineIn = "HELLO qbarrage 1" THEN
            cliState = CS_LOBBY: ShowRecord lineIn
        ELSE
            cliError = "expected HELLO qbarrage 1, got: " + PlainText$(lineIn)
        END IF
        EXIT SUB
    END IF

    ' Text records are allowed at any time.
    SELECT CASE tok
        CASE "INFO", "PONG", "RULE", "RESULT"
            ShowRecord lineIn: EXIT SUB
        CASE "SAY"
            IF LEFT$(rest, 2) = "1 " OR LEFT$(rest, 2) = "2 " THEN
                ShowRecord lineIn: EXIT SUB
            END IF
        CASE "ERR"
            ShowRecord lineIn
            IF cliState = CS_VERDICT THEN cliState = CS_DRAFT
            EXIT SUB
        CASE "BYE"
            ShowRecord lineIn
            cliState = CS_BYE
            EXIT SUB
    END SELECT

    ok = 0
    SELECT CASE tok
        CASE "SEAT"
            IF (cliState = CS_LOBBY OR (cliState <> CS_SYNC AND cliSeat > 0)) AND shotStep = 0 AND ReadInts%(rest, 1, v()) THEN
                IF v(1) = 1 OR v(1) = 2 THEN cliSeat = v(1): ok = -1
            END IF
        CASE "SPEC"
            IF cliState = CS_LOBBY AND rest = "" THEN cliSeat = 0: ok = -1
        CASE "SEED"
            ' A snapshot may start once the last shot is fully reported.
            IF cliState <> CS_SYNC AND shotStep = 0 AND ReadInts%(rest, 1, v()) THEN
                cliState = CS_SYNC: cliGot = 0: cliSkyN = 0: cliBotTurn = 0
                ClearSky: ClearTrailGrid
                ok = -1
            END IF
        CASE "ROUND"
            IF cliState = CS_SYNC AND cliSkyN = 0 AND ReadInts%(rest, 1, v()) THEN
                IF v(1) >= 1 THEN ok = -1
            END IF
        CASE "SKY"
            IF cliState = CS_SYNC AND cliGot = 0 AND cliSkyN < 64 AND ReadInts%(rest, 3, v()) THEN
                IF v(1) >= 0 AND v(1) < SCRW AND v(2) >= 1 AND v(2) <= SCRW - v(1) AND v(3) >= 1 AND v(3) <= SCRH THEN
                    AddBuilding CINT(v(1)), CINT(v(2)), CINT(v(3))
                    cliSkyN = cliSkyN + 1: ok = -1
                END IF
            END IF
        CASE "SKYEND"
            IF cliState = CS_SYNC AND cliGot = 0 AND cliSkyN > 0 AND rest = "" THEN cliGot = 1: ok = -1
        CASE "POS"
            IF cliState = CS_SYNC AND (cliGot AND 1) AND ReadInts%(rest, 3, v()) THEN
                IF (v(1) = 1 OR v(1) = 2) AND v(2) >= 0 AND v(2) < SCRW AND v(3) >= 0 AND v(3) < SCRH THEN
                    pX(v(1)) = v(2): pY(v(1)) = v(3)
                    cliGot = cliGot OR (2 * v(1)): ok = -1
                END IF
            END IF
        CASE "WIND"
            IF cliState = CS_SYNC AND (cliGot AND 1) AND ReadInts%(rest, 1, v()) THEN
                IF ABS(v(1)) <= MAXWIND THEN wind = v(1): cliGot = cliGot OR 8: ok = -1
            END IF
        CASE "SCORE"
            IF cliState >= CS_SYNC AND shotStep = 0 AND ReadInts%(rest, 2, v()) THEN
                IF v(1) >= 0 AND v(2) >= 0 THEN
                    pScore(1) = v(1): pScore(2) = v(2)
                    cliGot = cliGot OR 16: ok = -1
                END IF
            END IF
        CASE "TURN"
            IF cliState >= CS_SYNC AND cliGot = 31 AND shotStep = 0 AND ReadInts%(rest, 1, v()) THEN
                IF v(1) = 1 OR v(1) = 2 THEN
                    IF cliState = CS_SYNC THEN DrawSkyline
                    IF v(1) = cliSeat THEN cliState = CS_DRAFT ELSE cliState = CS_IDLE
                    ok = -1
                END IF
            END IF
        CASE "SHOT"
            IF cliState >= CS_IDLE AND shotStep = 0 AND ReadInts%(rest, 3, v()) THEN
                IF (v(1) = 1 OR v(1) = 2) AND v(2) >= 0 AND v(2) <= 90 AND v(3) >= 1 AND v(3) <= 100 THEN
                    shotP = v(1): shotA = v(2): shotPw = v(3)
                    shotStep = 1: ok = -1
                END IF
            END IF
        CASE "IMPACT"
            ok = TakeImpact%(rest)
        CASE "CRATER"
            IF ReadInts%(rest, 3, v()) THEN
                IF v(1) >= 0 AND v(1) < SCRW AND v(2) >= 0 AND v(2) < SCRH AND v(3) >= 1 AND v(3) <= 40 THEN
                    IF cliState = CS_SYNC AND cliGot = 0 AND cliSkyN > 0 THEN
                        CarveCrater CINT(v(1)), CINT(v(2)), CINT(v(3)): ok = -1
                    ELSEIF shotStep = 2 AND v(1) = shotX AND v(2) = shotY THEN
                        CommitShot CINT(v(3)): ok = -1
                    END IF
                END IF
            END IF
    END SELECT

    IF NOT ok THEN
        cliError = "unexpected or malformed record: " + PlainText$(lineIn)
        EXIT SUB
    END IF
    ShowRecord lineIn
    IF shotStep = 3 THEN shotStep = 0: DrawSkyline
END SUB

FUNCTION TakeImpact% (rest AS STRING)
    ' IMPACT x y SKY | PLAYER n | OFF. OFF ends the shot; the others need the
    ' matching CRATER before anything is drawn.
    DIM p1 AS LONG, p2 AS LONG, whatS AS STRING, v(1 TO 3) AS LONG
    TakeImpact% = 0
    IF shotStep <> 1 THEN EXIT FUNCTION
    p1 = INSTR(rest, " "): IF p1 = 0 THEN EXIT FUNCTION
    p2 = INSTR(p1 + 1, rest, " "): IF p2 = 0 THEN EXIT FUNCTION
    IF NOT ReadInts%(LEFT$(rest, p2 - 1), 2, v()) THEN EXIT FUNCTION
    IF v(1) < -1 OR v(1) > SCRW OR v(2) < -1 OR v(2) > 2000 THEN EXIT FUNCTION
    whatS = MID$(rest, p2 + 1)
    shotX = v(1): shotY = v(2)
    IF whatS = "OFF" THEN
        CommitShot 0
    ELSEIF whatS = "SKY" OR whatS = "PLAYER 1" OR whatS = "PLAYER 2" THEN
        shotStep = 2
    ELSE
        EXIT FUNCTION
    END IF
    TakeImpact% = -1
END FUNCTION

SUB CommitShot (rad AS INTEGER)
    TraceClientShot shotP, shotA, shotPw, (rad > 0)
    IF rad > 0 THEN CarveCrater shotX, shotY, rad
    cliState = CS_IDLE ' the server says whose turn comes next
    shotStep = 3 ' draw once the record itself is shown
END SUB

' --- CLIENT SCREEN: records, skyline and the one-line prompt ---

SUB ShowRaw (s AS STRING)
    ErasePrompt
    PRINT s
END SUB

SUB ShowRecord (lineIn AS STRING)
    ' Plain mode logs every record. Color mode leaves out the ones the
    ' skyline already shows.
    DIM sp AS LONG, tok AS STRING, t AS STRING
    t = PlainText$(lineIn)
    IF ansiMode = 0 THEN ShowRaw "< " + t: EXIT SUB
    sp = INSTR(t, " ")
    IF sp > 0 THEN tok = LEFT$(t, sp - 1) ELSE tok = t
    IF INSTR("|SEED|SKY|SKYEND|POS|WIND|CRATER|TURN|", "|" + tok + "|") > 0 THEN EXIT SUB
    IF tok = "SAY" THEN t = "P" + MID$(t, 5, 1) + ": " + MID$(t, 7)
    IF tok = "INFO" THEN t = MID$(t, 6)
    ShowInk t
END SUB

SUB ShowInk (s AS STRING)
    ' Phosphor green or amber. A classic Windows console prints escape codes
    ' as text unless a program turns them on, so Windows gets COLOR instead.
    IF ansiMode = 0 THEN ShowRaw s: EXIT SUB
    IF INSTR(_OS$, "[WINDOWS]") > 0 THEN
        ErasePrompt
        IF ansiMode = 1 THEN COLOR 10 ELSE COLOR 14
        PRINT s
        COLOR 7
    ELSEIF ansiMode = 1 THEN
        ShowRaw CHR$(27) + "[92m" + s + CHR$(27) + "[0m"
    ELSE
        ShowRaw CHR$(27) + "[93m" + s + CHR$(27) + "[0m"
    END IF
END SUB

SUB DrawSkyline
    IF NOT cliBot THEN PrintLocalAsciiMap
END SUB

SUB Note (s AS STRING)
    ShowRaw "* " + s
END SUB

SUB ErasePrompt
    IF promptOn = 0 THEN EXIT SUB
    PRINT CHR$(13) + SPACE$(promptLen) + CHR$(13);
    promptOn = 0
END SUB

SUB RefreshPrompt
    ' Redraws the prompt and the unsent draft under whatever just arrived.
    DIM p AS STRING, d AS STRING
    IF inMode <> IN_KEYS OR promptOn THEN EXIT SUB
    SELECT CASE cliState
        CASE CS_DRAFT: p = "your throw (angle power)> "
        CASE CS_VERDICT: p = "sent, waiting> "
        CASE CS_IDLE, CS_SYNC
            IF cliSeat = 0 THEN p = "watching> " ELSE p = "their throw> "
        CASE ELSE: p = "waiting for a match> "
    END SELECT
    d = draft
    IF LEN(d) > 50 THEN d = "..." + RIGHT$(d, 47) ' stay on one 80-column row
    p = p + d
    PRINT p;
    promptLen = LEN(p): promptOn = -1
END SUB

' --- CLIENT INPUT: the network keeps running while the player types ---

SUB OpenKeys (kind AS INTEGER)
    draft = "": promptOn = 0: inPos = 0: inPart = "": ttyH = 0
    IF inMode <> IN_KEYS THEN EXIT SUB
    IF INSTR(_OS$, "[WINDOWS]") > 0 THEN EXIT SUB
    ' A terminal read normally blocks until Enter. "min 0 time 0" makes it
    ' return at once, so the loop keeps serving the network. Ctrl+C then
    ' arrives as a key, and CloseKeys always gets to undo this.
    IF SHELL("test -t 0 && test -t 1") = 0 THEN
        IF SHELL("stty -icanon -echo -isig min 0 time 0 < /dev/tty") = 0 THEN
            ttyH = FREEFILE
            OPEN "/dev/tty" FOR BINARY AS #ttyH
            EXIT SUB
        END IF
    END IF
    IF kind = 2 THEN inMode = IN_NONE ELSE inMode = IN_LINE
END SUB

SUB CloseKeys
    DIM rc AS LONG
    IF ttyH = 0 THEN EXIT SUB
    CLOSE #ttyH: ttyH = 0
    rc = SHELL("stty icanon echo isig min 1 time 0 < /dev/tty")
END SUB

SUB PollInput
    DIM lineIn AS STRING
    SELECT CASE inMode
        CASE IN_KEYS
            IF ttyH > 0 THEN PollTty ELSE PollConsole
        CASE IN_FILE
            PollFile
        CASE IN_LINE
            ' Blocking fallback: only ask when it is this player's throw.
            IF cliState = CS_DRAFT THEN
                LINE INPUT "angle power | SAY text | MAP | QUIT> ", lineIn
                RunLocalCommand lineIn
            END IF
    END SELECT
END SUB

SUB PollTty
    DIM ch AS STRING * 1, a AS INTEGER, n AS INTEGER
    FOR n = 1 TO 64
        ch = CHR$(0)
        GET #ttyH, , ch
        a = ASC(ch)
        IF a = 0 THEN
            ' No key is waiting. The Mac C library remembers an empty read as
            ' the end of the file for good, so open the terminal afresh.
            CLOSE #ttyH
            OPEN "/dev/tty" FOR BINARY AS #ttyH
            escSkip = 0
            EXIT SUB
        END IF
        IF escSkip THEN
            ' Swallow arrow and function key sequences
            IF a <> 91 AND a <> 79 AND a >= 64 AND a <= 126 THEN escSkip = 0
        ELSEIF a = 27 THEN
            escSkip = -1
        ELSE
            TypeKey a
        END IF
    NEXT n
END SUB

SUB PollConsole
    ' The Windows console reports key positions.
    DIM k AS LONG, n AS INTEGER, c AS STRING
    FOR n = 1 TO 64
        IF _CONSOLEINPUT = 0 THEN EXIT SUB
        k = _CINP
        IF ABS(k) = 42 OR ABS(k) = 54 THEN
            shiftOn = (k > 0)
        ELSE
            c = ConsoleKey$(k, shiftOn)
            IF LEN(c) > 0 THEN TypeKey ASC(c)
        END IF
    NEXT n
END SUB

FUNCTION ConsoleKey$ (k AS LONG, shifted AS INTEGER)
    ' The character at a key position of a US keyboard, or "". Codes 71 to 83
    ' give "": the arrow keys and the number pad share them, and an arrow must
    ' not type a digit into a throw.
    CONST ROWS = "1234567890-=  qwertyuiop[]  asdfghjkl;'` \zxcvbnm,./"
    CONST UPPER = "!@#$%^&*()_+  QWERTYUIOP{}  ASDFGHJKL:~~ |ZXCVBNM<>?"
    DIM c AS STRING
    ConsoleKey$ = ""
    SELECT CASE k
        CASE 14: ConsoleKey$ = CHR$(8)
        CASE 28: ConsoleKey$ = CHR$(13)
        CASE 57: ConsoleKey$ = " "
        CASE 2 TO 53
            IF shifted THEN c = MID$(UPPER, k - 1, 1) ELSE c = MID$(ROWS, k - 1, 1)
            IF k = 40 AND shifted THEN c = CHR$(34)
            IF c <> " " THEN ConsoleKey$ = c
    END SELECT
END FUNCTION

SUB TypeKey (a AS INTEGER)
    DIM lineIn AS STRING
    IF a = 3 OR a = 4 THEN
        ErasePrompt: CloseKeys
        PRINT "DISCONNECTED"
        SYSTEM 0
    ELSEIF a = 13 OR a = 10 THEN
        lineIn = draft: draft = ""
        RunLocalCommand lineIn
    ELSEIF a = 8 OR a = 127 THEN
        IF LEN(draft) > 0 THEN draft = LEFT$(draft, LEN(draft) - 1)
    ELSEIF a >= 32 AND a <= 126 AND LEN(draft) < 100 THEN
        draft = draft + CHR$(a)
    ELSE
        EXIT SUB
    END IF
    ErasePrompt
END SUB

SUB PollFile
    ' Commands appended to a file, one per line, for scripts and tests.
    STATIC tick AS LONG
    DIM fh AS LONG, more AS STRING, nl AS LONG, lineIn AS STRING
    tick = tick + 1
    IF tick MOD 6 = 0 AND _FILEEXISTS(inPath) THEN
        fh = FREEFILE
        OPEN inPath FOR BINARY AS #fh
        IF LOF(fh) > inPos THEN
            more = SPACE$(LOF(fh) - inPos)
            GET #fh, inPos + 1, more
            inPos = inPos + LEN(more)
            inPart = inPart + more
        END IF
        CLOSE #fh
    END IF
    nl = INSTR(inPart, CHR$(10))
    IF nl = 0 THEN EXIT SUB
    lineIn = LEFT$(inPart, nl - 1): inPart = MID$(inPart, nl + 1)
    IF RIGHT$(lineIn, 1) = CHR$(13) THEN lineIn = LEFT$(lineIn, LEN(lineIn) - 1)
    RunLocalCommand lineIn
END SUB

SUB RunLocalCommand (lineIn AS STRING)
    ' Only a complete, legal throw on this player's turn starts a verdict
    ' wait. Everything else leaves the turn where it was.
    DIM t AS STRING, sp AS LONG, cmd AS STRING, rest AS STRING, v(1 TO 3) AS LONG
    t = _TRIM$(lineIn)
    IF LEN(t) = 0 THEN EXIT SUB
    IF t <> PlainText$(t) OR LEN(t) > MAXLINE THEN Note "NOT SENT: use up to 120 plain characters": EXIT SUB
    sp = INSTR(t, " ")
    IF sp > 0 THEN
        cmd = UCASE$(LEFT$(t, sp - 1)): rest = _TRIM$(MID$(t, sp + 1))
    ELSE
        cmd = UCASE$(t): rest = ""
    END IF
    IF INSTR("0123456789-", LEFT$(cmd, 1)) > 0 THEN rest = t: cmd = "FIRE"

    IF cmd <> "FIRE" THEN
        IF LEN(rest) > 0 THEN cmd = cmd + " " + rest
        IF NOT cliBot THEN ShowRaw "> " + cmd
        SendCommand cmd
        EXIT SUB
    END IF

    DO WHILE INSTR(rest, "  ") > 0
        rest = LEFT$(rest, INSTR(rest, "  ")) + MID$(rest, INSTR(rest, "  ") + 2)
    LOOP
    IF cliState <> CS_DRAFT THEN
        IF cliSeat = 0 THEN
            Note "NOT SENT: you are not seated"
        ELSE
            draft = t ' keep it ready for the next turn
            Note "NOT SENT: not your throw yet"
        END IF
        EXIT SUB
    END IF
    IF NOT ReadInts%(rest, 2, v()) THEN Note "NOT SENT: type an angle and a power, like 52 68": EXIT SUB
    IF v(1) < 0 OR v(1) > 90 OR v(2) < 1 OR v(2) > 100 THEN Note "NOT SENT: angle 0..90, power 1..100": EXIT SUB
    cliState = CS_VERDICT
    ShowRaw "> FIRE " + NumS$(v(1)) + " " + NumS$(v(2))
    SendCommand "FIRE " + NumS$(v(1)) + " " + NumS$(v(2))
END SUB

SUB ClearTrailGrid
    DIM r AS INTEGER, c AS INTEGER
    FOR c = 0 TO 61
        FOR r = 0 TO 13
            trailGrid(c, r) = 0
        NEXT r
    NEXT c
END SUB

SUB TraceClientShot (seat AS INTEGER, ang AS INTEGER, pwr AS INTEGER, landed AS INTEGER)
    ' Dots along the throw, and a star where the server says it landed. The
    ' first pass finds when the arc is closest to that point; the second one
    ' draws no further than that.
    ClearTrailGrid
    DIM s AS DOUBLE, x0 AS DOUBLE, y0 AS DOUBLE, v AS DOUBLE, rad AS DOUBLE
    DIM t AS DOUBLE, nx AS DOUBLE, ny AS DOUBLE, d AS DOUBLE, best AS DOUBLE
    DIM tEnd AS DOUBLE, tBest AS DOUBLE, pass AS INTEGER
    IF seat = 1 THEN s = 1.0# ELSE s = -1.0#
    x0 = pX(seat) + s * LAUNCH_DX: y0 = pY(seat) + LAUNCH_DY
    v = VMAX * pwr / 100.0#: rad = ang * PI / 180.0#
    best = 1E12: tEnd = FLIGHT_MAX
    FOR pass = 1 TO 2
        t = DT
        DO WHILE t <= tEnd
            nx = x0 + s * v * COS(rad) * t + 0.5# * wind * t * t
            ny = y0 + v * SIN(rad) * t - 0.5# * GRAV * t * t
            IF nx < 0 OR nx >= SCRW OR ny < 0 THEN EXIT DO
            IF pass = 2 THEN
                MarkTrail nx, ny, 1
            ELSE
                d = (nx - shotX) * (nx - shotX) + (ny - shotY) * (ny - shotY)
                IF d <= best THEN best = d: tBest = t
            END IF
            t = t + DT
        LOOP
        IF landed THEN tEnd = tBest
    NEXT pass
    IF landed THEN MarkTrail shotX, shotY, 2
END SUB

SUB MarkTrail (x AS DOUBLE, y AS DOUBLE, mark AS INTEGER)
    ' The map samples x = 10, 20, ... and y = 0, 24, ...; use the nearest.
    DIM gc AS INTEGER, gr AS INTEGER
    gc = INT((x - 10.0#) / 10.0# + 0.5#): gr = INT(y / 24.0# + 0.5#)
    IF mark = 2 THEN ' a landing at the very edge still belongs on the map
        IF gc < 0 THEN gc = 0
        IF gc > 61 THEN gc = 61
    END IF
    IF gc >= 0 AND gc <= 61 AND gr >= 0 AND gr <= 13 THEN trailGrid(gc, gr) = mark
END SUB

SUB PrintLocalAsciiMap
    DIM row AS INTEGER, col AS INTEGER, wx AS INTEGER, wy AS INTEGER
    DIM lineS AS STRING, ch AS STRING
    lineS = "+--- SKYLINE (WIND=" + NumS$(wind) + ") "
    ShowInk lineS + STRING$(63 - LEN(lineS), "-") + "+"
    FOR row = 13 TO 0 STEP -1
        lineS = "|"
        wy = row * 24
        FOR col = 0 TO 61
            wx = col * 10 + 10
            ch = " "
            IF trailGrid(col, row) = 2 THEN
                ch = "*" ' on top, so a direct hit shows
            ELSEIF ABS(wx - pX(1)) <= 6 AND ABS(wy - pY(1)) <= 14 THEN
                ch = "1"
            ELSEIF ABS(wx - pX(2)) <= 6 AND ABS(wy - pY(2)) <= 14 THEN
                ch = "2"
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
        ShowInk lineS + "|"
    NEXT row
    ShowInk "+--------------------------------------------------------------+"
END SUB

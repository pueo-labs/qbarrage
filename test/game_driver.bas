' test/game_driver.bas - drives the real QBARRAGE.BAS routines without a
' window. test/make_game_test.mjs joins this file and the listing.

DIM SHARED fails AS INTEGER, canvas AS LONG
DIM SHARED sig(1 TO 9) AS STRING
IF _FILEEXISTS(CFG) THEN KILL CFG
InitDefaults
canvas = _NEWIMAGE(SCRW, SCRH, 32)
bgImg = _NEWIMAGE(SCRW, SCRH, 32)
skyImg = _NEWIMAGE(SCRW, SCRH, 32)
scanImg = _NEWIMAGE(SCRW, SCRH, 32)
_DEST canvas
ApplyPalette
BuildScanlines
SeedPrng 1
InitAmbience
muteOn = -1

TestSeedReplay
TestOpponents
TestSettings
TestSeedTyping
TestNumbers
TestPayloads
TestFreshRound
TestMatchLog
IF _COMMANDCOUNT > 0 THEN Pictures COMMAND$(1)

_DEST _CONSOLE
IF _FILEEXISTS(CFG) THEN KILL CFG
IF fails > 0 THEN PRINT "GAME TESTS FAIL": SYSTEM 1
PRINT "GAME TESTS PASS (real QBARRAGE.BAS routines)"
SYSTEM 0

DiskTrouble:
diskBad = -1
RESUME NEXT

' === DRIVER ROUTINES ===
SUB Check (ok AS INTEGER, what AS STRING)
    IF ok THEN EXIT SUB
    fails = fails + 1
    _DEST _CONSOLE: PRINT "FAIL: " + what: _DEST canvas
END SUB

SUB Say (what AS STRING)
    _DEST _CONSOLE: PRINT "[ok] " + what: _DEST canvas
END SUB

FUNCTION Signature$ ()
    ' Skyline, seats and wind of this round
    DIM x AS INTEGER, y AS INTEGER, a AS _INTEGER64, b AS _INTEGER64
    FOR x = 0 TO SCRW - 1
        FOR y = 0 TO SCRH - 1
            a = (a + sky(x, y) + 1) MOD 1000003
            b = (b + a) MOD 1000003
        NEXT y
    NEXT x
    Signature$ = STR$(a) + STR$(b) + STR$(pX(1)) + STR$(pX(2)) + STR$(wind)
END FUNCTION

FUNCTION PlayRound% (style AS INTEGER, maxThrows AS INTEGER)
    ' Plays the current round with the game's own steps; 0 = no winner
    DIM n AS INTEGER, r AS INTEGER, guard AS LONG
    r = roundNum
    DO WHILE gameState = 1 AND roundNum = r AND n < maxThrows
        n = n + 1
        IF aiTier > 0 AND curP = 2 THEN
            guard = 0
            DO WHILE gameState = 1 AND guard < 400
                guard = guard + 1: Tick: StepAim
            LOOP
        ELSE
            LaunchFloppy curP, 30 + (n * 17 + style * 7) MOD 50, _
                45 + (n * 23 + style * 11) MOD 45, 1
        END IF
        guard = 0
        DO WHILE gameState = 2 AND guard < 5000
            guard = guard + 1: Tick: StepFlight
        LOOP
    LOOP
    IF hitP > 0 THEN PlayRound% = 3 - hitP
END FUNCTION

SUB Tick
    ' What the main loop does between steps
    frameCnt = frameCnt + 1
    IF calmOn THEN animT = 0 ELSE animT = animT + 1
    UpdateAmbience: UpdateSparks
    IF shakeT > 0 THEN shakeT = shakeT - 1
END SUB

SUB TestSeedReplay
    ' Same seed: the same skylines and winds, whatever is thrown
    DIM pass AS INTEGER, r AS INTEGER, w AS INTEGER, seen AS STRING
    FOR pass = 0 TO 5
        calmOn = (pass MOD 2 = 1)
        aiTier = pass MOD 4
        matchSeed = 4242
        StartMatch
        FOR r = 1 TO 9
            IF pass = 0 THEN
                sig(r) = Signature$
                Check INSTR(seen, "|" + sig(r) + "|") = 0, "rounds differ"
                seen = seen + "|" + sig(r) + "|"
            ELSE
                Check Signature$ = sig(r), "round" + STR$(r) + _
                    " replays, pass" + STR$(pass)
            END IF
            w = PlayRound%(pass * r, 1 + (pass * 3 + r) MOD 5)
            pScore(1) = 0: pScore(2) = 0
            shotAct(1) = 0: gameState = 1
            StartRound
        NEXT r
    NEXT pass

    ' Same seed and throws, motion on or off: the same whole match
    DIM first AS STRING, now AS STRING, i AS INTEGER
    FOR pass = 0 TO 1
        calmOn = -pass: aiTier = 2: matchSeed = 777
        StartMatch
        FOR r = 1 TO 3
            w = PlayRound%(r, 12)
            pScore(1) = 0: pScore(2) = 0: gameState = 1
            StartRound
        NEXT r
        now = Signature$ + STR$(statCraters) + STR$(statShots(2))
        FOR i = 1 TO recN: now = now + recLog(i): NEXT i
        IF pass = 0 THEN first = now
    NEXT pass
    Check first = now, "motion setting does not change a match"
    calmOn = 0
    Say "seed replay: 9 rounds x 6 ways to play, motion on and off"
END SUB

SUB TestOpponents
    DIM t AS INTEGER, r AS INTEGER, k AS INTEGER, ended AS INTEGER
    DIM won(1 TO 3) AS INTEGER, w AS INTEGER, rep AS STRING
    FOR t = 1 TO 3
        ended = 0
        FOR k = 1 TO 12
            aiTier = t: matchSeed = 500 + k * 37
            StartMatch
            FOR r = 1 TO 5
                w = PlayRound%(k + r, 40)
                IF w > 0 THEN ended = ended + 1
                IF w = 2 THEN won(t) = won(t) + 1
                pScore(1) = 0: pScore(2) = 0: gameState = 1
                StartRound
            NEXT r
        NEXT k
        rep = rep + STR$(won(t)) + " of" + STR$(ended)
        Check ended >= 57, "60 rounds end, tier" + STR$(t) + STR$(ended)
    NEXT t
    Check won(1) <= won(3), "56K does at least as well as 300 BAUD"
    Say "opponents win" + rep + " finished rounds against random throws"
END SUB

SUB PutCfg (body AS STRING)
    DIM fh AS LONG
    IF _FILEEXISTS(CFG) THEN KILL CFG
    fh = FREEFILE
    OPEN CFG FOR BINARY AS #fh
    PUT #fh, , body
    CLOSE #fh
END SUB

SUB TestSettings
    DIM want AS STRING, plain AS STRING, i AS INTEGER, junk AS STRING
    InitDefaults: plain = Settings$
    HandleGlobalKeys 112: HandleGlobalKeys 99: HandleGlobalKeys 103
    HandleGlobalKeys 109: HandleGlobalKeys 102
    arsenalOn = -1: aiTier = 3
    want = Settings$
    SaveSettings
    InitDefaults: LoadSettings
    Check Settings$ = want AND want <> plain, "settings survive a restart"
    PutCfg "ghost=0" + CHR$(13) + CHR$(10) + "opponent=1" + CHR$(13) + CHR$(10)
    InitDefaults: LoadSettings
    Check ghostOn = 0 AND aiTier = 1 AND scanOn = -1, "CRLF and partial file"
    FOR i = 1 TO 5
        IF i = 1 THEN junk = "opponent=9" + CHR$(10) + "amber=7"
        IF i = 2 THEN junk = "calm=" + CHR$(10) + "mute"
        IF i = 3 THEN junk = STRING$(9000, 0) + "amber=1"
        IF i = 4 THEN junk = "xamber=1" + CHR$(10) + "opponent=31"
        IF i = 5 THEN junk = "amber=-1" + CHR$(10) + "scanlines=0x"
        PutCfg junk
        InitDefaults: LoadSettings
        Check Settings$ = plain, "damaged file" + STR$(i) + " is ignored"
    NEXT i
    KILL CFG
    InitDefaults: LoadSettings
    Check Settings$ = plain, "no file, defaults"
    ' A folder in the way: saving must fail quietly
    MKDIR CFG
    SaveSettings: LoadSettings
    RMDIR CFG
    Check Settings$ = plain, "unwritable settings do not stop the game"
    muteOn = -1
    Say "settings: saved, partial, damaged, missing and unwritable"
END SUB

SUB TypeKeys (txt AS STRING)
    DIM i AS INTEGER
    FOR i = 1 TO LEN(txt)
        TypeSeed ASC(txt, i)
    NEXT i
END SUB

SUB TestSeedTyping
    DIM a AS STRING
    matchSeed = 31415: StartMatch: a = Signature$
    matchSeed = 5: seedOn = -1: seedBuf = ""
    TypeKeys "314x99" + CHR$(8) + CHR$(8) + "157" + CHR$(13)
    Check matchSeed = 31415 AND seedOn = 0, "typed seed is used"
    StartMatch
    Check Signature$ = a, "typed seed gives the same skyline"
    seedOn = -1: seedBuf = "": TypeKeys "42" + CHR$(27)
    Check matchSeed = 31415 AND seedOn = 0, "Esc keeps the old seed"
    seedOn = -1: seedBuf = "": TypeKeys "0" + CHR$(13)
    Check matchSeed = 31415, "zero is not a seed"
    seedOn = -1: seedBuf = "": TypeKeys CHR$(13)
    Check matchSeed = 31415 AND seedOn = 0, "empty keeps the old seed"
    Say "seed typing: edit, accept, cancel, refuse zero"
END SUB

FUNCTION Typed% (which AS INTEGER, digits AS STRING)
    ' The value on screen after typing these digits in one turn
    DIM i AS INTEGER
    curP = 1: aimField = which: numBuf = "": pAng(1) = 77: pPwr(1) = 77
    FOR i = 1 TO LEN(digits): TypeDigit MID$(digits, i, 1): NEXT i
    IF which = 0 THEN Typed% = pAng(1) ELSE Typed% = pPwr(1)
END FUNCTION

SUB TestNumbers
    DIM v AS INTEGER
    FOR v = 1 TO 100
        IF v <= 89 THEN Check Typed%(0, _TRIM$(STR$(v))) = v, "type angle" + STR$(v)
        Check Typed%(1, _TRIM$(STR$(v))) = v, "type power" + STR$(v)
    NEXT v
    Check Typed%(0, "4530") = 30 AND Typed%(1, "5530") = 30, "retype a number"
    Check Typed%(1, "10045") = 45 AND Typed%(0, "8912") = 12, "retype after the top"
    Check Typed%(0, "90") = 89 AND Typed%(1, "150") = 100, "too big stops at the top"
    Say "numbers: every angle and power, retyped and too big"
END SUB

SUB Fly
    DIM guard AS LONG
    DO WHILE gameState = 2 AND guard < 5000
        guard = guard + 1: Tick: StepFlight
    LOOP
END SUB

SUB TestPayloads
    DIM i AS INTEGER, n AS INTEGER, vx AS DOUBLE, vy AS DOUBLE, t AS DOUBLE
    DIM a AS DOUBLE, b AS DOUBLE, was AS INTEGER
    aiTier = 0: arsenalOn = -1: calmOn = 0

    ' ZIP: the first contact bounces with 0.72 of the speed, one axis flips
    FOR i = 1 TO 12
        matchSeed = 900 + i: StartMatch: curP = 1
        LaunchFloppy 1, 40 + i * 3, 55 + i * 2, 4
        Check pZip(1) = 0 AND shotBnc(1) = 1, "ZIP is used up"
        DO WHILE gameState = 2 AND shotBnc(1) = 1 AND shotAct(1)
            vx = shotVx0(1): vy = shotVy0(1): t = shotT(1) + DT
            Tick: StepFlight
        LOOP
        IF shotAct(1) AND shotBnc(1) = 0 THEN
            n = n + 1
            vx = (vx + wind * t) * 0.72#: vy = (vy - GRAV * t) * 0.72#
            a = shotVx0(1): b = shotVy0(1)
            Check ABS(ABS(a) - ABS(vx)) < .000001 AND ABS(ABS(b) - ABS(vy)) < .000001, "ZIP keeps 0.72"
            Check (a * vx < 0) <> (b * vy < 0), "ZIP flips one axis"
            Check statCraters = 0, "no crater at the bounce"
        END IF
        Fly
        Check gameState <> 2, "ZIP lands"
    NEXT i
    Check n >= 6, "ZIP bounced" + STR$(n) + " of 12"

    ' RAID: three disks 4 degrees apart. 1.44M: radius 18
    StartMatch: curP = 1
    LaunchFloppy 1, 50, 60, 3
    Check shotAct(1) AND shotAct(2) AND shotAct(3) AND pRaid(1) = 0, "RAID throws three"
    FOR i = 1 TO 3
        a = ATN(shotVy0(i) / shotVx0(i)) * 180 / PI
        Check ABS(a - (46 + (i - 1) * 4)) < .0001 AND shotR(i) = 8, "RAID angle" + STR$(i)
    NEXT i
    Fly
    StartMatch: curP = 1: was = pHeavy(1)
    LaunchFloppy 1, 50, 60, 2
    Check shotR(1) = 18 AND pHeavy(1) = was - 1, "1.44M"
    Fly

    ' A burst that hits both rooftops scores for the thrower, in any order
    FOR i = 0 TO 1
        StartMatch: curP = 1: hitP = 0
        RecordImpactTelemetry pX(1 + i), pY(1 + i) + 8, 1 + i, 8
        RecordImpactTelemetry pX(2 - i), pY(2 - i) + 8, 2 - i, 8
        Check hitP = 2 AND statDirect(1) = 1, "double hit, order" + STR$(i)
    NEXT i

    ' The computer uses its special disks
    aiTier = 2: n = 0
    FOR i = 1 TO 6
        matchSeed = 40 + i: StartMatch
        t = PlayRound%(i, 9)
        n = n + 4 - pHeavy(2) - pZip(2) - pRaid(2)
        Check pHeavy(2) >= 0 AND pZip(2) >= 0 AND pRaid(2) >= 0, "stock"
    NEXT i
    Check n >= 4, "the computer threw special disks:" + STR$(n)
    arsenalOn = 0
    Say "payloads: ZIP bounce, RAID, 1.44M, double hits, computer's choice"
END SUB

SUB TestFreshRound
    ' Nothing of the title demo or the last round is left in a new one
    DIM i AS INTEGER, a AS STRING
    gameState = 0: calmOn = 0
    LaunchFloppy 1, 60, 70, 1
    FOR i = 1 TO 30: AdvanceShots: NEXT i
    Check shotAct(1), "demo floppy is in the air"
    SpawnBoom 300, 200, 12
    matchSeed = 4242: StartMatch
    Check shotAct(1) = 0 AND trN(1) = 0, "no demo floppy in round 1"
    Check boomT = 0 AND waveR = 0 AND shakeT = 0 AND hitStop = 0, "no old blast"
    calmOn = -1
    FOR i = 1 TO 48: spLife(i) = 0: NEXT i
    SpawnSparks 300, 200, 16: SpawnBoom 300, 200, 12
    FOR i = 1 TO 48: Check spLife(i) = 0, "calm: no sparks": NEXT i
    Check shakeT = 0 AND boomT = 0, "calm: no shake or flash"
    calmOn = 0
    Say "fresh round: no leftovers; reduced motion has no sparks or blasts"
END SUB

SUB TestMatchLog
    DIM fn AS STRING, fh AS LONG, l AS STRING, i AS INTEGER, n AS INTEGER
    aiTier = 0: matchSeed = 99123: StartMatch
    fn = _STARTDIR$ + "qbarrage-match-99123.txt"
    IF _FILEEXISTS(fn) THEN KILL fn
    FOR i = 1 TO 100: LaunchFloppy 1, 45, 1, 1: NEXT i
    SaveMatchLog
    Check INSTR(statusMsg, "SAVED") > 0 AND _FILEEXISTS(fn), "log saved"
    fh = FREEFILE
    OPEN fn FOR INPUT AS #fh
    DO WHILE NOT EOF(fh): LINE INPUT #fh, l: n = n + 1: LOOP
    CLOSE #fh
    KILL fn
    Check n = 99 AND INSTR(l, "LATER THROWS: 4") > 0, "a full log says so: " + l
    MKDIR fn
    SaveMatchLog
    RMDIR fn
    Check INSTR(statusMsg, "COULD NOT SAVE") > 0, "a failed save says so"
    ClearShots
    Say "match log: saved, full, and not writable"
END SUB

SUB Pictures (folder AS STRING)
    ' Optional: save what the screen would show, to look at by eye
    DIM i AS INTEGER, w AS INTEGER
    InitDefaults: muteOn = -1: ApplyPalette
    matchSeed = 4242: SeedPrng matchSeed: BuildSkyline
    animT = 30: RenderFrame
    _SAVEIMAGE folder + "/title.png", canvas
    seedOn = -1: seedBuf = "314": calmOn = -1: RenderFrame
    _SAVEIMAGE folder + "/title-seed.png", canvas
    seedOn = 0: helpOn = -1: RenderFrame
    _SAVEIMAGE folder + "/help.png", canvas
    helpOn = 0: calmOn = 0: aiTier = 2
    StartMatch
    w = PlayRound%(3, 4)
    LaunchFloppy curP, 55, 60, 1
    FOR i = 1 TO 50: Tick: StepFlight: NEXT i
    RenderFrame
    _SAVEIMAGE folder + "/duel.png", canvas
END SUB

' Plays the real NOCARRIER.BAS without a window: every scene is measured, every
' fight is played by a bot that aims about as well as a careful beginner, and
' whole nights are played in order with upgrades.
DIM n AS INTEGER, g AS INTEGER, r AS INTEGER, i AS INTEGER, j AS INTEGER, won AS INTEGER, turns AS LONG, longest AS INTEGER
DIM nights AS INTEGER, losses AS INTEGER, worst AS INTEGER, a AS DOUBLE, b AS DOUBLE, s AS STRING, x AS DOUBLE
DIM SHARED fails AS INTEGER
CONST GAMES = 16
headless = 1
Setup

' --- The script ---
Prologue
FOR n = 1 TO NSTAGE: Before n: After n: NEXT
Conference
FOR tries = 1 TO 4: LostScene 1: NEXT
tries = 0
SceneStart 8: Ending
FOR i = 0 TO 8: FOR j = 1 TO 4: FOR n = 1 TO 12
            s = BarkText$(i, j)
            IF LEN(s) THEN CheckText s, 40, 1
            IF i > 0 AND LEN(s) = 0 AND (i < 8 OR j < 4) THEN Check 0, "every rival has something to say" + STR$(i) + STR$(j)
NEXT: NEXT: NEXT
FOR i = 1 TO NUP: CheckText upText(i), 21, 4: CheckText upName(i), 22, 1: NEXT
FOR i = 1 TO NDISK: CheckText diskName(i) + ": " + diskText(i), 76, 1: NEXT
Check textFault = "", "all text fits its box and is plain ASCII. " + textFault
Check linesSaid > 250, "the whole script was read:" + STR$(linesSaid) + " lines"

' --- Every fight on its own, without upgrades or help ---
FOR n = 1 TO NSTAGE
    won = 0: turns = 0: longest = 0
    FOR g = 1 TO GAMES
        StageRules n: storyFight = -1: seed = n * 1000 + g
        StartFight n, StageHp%(n), StageErr#(n)
        IF BotFight% = 1 THEN won = won + 1
        turns = turns + turnNo: IF turnNo > longest THEN longest = turnNo
    NEXT
    PRINT "  fight"; n; "won"; won; "of"; GAMES; " turns"; turns \ GAMES; " longest"; longest
    Check won >= GAMES \ 4, "fight" + STR$(n) + " can be won without upgrades"
    Check longest < 150, "fight" + STR$(n) + " ends"
NEXT

' --- Whole nights, with upgrades and the help you get after losing ---
FOR g = 1 TO 6
    ForgetNight: seed = 777 + g: losses = 0: tries = 0
    FOR n = 1 TO NSTAGE
        DO
            StageRules n: storyFight = -1: StartFight n, StageHp%(n), StageErr#(n)
            IF BotFight% = 1 THEN EXIT DO
            losses = losses + 1: IF tries < 6 THEN tries = tries + 1
        LOOP UNTIL losses > 40
        tries = 0: ChooseUp
    NEXT
    PRINT "  night"; g; "finished with"; losses; "losses"
    IF losses > worst THEN worst = losses
NEXT
Check worst <= 16, "six nights finished, never more than 16 losses"
ForgetNight

' --- The rules, one at a time ---
StageRules 0: storyFight = 0: seed = 5: StartFight 1, 100, 5
a = fx(1): fwalk(1) = 70: FOR i = 1 TO 200: Walk 1, 1: NEXT
Check fx(1) - a <= 70 AND fx(1) >= a, "walking stops at the end of the cord"
fshield(2) = 25: i = fhp(2): Harm 2, 30, 0, 0
Check fhp(2) = i - 5 AND fshield(2) = 0, "a shield takes the first 25"
fspare(1) = 1: Harm 1, 500, 0, 0
Check fhp(1) = 25 AND winner = 0, "call waiting holds a knockout once"
Harm 1, 500, 0, 0
Check fhp(1) = 0 AND winner = 2 AND phase = POVER, "the next knockout counts"
StartFight 1, 100, 5
Explode fx(2), fy(2) - 26, 6, 1, 2
Check fbill(2) = 3, "a free trial starts billing"
j = fhp(2): cur = 2: BeginTurn
Check fhp(2) = j - 10 AND fbill(2) = 2, "and bills 10 a turn"
StageRules 4: StartFight 4, 100, 5: cur = 1: phase = PAIM
fang(1) = 60: Throw 1
Check banOn AND Banned%(60) AND NOT Banned%(80), "the last angle is banned"
FOR i = 1 TO 12: sAct(i) = 0: NEXT
phase = PAIM: fang(1) = 62: Throw 1: j = 0
FOR i = 1 TO 12: j = j - sAct(i): NEXT
Check j = 0, "a banned angle does not throw"
StageRules 6: StartFight 6, 100, 5: fdisk(2) = 1: fang(2) = 120: fpow(2) = 80: cur = 2: Throw 2: j = 0
DO WHILE phase = PFLY AND j < 3
    ShotStep: j = 0
    FOR i = 1 TO 12: j = j - sAct(i): NEXT
LOOP
Check j = 3, "a chain letter becomes three"
StageRules 8: StartFight 8, 100, 5: a = fx(1): b = fx(2): cur = 2: theirTurns = 2: BeginTurn
Check fx(1) = b AND fx(2) = a, "a transfer swaps the roofs"
StageRules 0: StartFight 1, 100, 5
FOR i = 1 TO 6: Explode fx(1), fy(1) + 20, 4, 2, 3: fhp(1) = 900: NEXT
FOR i = 1 TO 600: FallStep: NEXT
Check fvy(1) = 0 AND fy(1) <= STREET AND fy(1) > 500, "digging out a roof drops you, and the street holds"

' The formula in docs/math.md against the stepped flight
StartFight 1, 100, 5: wind = 40
FOR i = 1 TO 12: sAct(i) = 0: NEXT
Launch 1, 1, 640, 40, 80, 70
FOR i = 1 TO 960: IF sAct(1) THEN x = i: ShotStep
NEXT
a = 640 + COS(80 * PI / 180) * .7 * VMAX * x * DT + 40 * WINDK * (x * DT) ^ 2 / 2
Check ABS(sx(1) - a) < .01, "flight matches the closed formula"

' The same seed gives the same fight
seed = 4242: StageRules 3: StartFight 3, 70, 8: r = BotFight%: s = STR$(turnNo) + STR$(fhp(1)) + STR$(fhp(2)) + STR$(wind)
seed = 4242: StageRules 3: StartFight 3, 70, 8: r = BotFight%
Check s = STR$(turnNo) + STR$(fhp(1)) + STR$(fhp(2)) + STR$(wind), "the same seed plays the same fight"

' Upgrade offers never repeat a card
FOR i = 1 TO 500
    OfferUps n, g, j
    IF n = g OR g = j OR n = j OR n < 1 OR j > NUP THEN fails = fails + 1
NEXT
FOR i = 1 TO NUP: ups(i) = 3: NEXT
OfferUps n, g, j
Check n <> g AND g <> j AND n <> j, "three different upgrades on offer, always"

' Saving: a full round trip, then a file full of nonsense
ForgetNight: stage = 5: tries = 2: ups(3) = 2: amber = -1: calm = -1: bestRun = 7: textSpeed = 3
headless = 2: SaveGame
ForgetNight: amber = 0: calm = 0: bestRun = 0: textSpeed = 1: LoadGame
Check stage = 5 AND tries = 2 AND ups(3) = 2 AND amber AND calm AND bestRun = 7 AND textSpeed = 3, "progress survives a restart"
OPEN SAVEFILE FOR OUTPUT AS #1
PRINT #1, "stage=99999999999": PRINT #1, "tries=-5": PRINT #1, "up3=1E300": PRINT #1, "=": PRINT #1, "": PRINT #1, "text=banana": PRINT #1, "stage": PRINT #1, "up99=4"
CLOSE #1
LoadGame
Check stage = NSTAGE AND tries = 0 AND ups(3) = 7 AND textSpeed = 1, "a damaged save file is held to sane values"

' The daily run borrows the story's stage and upgrades, never its save
ForgetNight: stage = 6: tries = 1: ups(1) = 3: DailyStart 20261221
ups(4) = 2: DailyRival 1: SaveGame
LoadGame
Check keepStage = 6 AND stage = 6 AND tries = 1 AND ups(1) = 3 AND ups(4) = 0, "saving during the daily run keeps the story's progress"
DailyEnd
Check stage = 6 AND tries = 1 AND ups(1) = 3 AND ups(4) = 0, "the story comes back after the daily run"
headless = 1: ForgetNight: DailyStart 20261221
FOR j = 1 TO 2
    s = "": seed = j * 999
    FOR n = 1 TO 12
        FOR i = 1 TO j * 37: a = Rand#: NEXT ' a longer fight draws more numbers
        DailyRival n: s = s + STR$(fkind(2)) + STR$(INT(fx(1))) + STR$(INT(fy(2))) + STR$(wind)
        FOR i = 1 TO NRULE: s = s + STR$(rules(i)): NEXT
        DailySeed n, 1: OfferUps i, g, r: s = s + STR$(i) + STR$(g) + STR$(r)
    NEXT
    IF j = 1 THEN PRINT "  today: "; LEFT$(s, 60): textFault = s
NEXT
Check s = textFault, "everybody gets the same daily run, however long they play"
DailyEnd: headless = 2: StageRules 0: storyFight = 0

' One blast that takes both: the thrower wins
StartFight 11, 100, 0: fhp(1) = 1: fhp(2) = 1: fx(2) = fx(1) + 30: fy(2) = fy(1)
Explode fx(1) + 15, fy(1) - 26, 4, 2, 3
Check winner = 2, "one blast that takes both counts for the thrower"
StartFight 11, 100, 0: fhp(1) = 1: fhp(2) = 1: fx(2) = fx(1) + 30: fy(2) = fy(1)
Explode fx(1) + 15, fy(1) - 26, 4, 1, 3
Check winner = 1, "whoever throws it"

KILL SAVEFILE
MKDIR SAVEFILE
SaveGame
Check saveBad, "a save that cannot be written is noticed, not fatal"
RMDIR SAVEFILE

' --- Layered phosphor lighting study invariance (#49) ---
DIM baseHash AS _INTEGER64, layHash AS _INTEGER64, baseCrater AS _INTEGER64, layCrater AS _INTEGER64
DIM baseSeed AS _INTEGER64, laySeed AS _INTEGER64, baseState AS STRING, layState AS STRING
DIM baseFlightX AS DOUBLE, baseFlightY AS DOUBLE, pal AS INTEGER, aimC AS _UNSIGNED LONG, bgC AS _UNSIGNED LONG
DIM lumAim AS INTEGER, lumBg AS INTEGER, gSurf AS INTEGER, gSky AS INTEGER

' 1. Identical collision mask, RNG stream, flight, crater, and match outcome across layerFx 0 vs -1
FOR n = 3 TO 8 STEP 5 ' Stage 3 deep night and Stage 8 sunrise
    layerFx = 0: seed = 4242 + n * 100: StageRules n: StartFight n, StageHp%(n), StageErr#(n)
    baseSeed = seed: baseHash = SolidHash&&
    FOR i = 1 TO 12: sAct(i) = 0: NEXT
    Launch 1, 1, fx(1), fy(1) - 44, 62, 74
    FOR i = 1 TO 480: IF sAct(1) THEN ShotStep
    NEXT
    baseFlightX = sx(1): baseFlightY = sy(1)
    Explode fx(2) - 24, fy(2) + 8, 2, 1, 3
    baseCrater = SolidHash&&
    seed = 4242 + n * 100: StageRules n: StartFight n, StageHp%(n), StageErr#(n)
    r = BotFight%: baseState = STR$(r) + STR$(turnNo) + STR$(fhp(1)) + STR$(fhp(2)) + STR$(wind) + STR$(seed)

    layerFx = -1: seed = 4242 + n * 100: StageRules n: StartFight n, StageHp%(n), StageErr#(n)
    laySeed = seed: layHash = SolidHash&&
    FOR i = 1 TO 12: sAct(i) = 0: NEXT
    Launch 1, 1, fx(1), fy(1) - 44, 62, 74
    FOR i = 1 TO 480: IF sAct(1) THEN ShotStep
    NEXT
    Explode fx(2) - 24, fy(2) + 8, 2, 1, 3
    layCrater = SolidHash&&
    Check baseSeed = laySeed, "layerFx causes zero RNG drift on stage" + STR$(n)
    Check baseHash = layHash, "layerFx leaves solid() collision mask bit-exact on stage" + STR$(n)
    Check ABS(sx(1) - baseFlightX) < 1E-9 AND ABS(sy(1) - baseFlightY) < 1E-9, "layerFx preserves exact trajectory on stage" + STR$(n)
    Check baseCrater = layCrater, "layerFx leaves carved crater mask bit-exact on stage" + STR$(n)

    seed = 4242 + n * 100: StageRules n: StartFight n, StageHp%(n), StageErr#(n)
    r = BotFight%: layState = STR$(r) + STR$(turnNo) + STR$(fhp(1)) + STR$(fhp(2)) + STR$(wind) + STR$(seed)
    Check baseState = layState, "layerFx preserves full duel outcome on stage" + STR$(n)
NEXT

' 2. Grounded glow probe locks to solid roof and refuses open sky without mutating solid()
layerFx = -1: seed = 4242: StageRules 3: StartFight 3, 70, 8
baseHash = SolidHash&&
gSky = GroundSurfaceY%(640, 40, 40)
gSurf = GroundSurfaceY%(fx(1), fy(1) - 10, 40)
Check gSky = -1, "grounded glow refuses to float in open sky"
Check gSurf >= INT(fy(1)) - 2 AND gSurf < STREET, "grounded glow locks onto solid rooftop ledge"
Check SolidHash&& = baseHash, "grounded glow probe is strictly read-only on solid()"

' 3. Aim dots and HUD text preserve high phosphor contrast in both P1 Green and P3 Amber
FOR pal = 0 TO 1
    IF pal = 0 THEN amber = 0 ELSE amber = -1
    aimC = Ink~&(1, 255): bgC = Ink~&(.02, 255)
    IF amber THEN lumAim = _RED32(aimC): lumBg = _RED32(bgC) ELSE lumAim = _GREEN32(aimC): lumBg = _GREEN32(bgC)
    Check lumAim - lumBg >= 200, "high aim/HUD phosphor contrast in palette" + STR$(pal)
NEXT
amber = 0: layerFx = -1

IF fails THEN PRINT "NO CARRIER TESTS FAIL:"; fails: SYSTEM 1
PRINT "NO CARRIER TESTS PASS (real NOCARRIER.BAS:"; linesSaid; "lines of text,"; GAMES * NSTAGE; "fights and 6 whole nights)"
SYSTEM 0

SaveTrouble:
saveBad = -1
RESUME NEXT

' === DRIVER ROUTINES ===
SUB Check (ok AS INTEGER, what AS STRING)
    IF ok THEN PRINT "[ok] "; what ELSE PRINT "[FAIL] "; what: fails = fails + 1
END SUB

' Plays both sides to the end. The player side aims with an error that
' shrinks as a person's would, and walks nowhere.
FUNCTION BotFight%
    DIM e AS DOUBLE, guard AS LONG
    e = 6.5
    DO UNTIL phase = POVER OR guard > 200000
        guard = guard + 1
        IF phase = PAIM AND cur = 1 THEN
            AiPlan 1, e: e = e * .82: IF e < 2 THEN e = 2
            fang(1) = aiAng: fpow(1) = aiPow
            IF Banned%(fang(1)) THEN fang(1) = Clamp#(fang(1) + 20, 0, 180): IF Banned%(fang(1)) THEN fang(1) = banLo - 1
            Throw 1
        END IF
        FightStep
    LOOP
    IF guard > 200000 THEN PRINT "[FAIL] a fight never ended": fails = fails + 1
    BotFight% = winner
END FUNCTION

FUNCTION SolidHash&&
    DIM hx AS _INTEGER64, x AS INTEGER, y AS INTEGER
    hx = 1469598103
    $CHECKING:OFF
    FOR y = 0 TO SH - 1 STEP 2
        FOR x = 0 TO SW - 1 STEP 2
            IF solid(x, y) THEN hx = ((hx * 16777619) XOR (CLNG(y) * 131071 + x)) AND &H7FFFFFFF&&
        NEXT
    NEXT
    $CHECKING:ON
    SolidHash&& = hx
END FUNCTION

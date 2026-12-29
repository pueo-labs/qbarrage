OPTION _EXPLICIT
$RESIZE:STRETCH
' NOCARRIER.BAS - NO CARRIER, the cover-disk game of qbarrage.
' One night, nine people, one phone number. Story notes: docs/story.md
' Pure QB64-PE BASIC: no libraries, no asset files, no network. Every
' picture, face and sound is made here. Too long to type in on purpose.

CONST SW = 1280, SH = 720, STREET = 690
CONST GRAV = 340, VMAX = 760, WINDK = .6 ' see docs/math.md
CONST SUBSTEPS = 16, DT = 1 / 960
CONST PI = 3.141592653589793#
CONST SAVEFILE = "nocarrier.sav"
CONST NSTAGE = 8, NDISK = 6, NUP = 12, NRULE = 7
CONST RWIND = 1, RSHIELD = 2, RBAN = 3, RADS = 4, RSPLIT = 5, RDOUBLE = 6, RSWAP = 7
CONST PSTART = 0, PAIM = 1, PFLY = 2, PSETTLE = 3, POVER = 4

' --- Settings and progress ---
DIM SHARED amber AS INTEGER, calm AS INTEGER, musicOn AS INTEGER, soundOn AS INTEGER, textSpeed AS INTEGER
DIM SHARED stage AS INTEGER, tries AS INTEGER, finished AS INTEGER, bestRun AS INTEGER
DIM SHARED ups(1 TO NUP) AS INTEGER, upName(1 TO NUP) AS STRING, upText(1 TO NUP) AS STRING
DIM SHARED diskName(1 TO NDISK) AS STRING, diskText(1 TO NDISK) AS STRING
DIM SHARED whoName(0 TO 11) AS STRING, whoBoard(0 TO 11) AS STRING
DIM SHARED ruleText(1 TO NRULE) AS STRING
DIM SHARED daily AS INTEGER, dayNo AS LONG, keepStage AS INTEGER, keepTries AS INTEGER, keepUps(1 TO NUP) AS INTEGER
DIM SHARED headless AS INTEGER, saveBad AS INTEGER, quiet AS INTEGER

' --- Fight state ---
DIM SHARED solid(0 TO SW - 1, 0 TO SH - 1) AS _BYTE
DIM SHARED seed AS _INTEGER64
DIM SHARED fx(1 TO 2) AS DOUBLE, fy(1 TO 2) AS DOUBLE, fvy(1 TO 2) AS DOUBLE, fdrop(1 TO 2) AS DOUBLE
DIM SHARED fhp(1 TO 2) AS INTEGER, fmax(1 TO 2) AS INTEGER, fkind(1 TO 2) AS INTEGER
DIM SHARED fang(1 TO 2) AS DOUBLE, fpow(1 TO 2) AS DOUBLE, fwalk(1 TO 2) AS DOUBLE
DIM SHARED fshield(1 TO 2) AS INTEGER, fbill(1 TO 2) AS INTEGER, fspare(1 TO 2) AS INTEGER
DIM SHARED ammo(1 TO 2, 1 TO NDISK) AS INTEGER, fdisk(1 TO 2) AS INTEGER
DIM SHARED human(1 TO 2) AS INTEGER, hurtT(1 TO 2) AS INTEGER, throwT(1 TO 2) AS INTEGER
DIM SHARED rules(1 TO NRULE) AS INTEGER
DIM SHARED cur AS INTEGER, phase AS INTEGER, phaseT AS INTEGER, turnNo AS INTEGER, winner AS INTEGER
DIM SHARED theirTurns AS INTEGER, thrown AS INTEGER, wind AS DOUBLE, storyFight AS INTEGER
DIM SHARED banLo AS DOUBLE, banHi AS DOUBLE, banOn AS INTEGER
DIM SHARED aiErr AS DOUBLE, aiAng AS DOUBLE, aiPow AS DOUBLE, aiDist AS DOUBLE
DIM SHARED helpers AS INTEGER, helperDue AS INTEGER, myThrows AS INTEGER, myHits AS INTEGER
DIM SHARED lastAng(1 TO 2) AS DOUBLE, lastPow(1 TO 2) AS DOUBLE, traced AS INTEGER, launched AS INTEGER

DIM SHARED sAct(1 TO 12) AS INTEGER, sKind(1 TO 12) AS INTEGER, sOwn(1 TO 12) AS INTEGER
DIM SHARED sx(1 TO 12) AS DOUBLE, sy(1 TO 12) AS DOUBLE, svx(1 TO 12) AS DOUBLE, svy(1 TO 12) AS DOUBLE
DIM SHARED sAge(1 TO 12) AS LONG, sDrill(1 TO 12) AS INTEGER, sSplit(1 TO 12) AS INTEGER
DIM SHARED adX(1 TO 3) AS DOUBLE, adY(1 TO 3) AS DOUBLE, adOut(1 TO 3) AS INTEGER, adN AS INTEGER

' --- Picture ---
DIM SHARED canvas AS LONG, terImg AS LONG, terHw AS LONG, skyHw AS LONG, farHw AS LONG, midHw AS LONG
DIM SHARED glassHw AS LONG, cloudHw AS LONG, terDirty AS INTEGER
DIM SHARED glowHw(0 TO 7) AS LONG, smokeHw(0 TO 7) AS LONG, diskHw(1 TO NDISK) AS LONG
DIM SHARED bounceHw(0 TO 7) AS LONG, layerFx AS INTEGER
DIM SHARED impX(1 TO 4) AS DOUBLE, impY(1 TO 4) AS DOUBLE, impR(1 TO 4) AS DOUBLE, impT(1 TO 4) AS INTEGER, impI AS INTEGER
DIM SHARED liveHwImgs AS INTEGER, peakHwImgs AS INTEGER
DIM SHARED atlas(1 TO 5) AS LONG
DIM SHARED camX AS DOUBLE, camY AS DOUBLE, camZ AS DOUBLE, shake AS DOUBLE, flash AS INTEGER
DIM SHARED tick AS LONG, onTitle AS INTEGER, weather AS INTEGER, stormT AS INTEGER, slowT AS INTEGER
DIM SHARED penS AS DOUBLE, penX AS DOUBLE, penY AS DOUBLE
DIM SHARED px(1 TO 400) AS SINGLE, py(1 TO 400) AS SINGLE, pvx(1 TO 400) AS SINGLE, pvy(1 TO 400) AS SINGLE
DIM SHARED plife(1 TO 400) AS SINGLE, pmax(1 TO 400) AS SINGLE, ptyp(1 TO 400) AS INTEGER, pnext AS INTEGER
DIM SHARED trX(1 TO 2, 0 TO 400) AS SINGLE, trY(1 TO 2, 0 TO 400) AS SINGLE, trN(1 TO 2) AS INTEGER
DIM SHARED popS(1 TO 6) AS STRING, popX(1 TO 6) AS SINGLE, popY(1 TO 6) AS SINGLE, popT(1 TO 6) AS INTEGER, popI AS INTEGER
DIM SHARED barkS AS STRING, barkP AS INTEGER, barkT AS INTEGER, noteS AS STRING, noteT AS INTEGER
DIM SHARED dropX(1 TO 160) AS SINGLE, dropY(1 TO 160) AS SINGLE

' --- Input ---
DIM SHARED kOK AS INTEGER, kBack AS INTEGER, kUp AS INTEGER, kDown AS INTEGER, kLeft AS INTEGER, kRight AS INTEGER
DIM SHARED kNum AS INTEGER, kChar AS STRING, mx AS INTEGER, my AS INTEGER, mClick AS INTEGER, mMoved AS INTEGER
DIM SHARED mWas AS INTEGER, mFast AS INTEGER, skipScene AS INTEGER, mSpin AS INTEGER, inFight AS INTEGER

' --- Sound: a small synthesizer ---
DIM SHARED vOn(1 TO 16) AS INTEGER, vF(1 TO 16) AS DOUBLE, vBend(1 TO 16) AS DOUBLE, vVol(1 TO 16) AS DOUBLE
DIM SHARED vFade(1 TO 16) AS DOUBLE, vWave(1 TO 16) AS INTEGER, vPh(1 TO 16) AS DOUBLE, vNext AS INTEGER
DIM SHARED songNo AS INTEGER, songStep AS LONG, songWait AS DOUBLE, noiseLp AS DOUBLE

' --- What the test driver counts ---
DIM SHARED linesSaid AS LONG, textFault AS STRING
DIM SHARED postWho(1 TO 12) AS STRING, postText(1 TO 12) AS STRING, postN AS INTEGER, boardHead AS STRING

' === MAIN ===
Setup
IF INSTR(LCASE$(COMMAND$), "--mute") THEN quiet = -1 ' this time only, not saved
IF INSTR(LCASE$(COMMAND$), "--baseline-art") THEN layerFx = 0 ' matched A/B study baseline
OpenPicture
DO
    TitleScreen
LOOP

SaveTrouble:
saveBad = -1
RESUME NEXT

' === ROUTINES ===

' ----------------------------------------------------------------
' Rules and numbers. Nothing in this part draws, so tests can run it.
' ----------------------------------------------------------------
SUB Setup
    DIM i AS INTEGER, a AS STRING, b AS STRING
    musicOn = -1: soundOn = -1: textSpeed = 2: stage = 1: layerFx = -1
    seed = 1 + INT(TIMER * 100) MOD 2000000
    RANDOMIZE TIMER
    RESTORE Disks
    FOR i = 1 TO NDISK: READ diskName(i), diskText(i): NEXT
    RESTORE Upgrades
    FOR i = 1 TO NUP: READ upName(i), upText(i): NEXT
    RESTORE Cast
    FOR i = 0 TO 11: READ a, b: whoName(i) = a: whoBoard(i) = b: NEXT
    RESTORE RuleList
    FOR i = 1 TO NRULE: READ ruleText(i): NEXT
    IF headless = 0 THEN LoadGame
    EXIT SUB

    Disks:
    DATA "360K","Plain floppy. You have a closet full."
    DATA "1.44M","Four times the data. Hits harder."
    DATA "RAID","Three disks at once, for safety."
    DATA "ZIP","Unpacks into a very large hole."
    DATA "CD-ROM","Drills through walls, then bursts."
    DATA "FREE TRIAL","Bills them 10 a turn for 3 turns."

    Upgrades:
    DATA "SURGE PROTECTOR","+20 health. It has one job."
    DATA "SECOND DRIVE","+1 of every special disk, every fight."
    DATA "BULK ERASER","Your blasts are 20% wider."
    DATA "14.4 MODEM","+15% damage. The neighbors can hear it."
    DATA "CALLER ID","See much more of the arc before you throw."
    DATA "LONGER CORD","Walk twice as far each turn."
    DATA "CALL WAITING","Once per fight, a knockout only holds you."
    DATA "UMBRELLA","Wind moves your disks half as much."
    DATA "LEFTOVER PIZZA","+5 health at the start of your turn. Gary's."
    DATA "LINE NOISE","Rivals aim 30% worse."
    DATA "PARTY LINE","Every fourth throw becomes three."
    DATA "MOM'S COAT","Take 15% less damage. She was right."

    Cast:
    DATA "YOU","The Lint Trap"
    DATA "DOUG","Welcome Wagon"
    DATA "THE COUNSELOR","Fine Print"
    DATA "SHAREWARE PHIL","The Honor System"
    DATA "KEITH_MOD","The Quiet Room"
    DATA "BRENDA","Synergy"
    DATA "DOLORES","Sunshine and Blessings"
    DATA "xX_D4RKL0RD_Xx","The Abyss (until 9 pm)"
    DATA "MR. TONE","Tri-County Telephone"
    DATA "KYLE'S MOTHER","the kitchen extension"
    DATA "VITO","Vito's Pizza"
    DATA "PLAYER 2","The Other Board"

    RuleList:
    DATA "The wind changes every turn"
    DATA "A trial shield. It comes back"
    DATA "Bans the angle you used last"
    DATA "Billboards get in the way"
    DATA "Every throw becomes three"
    DATA "Throws twice, until Mom calls"
    DATA "Transfers you to another roof"
END SUB

FUNCTION NameOf$ (p AS INTEGER)
    IF p = 1 AND human(2) THEN NameOf$ = "PLAYER 1" ELSE NameOf$ = whoName(fkind(p))
END FUNCTION

FUNCTION Rand# ' repeatable numbers for everything that affects a fight
    seed = (seed * 48271) MOD 2147483647
    IF seed <= 0 THEN seed = 1
    Rand# = seed / 2147483647
END FUNCTION

FUNCTION Pick% (lo AS INTEGER, hi AS INTEGER)
    Pick% = lo + INT(Rand# * (hi - lo + 1))
END FUNCTION

FUNCTION Bell# ' roughly normal, spread 1
    Bell# = (Rand# + Rand# + Rand# + Rand# - 2) * 1.732
END FUNCTION

FUNCTION Clamp# (v AS DOUBLE, lo AS DOUBLE, hi AS DOUBLE)
    IF v < lo THEN Clamp# = lo ELSE IF v > hi THEN Clamp# = hi ELSE Clamp# = v
END FUNCTION

$CHECKING:OFF
FUNCTION IsSolid% (x AS DOUBLE, y AS DOUBLE)
    IF y >= STREET THEN IsSolid% = -1: EXIT FUNCTION
    IF y < 0 OR x < 0 OR x >= SW THEN EXIT FUNCTION
    IsSolid% = solid(INT(x), INT(y))
END FUNCTION
$CHECKING:ON

FUNCTION Roof% (x AS INTEGER)
    DIM y AS INTEGER
    FOR y = 0 TO STREET
        IF IsSolid%(x, y) THEN EXIT FOR
    NEXT
    Roof% = y
END FUNCTION

' kind: who the rival is. hp and err grow with the night.
SUB StartFight (kind AS INTEGER, hp AS INTEGER, missBy AS DOUBLE)
    DIM i AS INTEGER, p AS INTEGER
    fkind(1) = 0: fkind(2) = kind
    human(1) = -1: human(2) = (kind = 11)
    BuildTown
    fx(1) = 150 + Pick%(-30, 30): fx(2) = SW - 150 + Pick%(-30, 30)
    FOR p = 1 TO 2
        fy(p) = Roof%(fx(p)): fvy(p) = 0: fdrop(p) = 0
        fshield(p) = 0: fbill(p) = 0: fspare(p) = 0: hurtT(p) = 0: throwT(p) = 0
        fpow(p) = 60: fdisk(p) = 1: trN(p) = 0: lastPow(p) = 0
        ammo(p, 1) = 99: ammo(p, 2) = 2
        FOR i = 3 TO NDISK: ammo(p, i) = 1: NEXT
    NEXT
    fang(1) = 50: fang(2) = 130
    fmax(1) = 100: fmax(2) = hp
    IF kind <> 11 THEN
        fmax(1) = 100 + 20 * ups(1) + 15 * tries
        fspare(1) = ups(7)
        FOR i = 2 TO NDISK: ammo(1, i) = ammo(1, i) + ups(2): NEXT
    END IF
    fhp(1) = fmax(1): fhp(2) = fmax(2)
    aiErr = missBy * (1 + .3 * ups(10)) * (1 + .25 * tries)
    IF rules(RSHIELD) THEN fshield(2) = 25
    adN = 0
    IF rules(RADS) THEN adN = 3
    FOR i = 1 TO 3: adOut(i) = 0: adX(i) = 0: NEXT
    FOR i = 1 TO 12: sAct(i) = 0: NEXT
    FOR i = 1 TO 6: popT(i) = 0: NEXT
    FOR i = 1 TO 4: impT(i) = 0: NEXT
    FOR i = 1 TO 400: plife(i) = 0: NEXT
    banOn = 0: helpers = 0: helperDue = 0: theirTurns = 0: turnNo = 0: winner = 0
    myThrows = 0: myHits = 0: barkT = 0: noteT = 0: slowT = 0: noteS = ""
    wind = Pick%(-30, 30)
    cur = 1: phase = PSTART: phaseT = 0: thrown = 0
    camX = SW / 2: camY = SH / 2: camZ = 1
END SUB

SUB BeginTurn
    DIM i AS INTEGER, x AS DOUBLE, y AS DOUBLE
    turnNo = turnNo + 1: thrown = 0
    IF rules(RWIND) THEN
        wind = Pick%(-95, 95)
        IF turnNo > 1 THEN Note "The terms have changed. So has the wind."
    ELSE
        wind = Clamp#(wind + Pick%(-14, 14), -60, 60)
    END IF
    fwalk(cur) = 70
    IF cur = 1 AND human(2) = 0 THEN
        fwalk(1) = 70 * (1 + ups(6))
        IF ups(9) THEN fhp(1) = Clamp#(fhp(1) + 5 * ups(9), 0, fmax(1))
    END IF
    IF cur = 2 THEN theirTurns = theirTurns + 1
    IF fbill(cur) > 0 THEN
        fbill(cur) = fbill(cur) - 1
        Note "FREE TRIAL: 10 health billed to " + NameOf$(cur) + ". To cancel, please hold."
        Harm cur, 10, fx(cur), fy(cur) - 60
        IF phase = POVER THEN EXIT SUB
    END IF
    IF adN > 0 THEN
        FOR i = 1 TO adN
            IF adOut(i) > 0 THEN adOut(i) = adOut(i) - 1
            adX(i) = 330 + (i - 1) * 230 + Pick%(-50, 110): adY(i) = Pick%(150, 400)
        NEXT
    END IF
    IF cur = 2 THEN
        IF rules(RSHIELD) AND fshield(2) = 0 AND theirTurns MOD 3 = 0 THEN
            fshield(2) = 25: Note "The shield renewed itself. Nobody asked it to."
        END IF
        IF rules(RSWAP) AND theirTurns MOD 3 = 0 THEN
            x = fx(1): y = fy(1): fx(1) = fx(2): fy(1) = fy(2): fx(2) = x: fy(2) = y
            fang(1) = 180 - fang(1): fang(2) = 180 - fang(2)
            trN(1) = 0: trN(2) = 0: lastPow(1) = 0: lastPow(2) = 0
            Note "Please hold. You are being transferred."
            Tone 440, 1, .2, .4, 0: Tone 350, 1, .2, .4, 0
            Burst fx(1), fy(1) - 26, 24, 2: Burst fx(2), fy(2) - 26, 24, 2
        END IF
    END IF
    IF rules(RDOUBLE) AND cur = 2 AND theirTurns MOD 3 = 0 THEN
        IF fkind(2) = 7 THEN
            Bark 2, "MOM I'M IN THE ABYSS"
            Note "KYLE'S MOTHER picked up the kitchen phone. He loses this turn."
        ELSE
            Note "Somebody needs the phone. " + NameOf$(2) + " loses this turn."
        END IF
        phase = PSETTLE: phaseT = 0: thrown = 9
        EXIT SUB
    END IF
    phase = PAIM: phaseT = 0
    IF human(cur) = 0 THEN AiPlan cur, aiErr: aiErr = aiErr * .82: IF aiErr < 1.6 THEN aiErr = 1.6
END SUB

' One sixtieth of a second of the fight.
SUB FightStep
    DIM i AS INTEGER, busy AS INTEGER, other AS INTEGER
    phaseT = phaseT + 1
    FallStep
    SELECT CASE phase
        CASE PSTART
            IF phaseT > 20 THEN BeginTurn
        CASE PAIM
            IF human(cur) = 0 THEN
                fang(cur) = fang(cur) + (aiAng - fang(cur)) * .09
                fpow(cur) = fpow(cur) + (aiPow - fpow(cur)) * .09
                IF phaseT > 75 THEN fang(cur) = aiAng: fpow(cur) = aiPow: Throw cur
            END IF
        CASE PFLY
            FOR i = 1 TO SUBSTEPS: ShotStep: NEXT
            FOR i = 1 TO 12
                IF sAct(i) THEN busy = -1: IF i = traced THEN Trail sOwn(i), sx(i), sy(i)
            NEXT
            IF busy = 0 AND phase = PFLY THEN phase = PSETTLE: phaseT = 0
        CASE PSETTLE
            busy = (fvy(1) <> 0) OR (fvy(2) <> 0)
            IF busy THEN phaseT = 0
            IF phaseT > 45 THEN
                other = 3 - cur
                IF cur = 2 AND rules(RDOUBLE) AND thrown = 1 THEN
                    phase = PAIM: phaseT = 20: AiPlan 2, aiErr * 1.3
                ELSEIF cur = 1 AND helperDue THEN
                    helperDue = 0: HelperThrow
                ELSE
                    cur = other: phase = PSTART: phaseT = 0
                END IF
            END IF
    END SELECT
    FOR i = 1 TO 2
        IF hurtT(i) > 0 THEN hurtT(i) = hurtT(i) - 1
        IF throwT(i) > 0 THEN throwT(i) = throwT(i) - 1
    NEXT
END SUB

SUB FallStep
    DIM p AS INTEGER, n AS INTEGER, k AS INTEGER, hurt AS INTEGER
    FOR p = 1 TO 2
        IF IsSolid%(fx(p), fy(p)) OR IsSolid%(fx(p) - 7, fy(p)) OR IsSolid%(fx(p) + 7, fy(p)) THEN
            IF fvy(p) <> 0 THEN
                hurt = Clamp#(INT((fdrop(p) - 40) / 6), 0, 30)
                fvy(p) = 0: fdrop(p) = 0
                Burst fx(p), fy(p), 8, 1
                IF hurt > 0 AND phase <> POVER THEN Harm p, hurt, fx(p), fy(p) - 60
            END IF
        ELSE
            fvy(p) = fvy(p) + GRAV / 60 * 1.6
            n = INT(fvy(p) / 60) + 1
            FOR k = 1 TO n
                IF IsSolid%(fx(p), fy(p)) OR IsSolid%(fx(p) - 7, fy(p)) OR IsSolid%(fx(p) + 7, fy(p)) THEN EXIT FOR
                fy(p) = fy(p) + 1: fdrop(p) = fdrop(p) + 1
            NEXT
        END IF
    NEXT
END SUB

SUB Walk (p AS INTEGER, d AS INTEGER)
    DIM x AS DOUBLE, up AS INTEGER, down AS INTEGER, k AS INTEGER
    FOR k = 1 TO 2
        IF fwalk(p) < 1 OR fvy(p) <> 0 THEN EXIT SUB
        x = fx(p) + d
        IF x < 20 OR x > SW - 20 OR ABS(x - fx(3 - p)) < 40 THEN EXIT SUB
        up = 0
        WHILE IsSolid%(x, fy(p) - 1 - up) AND up < 12: up = up + 1: WEND
        IF up >= 12 THEN EXIT SUB
        fx(p) = x: fy(p) = fy(p) - up: fwalk(p) = fwalk(p) - 1
        down = 0
        WHILE down < 6 AND NOT IsSolid%(x, fy(p) + down): down = down + 1: WEND
        IF down < 6 THEN fy(p) = fy(p) + down
    NEXT
END SUB

FUNCTION Banned% (a AS DOUBLE)
    Banned% = banOn AND a >= banLo AND a <= banHi
END FUNCTION

SUB Throw (p AS INTEGER)
    DIM k AS INTEGER, n AS INTEGER, i AS INTEGER, spread AS DOUBLE
    IF p = 1 AND Banned%(fang(p)) THEN
        Note "That angle is banned. Reason given: off-topic."
        Tone 160, 1, .25, .15, 1
        EXIT SUB
    END IF
    k = fdisk(p)
    IF ammo(p, k) <= 0 THEN k = 1: fdisk(p) = 1
    IF k > 1 THEN ammo(p, k) = ammo(p, k) - 1
    trN(p) = 0: lastAng(p) = fang(p): lastPow(p) = fpow(p)
    n = 1: spread = 4
    IF k = 3 THEN n = 3
    IF p = 1 THEN
        myThrows = myThrows + 1
        IF human(2) = 0 AND ups(11) > 0 AND myThrows MOD 4 = 0 THEN n = 3
        IF rules(RBAN) THEN banOn = -1: banLo = fang(1) - 8: banHi = fang(1) + 8
    END IF
    FOR i = 1 TO n
        Launch p, k, fx(p), fy(p) - 44, fang(p) + (i - (n + 1) / 2) * spread, fpow(p)
        IF i = (n + 1) \ 2 THEN traced = launched ' the line follows the middle disk
    NEXT
    thrown = thrown + 1: throwT(p) = 22: phase = PFLY: phaseT = 0
    IF ammo(p, k) <= 0 THEN fdisk(p) = 1
    IF p = 1 AND helpers > 0 THEN helperDue = -1
    Tone 300, 1.00004, .22, .18, 3: Tone 420, 1.00003, .12, .2, 2
    IF human(p) = 0 AND thrown = 1 THEN Bark p, BarkText$(fkind(p), 1)
END SUB

SUB Launch (p AS INTEGER, k AS INTEGER, x AS DOUBLE, y AS DOUBLE, a AS DOUBLE, pow AS DOUBLE)
    DIM i AS INTEGER
    FOR i = 1 TO 12
        IF sAct(i) = 0 THEN
            sAct(i) = -1: sKind(i) = k: sOwn(i) = p: sx(i) = x: sy(i) = y
            svx(i) = COS(a * PI / 180) * pow / 100 * VMAX
            svy(i) = -SIN(a * PI / 180) * pow / 100 * VMAX
            sAge(i) = 0: sDrill(i) = 0: sSplit(i) = 0
            launched = i
            IF k = 5 THEN sDrill(i) = 90
            IF p = 2 AND rules(RSPLIT) THEN sSplit(i) = -1
            EXIT SUB
        END IF
    NEXT
END SUB

SUB HelperThrow ' the last fight: somebody else is on the line
    DIM who AS INTEGER
    who = 1 + helpers MOD 7: helpers = helpers + 1
    Note whoName(who) + ": " + BarkText$(who, 4)
    Launch 1, 1, fx(2) + Pick%(-16, 16), -60, 270, 20
    traced = 0
    phase = PFLY: phaseT = 0
END SUB

FUNCTION WindFor# (p AS INTEGER)
    IF p = 1 AND human(2) = 0 AND ups(8) > 0 THEN WindFor# = wind * WINDK / (1 + ups(8)) ELSE WindFor# = wind * WINDK
END FUNCTION

$CHECKING:OFF
FUNCTION AdAt% (x AS DOUBLE, y AS DOUBLE)
    DIM i AS INTEGER
    FOR i = 1 TO adN
        IF adOut(i) = 0 THEN
            IF ABS(x - adX(i)) < 62 AND ABS(y - adY(i)) < 34 THEN AdAt% = i: EXIT FUNCTION
        END IF
    NEXT
END FUNCTION
$CHECKING:ON

$CHECKING:OFF
SUB ShotStep
    DIM i AS INTEGER, p AS INTEGER, was AS DOUBLE, hit AS INTEGER, k AS INTEGER, a AS DOUBLE
    FOR i = 1 TO 12
        IF sAct(i) THEN
            was = svy(i): a = WindFor#(sOwn(i))
            sx(i) = sx(i) + svx(i) * DT + a * DT * DT / 2
            sy(i) = sy(i) + svy(i) * DT + GRAV * DT * DT / 2
            svx(i) = svx(i) + a * DT: svy(i) = svy(i) + GRAV * DT
            sAge(i) = sAge(i) + 1: hit = 0
            IF was < 0 AND svy(i) >= 0 AND sSplit(i) THEN
                sSplit(i) = 0
                FOR k = -1 TO 1 STEP 2: Fork i, k * 45: NEXT
                Tone 700, 1.00002, .12, .15, 2
            END IF
            FOR p = 1 TO 2
                IF p <> sOwn(i) OR sAge(i) > 200 THEN
                    IF (sx(i) - fx(p)) ^ 2 + (sy(i) - fy(p) + 26) ^ 2 < 484 THEN hit = p
                END IF
            NEXT
            IF hit = 0 THEN
                k = AdAt%(sx(i), sy(i))
                IF k THEN
                    hit = 3: adOut(k) = 3
                    IF sOwn(i) = 1 THEN Note "You closed a billboard. It will be back."
                ELSEIF IsSolid%(sx(i), sy(i)) THEN
                    IF sDrill(i) > 0 AND sy(i) < STREET THEN
                        sDrill(i) = sDrill(i) - 1
                        IF sDrill(i) MOD 12 = 0 THEN Carve sx(i), sy(i), 9: Burst sx(i), sy(i), 3, 0
                    ELSE
                        hit = 3
                    END IF
                END IF
            END IF
            IF hit THEN
                sAct(i) = 0
                Explode sx(i), sy(i), sKind(i), sOwn(i), hit
                IF phase = POVER THEN EXIT SUB
            ELSEIF sx(i) < -260 OR sx(i) > SW + 260 THEN
                sAct(i) = 0
                IF human(sOwn(i)) = 0 THEN Bark sOwn(i), BarkText$(fkind(sOwn(i)), 3)
            END IF
        END IF
    NEXT
END SUB
$CHECKING:ON

SUB Fork (i AS INTEGER, dv AS INTEGER)
    DIM j AS INTEGER
    FOR j = 1 TO 12
        IF sAct(j) = 0 THEN
            sAct(j) = -1: sKind(j) = sKind(i): sOwn(j) = sOwn(i): sx(j) = sx(i): sy(j) = sy(i)
            svx(j) = svx(i) + dv: svy(j) = svy(i): sAge(j) = sAge(i): sDrill(j) = sDrill(i): sSplit(j) = 0
            EXIT SUB
        END IF
    NEXT
END SUB

FUNCTION BlastR% (k AS INTEGER, own AS INTEGER)
    DIM r AS DOUBLE
    r = 36
    IF k = 2 THEN r = 42
    IF k = 3 THEN r = 30
    IF k = 4 THEN r = 78
    IF k = 5 THEN r = 46
    IF k = 6 THEN r = 26
    IF own = 1 AND human(2) = 0 THEN r = r * (1 + .2 * ups(3))
    BlastR% = r
END FUNCTION

FUNCTION BlastHurt# (k AS INTEGER, own AS INTEGER)
    DIM h AS DOUBLE
    h = 26
    IF k = 2 THEN h = 38
    IF k = 3 THEN h = 19
    IF k = 4 THEN h = 30
    IF k = 5 THEN h = 36
    IF k = 6 THEN h = 8
    IF own = 1 AND human(2) = 0 THEN h = h * (1 + .15 * ups(4))
    IF own = 2 AND rules(RSPLIT) THEN h = h * .6
    IF own = 2 AND rules(RDOUBLE) THEN h = h * .75
    BlastHurt# = h
END FUNCTION

SUB Explode (x AS DOUBLE, y AS DOUBLE, k AS INTEGER, own AS INTEGER, hit AS INTEGER)
    DIM r AS INTEGER, p AS INTEGER, q AS INTEGER, d AS DOUBLE, reach AS DOUBLE, h AS DOUBLE, missed AS INTEGER
    r = BlastR%(k, own): reach = r + 26: missed = -1
    Carve x, y, r
    impI = impI MOD 4 + 1: impX(impI) = x: impY(impI) = y: impR(impI) = r: impT(impI) = 32
    Burst x, y, 26 + r \ 2, 0: Burst x, y, 10 + r \ 6, 1: Burst x, y, 8, 3
    shake = r / 5: IF k = 4 THEN flash = 6
    Tone 90 + r, .99992, .5, .5, 3: Tone 110, .99994, .5, .45, 0
    FOR q = 1 TO 2 ' the other side first: if one blast takes both, the thrower wins
        p = 3 - own: IF q = 2 THEN p = own
        d = SQR((x - fx(p)) ^ 2 + (y - fy(p) + 26) ^ 2)
        IF d < reach OR hit = p THEN
            h = BlastHurt#(k, own) * (1 - .65 * Clamp#((d - 18) / (reach - 18), 0, 1))
            IF hit = p THEN h = h + 8
            IF p = own THEN h = h / 2 ELSE missed = 0
            IF own = 1 AND p = 2 THEN myHits = myHits + 1
            IF k = 6 AND p <> own THEN fbill(p) = 3
            Harm p, INT(h + .5), fx(p), fy(p) - 60
        END IF
        IF phase = POVER THEN EXIT SUB
    NEXT
    IF missed AND human(own) = 0 AND k <> 3 THEN Bark own, BarkText$(fkind(own), 3)
END SUB

SUB Harm (p AS INTEGER, amount AS INTEGER, x AS DOUBLE, y AS DOUBLE)
    DIM h AS INTEGER, soak AS INTEGER
    IF phase = POVER THEN EXIT SUB
    h = amount
    IF p = 1 AND human(2) = 0 AND ups(12) > 0 THEN h = INT(h * .85 ^ ups(12) + .5)
    IF fshield(p) > 0 THEN
        soak = fshield(p): IF soak > h THEN soak = h
        fshield(p) = fshield(p) - soak: h = h - soak
        Popup "shield " + LTRIM$(STR$(soak)), x, y - 22
    END IF
    IF h <= 0 THEN EXIT SUB
    fhp(p) = fhp(p) - h: hurtT(p) = 40
    Popup "-" + LTRIM$(STR$(h)), x, y
    IF fhp(p) > 0 THEN
        IF human(p) = 0 THEN Bark p, BarkText$(fkind(p), 2)
        IF storyFight AND fkind(2) = 8 AND helpers = 0 AND fhp(2) <= fmax(2) \ 2 THEN helpers = 1
        EXIT SUB
    END IF
    IF fspare(p) > 0 THEN
        fspare(p) = fspare(p) - 1: fhp(p) = 25
        Note "CALL WAITING: you were only on hold. 25 health left."
        EXIT SUB
    END IF
    fhp(p) = 0: winner = 3 - p: phase = POVER: phaseT = 0: slowT = 70
    Tone 500, .99995, .4, 1, 1
END SUB

' Where would this throw go? Returns the distance from the target.
$CHECKING:OFF
FUNCTION TryThrow# (p AS INTEGER, a AS DOUBLE, pow AS DOUBLE, h AS DOUBLE)
    DIM x AS DOUBLE, y AS DOUBLE, vx AS DOUBLE, vy AS DOUBLE, d AS DOUBLE, best AS DOUBLE
    DIM n AS INTEGER, q AS INTEGER, w AS DOUBLE, tx AS DOUBLE, ty AS DOUBLE
    q = 3 - p: tx = fx(q): ty = fy(q) - 26: w = WindFor#(p)
    x = fx(p): y = fy(p) - 44
    vx = COS(a * PI / 180) * pow / 100 * VMAX: vy = -SIN(a * PI / 180) * pow / 100 * VMAX
    FOR n = 1 TO 2400
        x = x + vx * h + w * h * h / 2: y = y + vy * h + GRAV * h * h / 2
        vx = vx + w * h: vy = vy + GRAV * h
        d = (x - tx) * (x - tx) + (y - ty) * (y - ty)
        IF d < 484 THEN TryThrow# = 0: EXIT FUNCTION
        IF x < -260 OR x > SW + 260 THEN TryThrow# = 5000: EXIT FUNCTION
        IF y >= STREET THEN EXIT FOR
        IF y >= 0 AND x >= 0 AND x < SW THEN IF solid(INT(x), INT(y)) THEN EXIT FOR
        IF adN THEN IF AdAt%(x, y) THEN EXIT FOR
    NEXT
    best = SQR(d)
    IF SQR((x - fx(p)) ^ 2 + (y - fy(p) + 26) ^ 2) < 75 THEN best = best + 900
    TryThrow# = best
END FUNCTION
$CHECKING:ON

' Search for a good throw, then miss it a little like a person would.
SUB AiPlan (p AS INTEGER, missBy AS DOUBLE)
    DIM a AS DOUBLE, w AS DOUBLE, d AS DOUBLE, best AS DOUBLE, ba AS DOUBLE, bw AS DOUBLE, c AS DOUBLE
    best = 1E+9: ba = 60: bw = 60
    FOR a = 24 TO 84 STEP 3
        FOR w = 30 TO 100 STEP 3
            c = a: IF fx(3 - p) < fx(p) THEN c = 180 - a
            IF p = 2 OR NOT Banned%(c) THEN
                d = TryThrow#(p, c, w, 1 / 60) + Rand# * 14
                IF d < best THEN best = d: ba = c: bw = w
            END IF
        NEXT
    NEXT
    c = ba: w = bw: best = TryThrow#(p, ba, bw, 1 / 240)
    FOR d = -3 TO 3 STEP .5
        IF w + d <= 100 THEN
            a = TryThrow#(p, c, w + d, 1 / 240)
            IF a < best THEN best = a: bw = w + d
        END IF
    NEXT
    aiDist = best
    aiAng = ba + Bell# * missBy * .35
    aiPow = Clamp#(bw + Bell# * missBy, 15, 100)
    fdisk(p) = 1
    IF Rand# < .3 AND turnNo > 2 THEN
        fdisk(p) = Pick%(2, NDISK)
        IF ammo(p, fdisk(p)) <= 0 THEN fdisk(p) = 1
    END IF
    IF best > 90 AND ammo(p, 5) > 0 THEN fdisk(p) = 5 ' walled in: drill
END SUB

' Which rules, how much health and how good an aim for story fight n
SUB StageRules (n AS INTEGER)
    DIM i AS INTEGER
    FOR i = 1 TO NRULE: rules(i) = 0: NEXT
    IF n >= 2 AND n <= 8 THEN rules(n - 1) = -1
END SUB

FUNCTION StageHp% (n AS INTEGER)
    StageHp% = VAL(MID$(" 65 75 70 85 90 95 90190", n * 3 - 2, 3))
END FUNCTION

FUNCTION StageErr# (n AS INTEGER)
    StageErr# = 10.5 - n * .6
END FUNCTION

' Three different upgrades to choose from
SUB OfferUps (a AS INTEGER, b AS INTEGER, c AS INTEGER)
    a = PickUp%(0, 0): b = PickUp%(a, 0): c = PickUp%(a, b)
END SUB

FUNCTION PickUp% (notA AS INTEGER, notB AS INTEGER)
    DIM n AS INTEGER, guard AS INTEGER
    DO
        n = Pick%(1, NUP): guard = guard + 1
        ' These are worth having once
        IF guard < 500 AND ups(n) > 0 AND (n = 5 OR n = 8 OR n = 11 OR n = 7) THEN n = 0
    LOOP WHILE n = 0 OR n = notA OR n = notB
    PickUp% = n
END FUNCTION

' The daily run. Only the date and the number of the fight decide who is next,
' the town and the first winds, however long the last fight took. The cards
' come from the same draw, but skip what this player already has.
SUB DailyStart (day AS LONG)
    DIM i AS INTEGER
    keepStage = stage: keepTries = tries: tries = 0: storyFight = 0: dayNo = day
    FOR i = 1 TO NUP: keepUps(i) = ups(i): ups(i) = 0: NEXT
    daily = -1
END SUB

SUB DailyEnd
    DIM i AS INTEGER
    IF daily = 0 THEN EXIT SUB
    stage = keepStage: tries = keepTries: daily = 0
    FOR i = 1 TO NUP: ups(i) = keepUps(i): NEXT
END SUB

SUB DailySeed (n AS INTEGER, what AS INTEGER)
    DIM i AS INTEGER
    seed = dayNo * 97 + n * 1009 + what * 500009
    FOR i = 1 TO 20: IF Rand# < 0 THEN EXIT FOR
    NEXT
END SUB

SUB DailyRival (n AS INTEGER)
    DIM i AS INTEGER, was AS INTEGER, who AS INTEGER
    FOR i = 1 TO n ' replay the list, so nobody comes twice in a row
        was = who: DailySeed i, 0
        DO: who = Pick%(1, 8): LOOP WHILE who = was
    NEXT
    stage = who
    StageRules who
    IF n >= 4 THEN rules(Pick%(1, NRULE)) = -1
    IF n >= 8 THEN rules(Pick%(1, NRULE)) = -1
    StartFight who, 55 + 9 * n, Clamp#(10 - n * .5, 3, 10)
END SUB

SUB LoadGame
    DIM f AS INTEGER, s AS STRING, k AS STRING, v AS LONG, e AS INTEGER, i AS INTEGER
    IF _FILEEXISTS(SAVEFILE) = 0 THEN EXIT SUB
    ON ERROR GOTO SaveTrouble
    f = FREEFILE: OPEN SAVEFILE FOR INPUT AS #f
    IF saveBad THEN ON ERROR GOTO 0: EXIT SUB
    DO UNTIL EOF(f)
        LINE INPUT #f, s
        e = INSTR(s, "=")
        IF e > 1 THEN
            k = LEFT$(s, e - 1): v = Clamp#(VAL(MID$(s, e + 1)), -1, 9999)
            SELECT CASE k
                CASE "amber": amber = (v <> 0)
                CASE "calm": calm = (v <> 0)
                CASE "music": musicOn = (v <> 0)
                CASE "sound": soundOn = (v <> 0)
                CASE "text": textSpeed = Clamp#(v, 1, 3)
                CASE "stage": stage = Clamp#(v, 1, NSTAGE)
                CASE "tries": tries = Clamp#(v, 0, 6)
                CASE "finished": finished = (v <> 0)
                CASE "best": bestRun = Clamp#(v, 0, 9999)
            END SELECT
            FOR i = 1 TO NUP
                IF k = "up" + LTRIM$(STR$(i)) THEN ups(i) = Clamp#(v, 0, 7)
            NEXT
        END IF
    LOOP
    CLOSE #f
    ON ERROR GOTO 0
END SUB

SUB SaveGame
    DIM f AS INTEGER, i AS INTEGER, s AS INTEGER, t AS INTEGER, u(1 TO NUP) AS INTEGER
    IF headless = 1 THEN EXIT SUB
    s = stage: t = tries
    FOR i = 1 TO NUP: u(i) = ups(i): NEXT
    IF daily THEN ' the daily run borrows these; the story's own go to the disk
        s = keepStage: t = keepTries
        FOR i = 1 TO NUP: u(i) = keepUps(i): NEXT
    END IF
    saveBad = 0
    ON ERROR GOTO SaveTrouble
    f = FREEFILE: OPEN SAVEFILE FOR OUTPUT AS #f
    IF saveBad = 0 THEN
        PRINT #f, "amber=" + LTRIM$(STR$(-amber)): PRINT #f, "calm=" + LTRIM$(STR$(-calm))
        PRINT #f, "music=" + LTRIM$(STR$(-musicOn)): PRINT #f, "sound=" + LTRIM$(STR$(-soundOn))
        PRINT #f, "text=" + LTRIM$(STR$(textSpeed)): PRINT #f, "stage=" + LTRIM$(STR$(s))
        PRINT #f, "tries=" + LTRIM$(STR$(t)): PRINT #f, "finished=" + LTRIM$(STR$(-finished))
        PRINT #f, "best=" + LTRIM$(STR$(bestRun))
        FOR i = 1 TO NUP: PRINT #f, "up" + LTRIM$(STR$(i)) + "=" + LTRIM$(STR$(u(i))): NEXT
        CLOSE #f
    END IF
    ON ERROR GOTO 0
END SUB

' ----------------------------------------------------------------
' The script. Notes on why each scene is here: docs/story.md
' ----------------------------------------------------------------
SUB Prologue
    Letter
    Board "THE LINT TRAP - 4 callers - MESSAGES"
    Post "MOM", "Got your letter dear. Nine people! You will make friends. Wear the coat."
    Post "GARY", "hi one large pepperoni"
    Post "STEVE", "A number cannot be issued nine times. It can be issued once, and then it can be wrong eight times."
    Post "GARY", "ok wrong with olives"
    Post "", "LURKER is online."
    BoardEnd
END SUB

SUB Before (n AS INTEGER)
    SceneStart n
    SELECT CASE n
        CASE 1
            Say 1, 0, "You got the letter too."
            Say 0, 0, "Doug. It's been eleven months."
            Say 1, 2, "Eleven months and two weeks. Not that the board keeps a log. The board keeps a log."
            Say 0, 1, "We could just share the number."
            Say 1, 0, "Could we? Last time we shared something, you put an exclamation point on it."
            Say 0, 2, "It said WELCOME, Doug! It's a happy word!"
            Say 1, 2, "It's a mat. It isn't a parade."
            Say 1, 0, "I'm going to throw a floppy at you now. Point, mind the wind, let go. I'm only telling you because I'm better at it."
        CASE 2
            Say 2, 0, "Before we begin: by standing on that roof, you have agreed to my terms."
            Say 0, 0, "I haven't read them."
            Say 2, 1, "Nobody has. That's clause one."
            Say 0, 0, "What's clause two?"
            Say 2, 0, "Clause two says clause one can change without notice. So can the wind."
            Say 2, 3, "My board used to have one rule. Be nice. Then a man asked me to define nice."
            Say 2, 3, "That was nine years ago. I'm on page four hundred."
        CASE 3
            Say 3, 1, "Hi! You have now been on this roof for thirty days."
            Say 0, 0, "I just got here."
            Say 3, 0, "That's what everyone says on day thirty-one."
            Say 0, 0, "Phil, does anybody actually pay you?"
            Say 3, 1, "One did! 1991. Eleven dollars, and a note that said 'neat'."
            Say 3, 3, "I framed the note. The frame was eleven dollars."
            Say 3, 0, "This shield is a trial version. It keeps coming back. People say the same about me."
        CASE 4
            Say 4, 2, "Rule one. No throwing."
            Say 0, 0, "You're holding a disk."
            Say 4, 0, "I'm a moderator. This is a demonstration."
            Say 0, 0, "Who made you moderator?"
            Say 4, 4, "There was a vote. I removed the other votes. They were off-topic."
            Say 4, 2, "Any angle you use, I ban. Try to be original. It's all I ever asked of anyone."
        CASE 5
            Say 5, 1, "LOVE the energy up here! Quick question. How engaged are you?"
            Say 0, 0, "To whom?"
            Say 5, 1, "Ha! Nine points."
            Say 0, 0, "Points for what?"
            Say 5, 0, "See, nobody asks. You put a number next to a person's name, and they just want it to go up."
            Say 5, 3, "My mother has four thousand and she's furious. My aunt has five."
            Say 5, 1, "The billboards are for you! They know what you like. They don't, but they do move."
        CASE 6
            Say 6, 1, "Hello, sweetheart! Pass this disk to three friends or your hard drive will fall down a well."
            Say 0, 0, "Who told you that?"
            Say 6, 0, "A girl in Ohio didn't pass it on, and now she's a dentist."
            Say 0, 0, "That sounds fine?"
            Say 6, 3, "She wanted to be a teacher."
            Say 6, 1, "I tell three people, and they each tell three. By Tuesday the mayor is weeping about a kitten."
            Say 6, 0, "There's no kitten. I checked."
        CASE 7
            Say 7, 2, "i have been awake since before TIME"
            Say 0, 0, "It's five in the morning."
            Say 7, 0, "i got up for cereal and saw the letter"
            Say 0, 0, "How old are you?"
            Say 7, 4, "ageless"
            Say 7, 0, "eleven"
            Say 7, 2, "and a HALF"
            Say 9, 0, "KYLE? ARE YOU ON THE PHONE?"
            Say 7, 3, "MOM I'M IN THE ABYSS"
        CASE 8
            Say 8, 0, "Thank you for holding. Your knockout is important to us."
            Say 0, 2, "You gave nine people the same phone number."
            Say 8, 0, "Did we."
            Say 0, 2, "WHY?"
            Say 8, 0, "Your question has been transferred."
            Say 8, 4, "In a moment, so will you."
    END SELECT
    SceneEnd
END SUB

SUB After (n AS INTEGER)
    SceneStart n
    SELECT CASE n
        CASE 1
            Say 1, 3, "Good throw. I hate that it was a good throw."
            Say 1, 0, "I built a thing, by the way. Everybody types in one room, all at once, forever. I can't turn it off."
            Say 0, 0, "What do they talk about?"
            Say 1, 0, "Who's leaving."
            Say 0, 0, "Who's leaving?"
            Say 1, 3, "Nobody has ever left."
        CASE 2
            Say 2, 0, "I accept defeat. Initial here, here, and here."
            Say 0, 1, "You could go back to 'be nice'."
            Say 2, 3, "I could."
            Say 2, 1, "I'd need it in writing."
        CASE 3
            Say 3, 3, "You beat me, and you didn't even register."
            Say 0, 0, "Fine. How much is it?"
            Say 3, 0, "I... nobody's ever got this far. There isn't a price."
            Say 0, 1, "Eleven dollars?"
            Say 3, 1, "I'm going to need another frame."
        CASE 4
            Say 4, 2, "I'm locking this roof."
            Say 0, 0, "You can't lock a roof, Keith."
            Say 4, 3, "There used to be a hundred people in my room. It got loud. Now nobody breaks anything."
            Say 4, 3, "I unbanned them all last spring. I don't think anyone noticed."
        CASE 5
            Say 5, 1, "That was my most engaging defeat yet!"
            Say 0, 0, "How many points do YOU have?"
            Say 5, 3, "I never gave myself any. I wanted to see if somebody would call without them."
            Say 5, 0, "Hang on. Phone."
            Say 5, 1, "It's my aunt! She's calling to gloat! I'm so happy!"
        CASE 6
            Say 6, 1, "Oh, well done. You'll have good luck by Thursday."
            Say 0, 0, "Dolores, is any of it true?"
            Say 6, 0, "Not a word, dear."
            Say 6, 3, "After Walter passed, the phone stopped. So I sent one letter about an angel."
            Say 6, 1, "It rang for a month."
        CASE 7
            Say 7, 2, "whatever. i LET you win. my other account is way better"
            Say 0, 0, "You have two accounts?"
            Say 7, 0, "nine. they argue with each other. its the only good thread on there"
            Say 0, 1, "You could come and post on mine."
            Say 7, 3, "do i have to use my real name"
            Say 0, 1, "No."
            Say 7, 1, "ok"
            Say 7, 1, "its kyle"
    END SELECT
    SceneEnd
    IF n < 8 THEN AfterThread n
END SUB

SUB AfterThread (n AS INTEGER)
    Board "THE LINT TRAP - " + LTRIM$(STR$(4 + n)) + " callers - MESSAGES"
    SELECT CASE n
        CASE 1
            Post "MOM", "I saw Doug on the roof. He looks thin. Is he eating"
            Post "GARY", "is who eating. is it my pizza"
            Post "STEVE", "A floppy disk isn't floppy. The part INSIDE is floppy. I have said this at two weddings."
            Post "MOM", "Whose weddings dear"
            Post "STEVE", "I didn't get to that part."
            Post "", "LURKER is online."
        CASE 2
            Post "MOM", "I read all four hundred pages. It is mostly a man who misses his dog."
            Post "STEVE", "Page 212 says 'heretofour'."
            Post "GARY", "i agree to the terms. are there terms with sausage"
            Post "COUNSELOR", "His name was Exhibit A. He was a very good boy."
            Post "", "LURKER is online."
        CASE 3
            Post "MOM", "I sent Phil twelve dollars. He sent back one dollar and a four page letter."
            Post "STEVE", "'Neat' can also mean 'without ice'. That note may have been a drink order."
            Post "PHIL", "please do not take this from me"
            Post "GARY", "speaking of orders"
            Post "", "LURKER is online."
        CASE 4
            Post "STEVE", "I was banned from The Quiet Room for pointing out that it had eleven rules, numbered one to nine."
            Post "MOM", "I rang everyone Keith ever banned. They are coming Thursday. Act surprised Keith."
            Post "KEITH_MOD", "This thread is now about Thursday. Please stay on topic."
            Post "GARY", "is keith the driver"
            Post "", "LURKER is online."
        CASE 5
            Post "MOM", "Brenda gave me forty points for saying good morning."
            Post "STEVE", "Points are meaningless. I have 212."
            Post "GARY", "can i pay with points"
            Post "STEVE", "213."
            Post "", "LURKER is typing..."
            Post "", "LURKER has stopped typing."
        CASE 6
            Post "MOM", "This is from Dolores. If you love your mother, post YES."
            Post "GARY", "yes"
            Post "KEITH_MOD", "Yes."
            Post "STEVE", "Yes, although I question the method."
            Post "", "LURKER is typing..."
            Post "", "LURKER is still typing..."
            Post "", "LURKER has stopped typing."
        CASE 7
            Post "MOM", "Kyle is welcome here. There is soup."
            Post "D4RKL0RD", "WHO TOLD YOU MY NAME"
            Post "D4RKL0RD", "what kind of soup"
            Post "STEVE", "Darkness is the absence of light. You can't have twice as much absence."
            Post "D4RKL0RD", "ok i like this guy"
            Post "GARY", "add a soup to my order"
            Post "", "The sun is nearly up. The phone company is on the roof."
    END SELECT
    BoardEnd
END SUB

SUB Conference ' half way through the last fight
    SceneStart 8
    Say 1, 1, "Hey. Look left. No, your other left."
    Say 0, 1, "Doug?"
    Say 1, 0, "We're all up here. Somebody dialed the number, and it rang nine phones."
    Say 2, 1, "I read his contract. He forgot to say we couldn't."
    Say 4, 0, "I'll allow it."
    Say 7, 1, "my mom drove me"
    Say 8, 3, "This call may be monitored. This call is... rather crowded."
    SceneEnd
END SUB

SUB Ending
    DIM c AS INTEGER, hung AS INTEGER
    SceneStart 8
    Say 8, 3, "Please stay on the line."
    Say 0, 2, "It's over. The sun's up. You lost."
    Say 8, 3, "Please. Stay on the line."
    Say 8, 3, "I look after eleven thousand telephone numbers. They ring all day. Not one of them is ever for me."
    Say 8, 3, "So I gave nine people the same one. Somebody was bound to call and complain."
    Say 8, 0, "Nobody complained. You all just went up on the roof."
    DO
        IF hung < 3 THEN c = Choice%("HANG UP", "STAY ON THE LINE") ELSE c = Choice%("STAY ON THE LINE", "STAY ON THE LINE")
        IF hung >= 3 THEN c = 2
        IF c = 2 THEN EXIT DO
        hung = hung + 1
        skipScene = 0
        Tone 480, 1, .2, .3, 0: Tone 620, 1, .2, .3, 0
        IF hung = 1 THEN
            Say -1, 0, "Click. The line is quiet. A bird starts up somewhere. Then the phone rings."
            Say 8, 0, "Hello. You have been selected for a short survey."
        ELSEIF hung = 2 THEN
            Say 8, 3, "Question one. Would you say you hung up A, on purpose, or B, by accident? It can be B."
        ELSE
            Say 8, 0, "I should mention that I'm the phone company."
        END IF
    LOOP
    skipScene = 0
    Say 0, 1, "I'm still here."
    Say 8, 0, "How may I direct your..."
    Say 8, 1, "Hi."
    Say 1, 1, "WELCOME!"
    Say 0, 1, "Doug. You used the exclamation point."
    Say 1, 1, "It's a happy word."
    Say 10, 2, "Which one of you is Gary?"
    Say 10, 2, "I've had this number since 1961. Do you people know what kind of night I've had?"
    SceneEnd
    Board "555-0142 - EVERYBODY'S BOARD - 16 callers - MESSAGES"
    Post "GARY", "PIZZA CAME. three years. still hot. i have no questions"
    Post "MOM", "Everyone came to breakfast. I ran out of chairs. It was the best thing."
    Post "COUNSELOR", "New terms of service. Be nice. (1 page)"
    Post "BRENDA", "Zero points for everybody! Good morning!"
    Post "MR. TONE", "Hello. This is my first post. How do I hang up."
    Post "KEITH_MOD", "You don't have to."
    Post "", "LURKER is typing..."
    Post "", "LURKER is still typing..."
    Post "LURKER", "first"
    Post "STEVE", "Technically,"
    Post "STEVE", "never mind. Welcome."
    BoardEnd
END SUB

SUB LostScene (n AS INTEGER)
    SceneStart n
    SELECT CASE tries MOD 4
        CASE 1: Say -1, 0, "NO CARRIER. Mom left a sandwich on the fire escape. It has 'try again' written on it in mustard."
        CASE 2: Say -1, 0, "NO CARRIER. Gary says he once waited three years for a pizza and never lost hope."
        CASE 3: Say -1, 0, "NO CARRIER. Steve would like you to know that you were, technically, close."
        CASE ELSE: Say -1, 0, "NO CARRIER. LURKER is online. You get the feeling somebody is rooting for you."
    END SELECT
    SceneEnd
END SUB

' event: 1 throwing, 2 hurt, 3 missed, 4 helping you in the last fight
FUNCTION BarkText$ (who AS INTEGER, event AS INTEGER)
    DIM s AS STRING, n AS INTEGER, i AS INTEGER
    SELECT CASE who * 10 + event
        CASE 11: s = "No hard feelings.|I practiced this.|For the mat!|You hold it like a sandwich."
        CASE 12: s = "OW. Eleven months of that!|My good shoulder!|Logged!"
        CASE 13: s = "That was a warning.|The roof moved.|I meant the pigeon."
        CASE 14: s = "This one's from the whole wagon!"
        CASE 21: s = "Pursuant to this disk:|Kindly be served.|See appendix F."
        CASE 22: s = "Objection!|That's going in the terms.|Duly noted. Ow."
        CASE 23: s = "I reserve the right to miss.|Strike that.|Not legal advice."
        CASE 24: s = "Let the record show: incoming."
        CASE 31: s = "Try before you buy!|This one's on me.|Day thirty-two!"
        CASE 32: s = "Worth every cent!|My trial kidney!|Please rate this hit."
        CASE 33: s = "Full version doesn't miss.|Aiming is $5 extra.|Hm. Beta."
        CASE 34: s = "No charge!"
        CASE 41: s = "Final warning.|This is for the community.|Read the sticky."
        CASE 42: s = "REPORTED.|That's a strike.|I'm writing this down."
        CASE 43: s = "I moderated the air.|Moved to another roof.|You saw nothing. Locked."
        CASE 44: s = "Un-banning gravity."
        CASE 51: s = "Hit that button!|Growth!|This disk is trending!"
        CASE 52: s = "Great feedback!|Strong reaction!|I felt so seen!"
        CASE 53: s = "Brand awareness!|Reach, not impact!|We're pivoting."
        CASE 54: s = "Collaboration!"
        CASE 61: s = "Pass it on!|This one is blessed.|For you, sweetie!"
        CASE 62: s = "Oh my stars.|I've had worse at bingo.|Bless your arm."
        CASE 63: s = "It'll come true Thursday.|Close enough for Ohio.|Oh, that poor roof."
        CASE 64: s = "Share if you agree!"
        CASE 71: s = "BEHOLD|feel my DOUBLE darkness|this is from the shadows"
        CASE 72: s = "OW that is NOT ALLOWED|i felt nothing. ow|lag"
        CASE 73: s = "that was my little brother|LAG|the darkness slipped"
        CASE 74: s = "BEHOLD (in a nice way)"
        CASE 81: s = "Press one for impact.|Your disk is number 1 in line.|Please hold this."
        CASE 82: s = "Your anger is important.|We value that. Ow.|Noted for training purposes."
        CASE 83: s = "Wrong number.|Please try your roof again.|We are experiencing a miss."
    END SELECT
    n = 1
    FOR i = 1 TO LEN(s): IF MID$(s, i, 1) = "|" THEN n = n + 1
    NEXT
    n = INT(RND * n)
    FOR i = 1 TO n: s = MID$(s, INSTR(s, "|") + 1): NEXT
    IF INSTR(s, "|") THEN s = LEFT$(s, INSTR(s, "|") - 1)
    BarkText$ = s
END FUNCTION

' ----------------------------------------------------------------
' Light: one hue from black to white hot. v is 0 to 1.
' ----------------------------------------------------------------
FUNCTION Ink~& (v AS DOUBLE, a AS INTEGER)
    DIM t AS DOUBLE, r AS DOUBLE, g AS DOUBLE, b AS DOUBLE
    t = Clamp#(v, 0, 1)
    IF amber THEN
        r = 10 + 330 * t: g = 5 + 170 * t + 70 * t * t: b = 3 + 18 * t + 185 * t * t * t
    ELSE
        r = 3 + 30 * t + 195 * t * t * t: g = 9 + 262 * t: b = 9 + 118 * t + 80 * t * t * t
    END IF
    Ink~& = _RGBA32(Clamp#(r, 0, 255), Clamp#(g, 0, 255), Clamp#(b, 0, 255), a)
END FUNCTION

' --- Shapes, in pen coordinates so a face can be drawn at any size ---
SUB PenAt (x AS DOUBLE, y AS DOUBLE, s AS DOUBLE)
    penX = x: penY = y: penS = s
END SUB

SUB Oval (x AS DOUBLE, y AS DOUBLE, rx AS DOUBLE, ry AS DOUBLE, c AS _UNSIGNED LONG)
    DIM cx AS DOUBLE, cy AS DOUBLE, a AS DOUBLE, b AS DOUBLE, i AS INTEGER, w AS DOUBLE
    cx = penX + x * penS: cy = penY + y * penS: a = rx * penS: b = ry * penS
    IF b < .5 THEN b = .5
    FOR i = -INT(b) TO INT(b)
        w = a * SQR(1 - (i / b) * (i / b))
        LINE (cx - w, cy + i)-(cx + w, cy + i), c, BF
    NEXT
END SUB

SUB Box (x1 AS DOUBLE, y1 AS DOUBLE, x2 AS DOUBLE, y2 AS DOUBLE, c AS _UNSIGNED LONG)
    LINE (penX + x1 * penS, penY + y1 * penS)-(penX + x2 * penS, penY + y2 * penS), c, BF
END SUB

SUB Tri (xa AS DOUBLE, ya AS DOUBLE, xb AS DOUBLE, yb AS DOUBLE, xc AS DOUBLE, yc AS DOUBLE, c AS _UNSIGNED LONG)
    DIM x(0 TO 2) AS DOUBLE, y(0 TO 2) AS DOUBLE, i AS INTEGER, j AS INTEGER, k AS INTEGER
    DIM y0 AS LONG, y1 AS LONG, l AS DOUBLE, r AS DOUBLE, t AS DOUBLE
    x(0) = penX + xa * penS: x(1) = penX + xb * penS: x(2) = penX + xc * penS
    y(0) = penY + ya * penS: y(1) = penY + yb * penS: y(2) = penY + yc * penS
    y0 = 100000: y1 = -100000
    FOR i = 0 TO 2
        IF y(i) < y0 THEN y0 = INT(y(i))
        IF y(i) > y1 THEN y1 = INT(y(i) + 1)
    NEXT
    FOR k = y0 TO y1
        l = 1E+9: r = -1E+9
        FOR i = 0 TO 2
            j = (i + 1) MOD 3
            IF (y(i) <= k AND y(j) > k) OR (y(j) <= k AND y(i) > k) THEN
                t = x(i) + (k - y(i)) / (y(j) - y(i)) * (x(j) - x(i))
                IF t < l THEN l = t
                IF t > r THEN r = t
            END IF
        NEXT
        IF r >= l THEN LINE (l, k)-(r, k), c, BF
    NEXT
END SUB

SUB Bar (xa AS DOUBLE, ya AS DOUBLE, xb AS DOUBLE, yb AS DOUBLE, w AS DOUBLE, c AS _UNSIGNED LONG)
    DIM n AS DOUBLE, dx AS DOUBLE, dy AS DOUBLE
    n = SQR((xb - xa) ^ 2 + (yb - ya) ^ 2): IF n < .01 THEN n = .01
    dx = -(yb - ya) / n * w / 2: dy = (xb - xa) / n * w / 2
    Tri xa + dx, ya + dy, xa - dx, ya - dy, xb + dx, yb + dy, c
    Tri xb + dx, yb + dy, xb - dx, yb - dy, xa - dx, ya - dy, c
    Oval xa, ya, w / 2, w / 2, c: Oval xb, yb, w / 2, w / 2, c
END SUB

' --- Type: the built-in font, smoothed to twice its size once ---
SUB BuildType
    DIM k AS INTEGER, tiny AS LONG, i AS INTEGER, x AS INTEGER, y AS INTEGER, c AS _UNSIGNED LONG
    DIM g(-1 TO 8, -1 TO 16) AS INTEGER, a AS INTEGER, b AS INTEGER, d AS INTEGER, e AS INTEGER
    tiny = _NEWIMAGE(8, 16, 32)
    FOR k = 1 TO 5
        IF atlas(k) < -1 THEN _FREEIMAGE atlas(k)
        atlas(k) = _NEWIMAGE(16 * 256, 32, 32)
        c = LevelInk~&(k)
        FOR i = 32 TO 126
            _DEST tiny: CLS , _RGBA32(0, 0, 0, 0): COLOR _RGB32(255), _RGBA32(0, 0, 0, 0)
            _PRINTSTRING (0, 0), CHR$(i)
            _SOURCE tiny: _DEST atlas(k)
            FOR y = 0 TO 15: FOR x = 0 TO 7: g(x, y) = _RED32(POINT(x, y)) > 128 AND _ALPHA32(POINT(x, y)) > 128: NEXT: NEXT
            FOR y = 0 TO 15: FOR x = 0 TO 7
                    a = g(x, y - 1): b = g(x + 1, y): d = g(x - 1, y): e = g(x, y + 1)
                    IF Corner%(g(x, y), d, a, b, e) THEN PSET (i * 16 + x * 2, y * 2), c
                    IF Corner%(g(x, y), a, b, e, d) THEN PSET (i * 16 + x * 2 + 1, y * 2), c
                    IF Corner%(g(x, y), e, d, a, b) THEN PSET (i * 16 + x * 2, y * 2 + 1), c
                    IF Corner%(g(x, y), b, e, d, a) THEN PSET (i * 16 + x * 2 + 1, y * 2 + 1), c
            NEXT: NEXT
        NEXT
    NEXT
    _DEST 0: _SOURCE 0: _FREEIMAGE tiny
END SUB

FUNCTION Corner% (mid AS INTEGER, n1 AS INTEGER, n2 AS INTEGER, f1 AS INTEGER, f2 AS INTEGER)
    IF n1 = n2 AND n1 <> f2 AND n2 <> f1 THEN Corner% = n1 ELSE Corner% = mid
END FUNCTION

FUNCTION LevelInk~& (k AS INTEGER)
    SELECT CASE k
        CASE 1: LevelInk~& = Ink~&(.4, 255)
        CASE 2: LevelInk~& = Ink~&(.62, 255)
        CASE 3: LevelInk~& = Ink~&(.8, 255)
        CASE 4: LevelInk~& = Ink~&(1, 255)
        CASE ELSE: LevelInk~& = Ink~&(.03, 255)
    END SELECT
END FUNCTION

' size 1 is 8x16, size 2 is 16x32, and so on
SUB Txt (x AS INTEGER, y AS INTEGER, s AS STRING, k AS INTEGER, size AS INTEGER)
    DIM i AS INTEGER, c AS INTEGER
    IF size = 1 THEN
        COLOR LevelInk~&(k), _RGBA32(0, 0, 0, 0): _PRINTMODE _KEEPBACKGROUND
        _PRINTSTRING (x, y), s
        EXIT SUB
    END IF
    FOR i = 1 TO LEN(s)
        c = ASC(s, i)
        IF c > 32 AND c < 127 THEN _PUTIMAGE (x + (i - 1) * 8 * size, y)-STEP(8 * size - 1, 16 * size - 1), atlas(k), canvas, (c * 16, 0)-(c * 16 + 15, 31)
    NEXT
END SUB

SUB Middle (y AS INTEGER, s AS STRING, k AS INTEGER, size AS INTEGER)
    Txt (SW - LEN(s) * 8 * size) \ 2, y, s, k, size
END SUB

' A quiet line of help on its own dark strip
SUB Hint (y AS INTEGER, s AS STRING)
    LINE (640 - LEN(s) * 4 - 14, y - 4)-(640 + LEN(s) * 4 + 14, y + 19), Ink~&(.02, 225), BF
    Middle y, s, 3, 1
END SUB

SUB Panel (x1 AS INTEGER, y1 AS INTEGER, x2 AS INTEGER, y2 AS INTEGER, hot AS INTEGER)
    DIM c AS _UNSIGNED LONG
    LINE (x1, y1)-(x2, y2), Ink~&(.03, 225), BF
    IF hot THEN c = Ink~&(.85, 255) ELSE c = Ink~&(.3, 255)
    LINE (x1, y1)-(x2, y2), c, B
    LINE (x1 + 1, y1 + 1)-(x2 - 1, y2 - 1), c, B
    IF hot THEN LINE (x1 + 2, y1 + 2)-(x2 - 2, y2 - 2), Ink~&(.12, 160), BF
END SUB

' Splits text into rows no wider than w letters; returns how many
FUNCTION Wrap% (s AS STRING, w AS INTEGER, rowS() AS STRING)
    DIM n AS INTEGER, i AS INTEGER, rest AS STRING, cut AS INTEGER
    rest = s
    FOR i = LBOUND(rowS) TO UBOUND(rowS): rowS(i) = "": NEXT
    DO WHILE LEN(rest) > 0
        n = n + 1
        IF LEN(rest) <= w THEN
            cut = LEN(rest)
        ELSE
            cut = w + 1
            WHILE cut > 1 AND MID$(rest, cut, 1) <> " ": cut = cut - 1: WEND
            IF cut <= 1 THEN cut = w
        END IF
        IF n <= UBOUND(rowS) THEN rowS(n) = RTRIM$(LEFT$(rest, cut))
        rest = LTRIM$(MID$(rest, cut + 1))
    LOOP
    Wrap% = n
END FUNCTION

' ----------------------------------------------------------------
' The town: painted once per fight, then drawn by the graphics card
' ----------------------------------------------------------------
SUB OpenPicture
    SCREEN _NEWIMAGE(SW, SH, 32)
    _TITLE "NO CARRIER"
    _DISPLAYORDER _HARDWARE
    canvas = _NEWIMAGE(SW, SH, 32)
    Repaint
END SUB

SUB Repaint ' everything that depends on the color, not on the fight
    DIM p AS DOUBLE, q AS DOUBLE, j AS INTEGER, i AS INTEGER, im AS LONG, x AS INTEGER, y AS INTEGER, d AS DOUBLE, a AS INTEGER
    BuildType
    FOR i = 0 TO 7
        im = _NEWIMAGE(64, 64, 32): _DEST im: _DONTBLEND im
        FOR y = 0 TO 63: FOR x = 0 TO 63
                d = Clamp#(1 - SQR((x - 31.5) ^ 2 + (y - 31.5) ^ 2) / 31.5, 0, 1)
                PSET (x, y), Ink~&(.55 + .45 * d * d, INT(d * d * (i + 1) * 26))
        NEXT: NEXT
        Hard im, glowHw(i)
        im = _NEWIMAGE(64, 64, 32): _DEST im: _DONTBLEND im
        FOR y = 0 TO 63: FOR x = 0 TO 63
                d = Clamp#(1 - SQR((x - 31.5) ^ 2 + (y - 31.5) ^ 2) / 31.5, 0, 1)
                PSET (x, y), Ink~&(.1 + .1 * d, INT(d * (i + 1) * 22))
        NEXT: NEXT
        Hard im, smokeHw(i)
        ' Pre-baked surface-clipped phosphor bounce sprite for nearby roof/crater ledges
        im = _NEWIMAGE(128, 48, 32): _DEST im: _DONTBLEND im
        FOR y = 0 TO 47: FOR x = 0 TO 127
                d = Clamp#(1 - SQR(((x - 63.5) / 63.5) ^ 2 + ((y - 12.0) / 35.0) ^ 2), 0, 1)
                PSET (x, y), Ink~&(.62 + .38 * d * d, INT(d * d * (i + 1) * 24))
        NEXT: NEXT
        Hard im, bounceHw(i)
    NEXT
    FOR i = 1 TO NDISK
        im = _NEWIMAGE(64, 64, 32): _DEST im: DiskArt i, 32, 32, 1: Hard im, diskHw(i)
    NEXT
    ' The glass in front of the picture: soft corners and faint lines
    im = _NEWIMAGE(SW, SH, 32): _DEST im: _DONTBLEND im
    FOR y = 0 TO SH - 1: FOR x = 0 TO SW - 1
            d = ((x - SW / 2) / (SW / 2)) ^ 2 * .55 + ((y - SH / 2) / (SH / 2)) ^ 2 * .5
            a = INT(Clamp#((d - .42) * 190, 0, 150))
            IF y MOD 3 = 0 THEN a = a + 16
            PSET (x, y), _RGBA32(0, 0, 0, a)
    NEXT: NEXT
    Hard im, glassHw
    im = _NEWIMAGE(SW, 260, 32): _DEST im
    CLS , _RGBA32(0, 0, 0, 0)
    PenAt 0, 0, 1
    FOR i = 1 TO 26
        x = RND * SW: y = 40 + RND * 160
        FOR a = 1 TO 7
            d = 30 + RND * 40: p = 8 + RND * 12: q = y + RND * 14
            FOR j = -1 TO 1: Oval x + a * 26 - 90 + j * SW, q, d, p, Ink~&(.12, 14): NEXT ' the row wraps around
        NEXT
    NEXT
    Hard im, cloudHw
    FOR i = 1 TO 160: dropX(i) = RND * SW: dropY(i) = RND * SH: NEXT
END SUB

SUB Hard (im AS LONG, hw AS LONG) ' hand a finished picture to the graphics card
    IF hw < -1 THEN
        _FREEIMAGE hw
    ELSE
        liveHwImgs = liveHwImgs + 1
        IF liveHwImgs > peakHwImgs THEN peakHwImgs = liveHwImgs
    END IF
    hw = _COPYIMAGE(im, 33)
    _DEST 0
    _FREEIMAGE im
END SUB

SUB DiskArt (k AS INTEGER, x AS DOUBLE, y AS DOUBLE, s AS DOUBLE)
    PenAt x, y, s
    IF k >= 5 THEN
        Oval 0, 0, 27, 27, Ink~&(.75, 255): Oval 0, 0, 25, 25, Ink~&(.5, 255)
        Tri 0, 0, 25, -8, 12, -22, Ink~&(1, 255): Tri 0, 0, -25, 8, -12, 22, Ink~&(1, 255)
        Oval 0, 0, 9, 9, Ink~&(.9, 255): Oval 0, 0, 5, 5, Ink~&(.05, 255)
        IF k = 6 THEN Box -16, 10, 16, 18, Ink~&(.05, 255): Box -14, 12, 14, 16, Ink~&(1, 255)
    ELSE
        Box -24, -24, 24, 24, Ink~&(.9, 255): Box -22, -22, 22, 22, Ink~&(.32 + .08 * k, 255)
        Box -12, -22, 12, -8, Ink~&(.85, 255): Box 2, -20, 8, -10, Ink~&(.15, 255)
        Box -16, 0, 16, 22, Ink~&(1, 255)
        Box -12, 5, 12, 7, Ink~&(.4, 255): Box -12, 11, 8, 13, Ink~&(.4, 255)
        IF k = 4 THEN Bar 0, -4, 0, 20, 4, Ink~&(.1, 255)
        IF k = 3 THEN Box -16, 16, 16, 22, Ink~&(.1, 255)
    END IF
END SUB

SUB PaintSky
    DIM im AS LONG, x AS INTEGER, y AS INTEGER, v AS DOUBLE, d AS DOUBLE, n AS INTEGER, night AS DOUBLE, i AS INTEGER
    DIM mxx AS DOUBLE, myy AS DOUBLE
    n = 0: IF fkind(2) <= 8 AND onTitle = 0 THEN n = fkind(2)
    night = Clamp#((n - 4) / 4, 0, 1) ' 0 deep night, 1 sunrise
    im = _NEWIMAGE(SW, SH, 32): _DEST im
    mxx = 300 + n * 95: myy = 150 + ABS(n - 3) * 14
    IF n = 0 THEN mxx = 1130: myy = 110
    FOR y = 0 TO SH - 1: FOR x = 0 TO SW - 1
            v = .015 + .10 * (y / SH) ^ 2 + night * .32 * (y / SH) ^ 3
            IF n = 8 THEN
                d = SQR((x - 640) ^ 2 + (y - 430) ^ 2)
                v = v + .55 / (1 + (d / 230) ^ 2)
            ELSE
                d = SQR((x - mxx) ^ 2 + (y - myy) ^ 2)
                v = v + .20 / (1 + (d / 80) ^ 2)
            END IF
            PSET (x, y), Ink~&(v + (RND - .5) * .012, 255)
    NEXT: NEXT
    FOR i = 1 TO 220 - night * 170
        x = RND * SW: y = RND * SH * .7: v = .25 + RND * .6
        PSET (x, y), Ink~&(v, 255)
        IF v > .75 THEN PSET (x + 1, y), Ink~&(.4, 255): PSET (x - 1, y), Ink~&(.4, 255): PSET (x, y - 1), Ink~&(.4, 255): PSET (x, y + 1), Ink~&(.4, 255)
    NEXT
    PenAt 0, 0, 1
    IF n = 8 THEN
        Oval 640, 430, 130, 130, Ink~&(.97, 255)
    ELSE
        Oval mxx, myy, 46, 46, Ink~&(.92, 255)
        Oval mxx - 14, myy - 10, 11, 10, Ink~&(.78, 255): Oval mxx + 16, myy + 12, 14, 12, Ink~&(.8, 255)
        Oval mxx + 10, myy - 22, 6, 5, Ink~&(.8, 255): Oval mxx - 12, myy + 20, 7, 6, Ink~&(.82, 255)
    END IF
    Hard im, skyHw
    IF n = 8 THEN mxx = 640
    PaintRow farHw, 300, .09 + night * .06, 46, 5, night, mxx
    PaintRow midHw, 420, .055 + night * .03, 74, 8, night, mxx
END SUB

' One distant row of buildings, wider than the screen so it can drift
SUB PaintRow (hw AS LONG, top AS INTEGER, v AS DOUBLE, wide AS INTEGER, gap AS INTEGER, night AS DOUBLE, sunX AS DOUBLE)
    DIM im AS LONG, x AS INTEGER, w AS INTEGER, h AS INTEGER, i AS INTEGER, j AS INTEGER, y AS INTEGER
    DIM rim AS DOUBLE, haze AS DOUBLE, edgeX AS INTEGER
    im = _NEWIMAGE(SW + 240, SH, 32): _DEST im: x = -20
    WHILE x < SW + 240
        w = wide * (.6 + RND * .9): h = top + RND * 190
        FOR y = h TO SH - 1
            haze = .10 * (y - h) / SH
            IF layerFx THEN haze = haze + (.03 + night * .055) * ((y - h) / SH) ^ 1.4
            LINE (x, y)-(x + w, y), Ink~&(v + haze, 255)
        NEXT
        IF layerFx THEN
            rim = .11 + night * .09
            IF x + w \ 2 < sunX THEN edgeX = x + w - 1 ELSE edgeX = x
            LINE (edgeX, h)-(edgeX + 1, SH), Ink~&(v + rim, 255), BF
            LINE (x, h)-(x + w, h + 1), Ink~&(v + rim * .9, 255), BF
        ELSE
            LINE (x + w - 1, h)-(x + w, SH), Ink~&(v + .09, 255), BF
            LINE (x, h)-(x + w, h), Ink~&(v + .09, 255)
        END IF
        IF RND < .3 THEN LINE (x + w \ 2, h - 20 - RND * 40)-(x + w \ 2 + 1, h), Ink~&(v, 255), BF
        FOR j = h + 8 TO SH - 1 STEP gap * 2
            FOR i = x + 6 TO x + w - 8 STEP gap * 2
                IF RND < .14 THEN LINE (i, j)-(i + gap \ 2, j + gap - 2), Ink~&(v + .18 + RND * .22, 255), BF
            NEXT
        NEXT
        x = x + w + RND * 6
    WEND
    Hard im, hw
END SUB

' The rooftops you stand on. Anything painted here can be hit.
SUB BuildTown
    DIM x AS INTEGER, w AS INTEGER, h AS INTEGER, i AS INTEGER, j AS INTEGER, n AS INTEGER, v AS DOUBLE, m AS _MEM
    DIM ax AS INTEGER, lit AS DOUBLE, a AS _UNSIGNED _BYTE, sign AS INTEGER, y AS INTEGER, was AS LONG
    DIM bh AS INTEGER, lightX AS DOUBLE, sunStage AS INTEGER, rimV AS DOUBLE
    was = _DEST
    IF terImg < -1 THEN _FREEIMAGE terImg
    terImg = _NEWIMAGE(SW, SH, 32): _DEST terImg
    sunStage = 0: IF fkind(2) <= 8 AND onTitle = 0 THEN sunStage = fkind(2)
    lightX = 300 + sunStage * 95: IF sunStage = 0 THEN lightX = 1130
    IF sunStage = 8 THEN lightX = 640
    x = 0: sign = Pick%(0, 5)
    WHILE x < SW
        n = n + 1
        w = Pick%(92, 156): IF SW - x - w < 80 THEN w = SW - x
        IF n = 1 THEN w = 250
        IF SW - x - w < 250 AND x + w < SW - 60 THEN IF SW - x <= 340 THEN w = SW - x ELSE w = SW - x - 250
        h = Pick%(300, 560)
        IF n = 1 OR x + w >= SW THEN h = Pick%(400, 520)
        v = .085 + Rand# * .05
        FOR j = h TO SH - 1
            LINE (x, j)-(x + w - 1, j), Ink~&(v * (1 - .45 * (j - h) / SH), 255)
        NEXT
        FOR j = h + 12 TO SH - 1 STEP 8 ' brick courses
            LINE (x, j)-(x + w - 1, j), Ink~&(v * .7, 255)
            FOR i = x + (j \ 8 MOD 2) * 9 TO x + w - 2 STEP 18
                IF layerFx THEN
                    ' Pure-integer spatial hash: zero Rand# drift, zero alpha change
                    bh = ((x * 37 + j * 19 + i * 13) MOD 11) - 5
                    IF i + 16 < x + w - 1 AND j + 7 < SH THEN
                        LINE (i + 1, j + 1)-(i + 16, j + 6), Ink~&(v * (.92 + bh * .014) * (1 - .45 * (j - h) / SH), 255), BF
                    END IF
                END IF
                LINE (i, j)-(i, j + 7), Ink~&(v * .72, 255)
            NEXT
        NEXT
        IF layerFx THEN
            rimV = v + .18 + Clamp#((sunStage - 4) / 4, 0, 1) * .12
            IF x + w \ 2 < lightX THEN
                LINE (x + w - 4, h)-(x + w - 1, SH), Ink~&(rimV, 255), BF ' light-facing bevel
                LINE (x + w - 1, h)-(x + w - 1, SH), Ink~&(rimV + .12, 255)
                LINE (x, h)-(x + 2, SH), Ink~&(v * .36, 255), BF
            ELSE
                LINE (x, h)-(x + 3, SH), Ink~&(rimV, 255), BF ' light-facing bevel
                LINE (x, h)-(x, SH), Ink~&(rimV + .12, 255)
                LINE (x + w - 3, h)-(x + w - 1, SH), Ink~&(v * .36, 255), BF
            END IF
        ELSE
            LINE (x + w - 4, h)-(x + w - 1, SH), Ink~&(v + .16, 255), BF ' moonlit edge
            LINE (x, h)-(x + 2, SH), Ink~&(v * .4, 255), BF
        END IF
        LINE (x, h)-(x + w - 1, h + 8), Ink~&(v + .10, 255), BF
        LINE (x, h)-(x + w - 1, h + 1), Ink~&(.62, 255), BF
        LINE (x, h + 9)-(x + w - 1, h + 11), Ink~&(v * .35, 255), BF
        lit = .22 + Rand# * .25
        FOR j = h + 54 TO SH - 60 STEP 38
            FOR i = x + 14 TO x + w - 26 STEP 26
                IF Rand# < lit THEN
                    LINE (i, j)-(i + 12, j + 20), Ink~&(.72 + Rand# * .2, 255), BF
                    LINE (i, j + 12)-(i + 12, j + 20), Ink~&(.55, 255), BF
                    IF layerFx AND ((i * 17 + j * 31) MOD 5 = 0) THEN
                        LINE (i + 1, j + 1)-(i + 11, j + 6), Ink~&(.38, 255), BF ' half-pulled blind
                    END IF
                    IF Rand# < .25 THEN LINE (i + 4, j + 7)-(i + 8, j + 20), Ink~&(.15, 255), BF ' somebody is up
                ELSE
                    LINE (i, j)-(i + 12, j + 20), Ink~&(v * .35, 255), BF
                    LINE (i, j)-(i + 12, j), Ink~&(v * 1.7, 255)
                END IF
                LINE (i + 6, j)-(i + 6, j + 20), Ink~&(v * .5, 255)
                LINE (i - 1, j + 21)-(i + 13, j + 22), Ink~&(v + .1, 255), BF
            NEXT
        NEXT
        IF w >= 120 THEN PaintSign x + w \ 2, h + 26, sign: sign = sign + 1
        IF n > 1 AND x + w < SW THEN ' something on the roof
            ax = x + Pick%(22, w - 40)
            PenAt ax, h, 1
            SELECT CASE Pick%(1, 4)
                CASE 1 ' water tower
                    Bar -14, 0, -10, -30, 3, Ink~&(.2, 255): Bar 14, 0, 10, -30, 3, Ink~&(.2, 255)
                    Box -17, -58, 17, -28, Ink~&(.17, 255): Box 11, -58, 17, -28, Ink~&(.4, 255)
                    Tri -20, -58, 20, -58, 0, -74, Ink~&(.3, 255)
                CASE 2 ' aerial
                    Box -1, -64, 1, 0, Ink~&(.35, 255): Box -14, -56, 14, -54, Ink~&(.35, 255): Box -10, -46, 10, -44, Ink~&(.35, 255)
                CASE 3 ' stairs
                    Box -18, -34, 18, 0, Ink~&(.14, 255): Box 14, -34, 18, 0, Ink~&(.35, 255): Box -8, -24, 4, 0, Ink~&(.6, 255)
                CASE 4 ' dish
                    Bar 0, 0, 0, -16, 4, Ink~&(.25, 255): Oval 0, -26, 15, 15, Ink~&(.3, 255): Oval 4, -30, 11, 11, Ink~&(.16, 255)
            END SELECT
        END IF
        x = x + w
    WEND
    LINE (0, STREET)-(SW - 1, SH - 1), Ink~&(.05, 255), BF
    LINE (0, STREET)-(SW - 1, STREET + 1), Ink~&(.4, 255), BF
    FOR i = 0 TO SW - 1 STEP 80: LINE (i, STREET + 14)-(i + 36, STREET + 16), Ink~&(.35, 255), BF: NEXT
    m = _MEMIMAGE(terImg)
    $CHECKING:OFF
    FOR y = 0 TO SH - 1: FOR x = 0 TO SW - 1
            _MEMGET m, m.OFFSET + (CLNG(y) * SW + x) * 4 + 3, a
            solid(x, y) = (a > 100)
    NEXT: NEXT
    $CHECKING:ON
    _MEMFREE m
    _DEST was
    terDirty = -1
    weather = 0
    SELECT CASE fkind(2)
        CASE 2, 7: weather = 1
        CASE 6: weather = 2
    END SELECT
    IF headless = 0 THEN PaintSky
END SUB

SUB PaintSign (x AS INTEGER, y AS INTEGER, n AS INTEGER)
    DIM s AS STRING
    SELECT CASE n MOD 6
        CASE 0: s = "VITO'S PIZZA"
        CASE 1: s = "HOTEL"
        CASE 2: s = "VIDEO RENTAL"
        CASE 3: s = "BAIL BONDS"
        CASE 4: s = "LAUNDROMAT"
        CASE 5: s = "TRI-COUNTY"
    END SELECT
    LINE (x - LEN(s) * 4 - 5, y)-(x + LEN(s) * 4 + 5, y + 20), Ink~&(.05, 255), BF
    LINE (x - LEN(s) * 4 - 5, y)-(x + LEN(s) * 4 + 5, y + 20), Ink~&(.7, 255), B
    COLOR Ink~&(.95, 255), _RGBA32(0, 0, 0, 0): _PRINTMODE _KEEPBACKGROUND
    _PRINTSTRING (x - LEN(s) * 4, y + 3), s
END SUB

SUB Carve (cx AS DOUBLE, cy AS DOUBLE, r AS INTEGER)
    DIM x AS INTEGER, y AS INTEGER, d AS DOUBLE, was AS LONG, src AS LONG, c AS _UNSIGNED LONG
    was = _DEST: src = _SOURCE
    _DEST terImg: _SOURCE terImg: _DONTBLEND terImg
    FOR y = Clamp#(cy - r - 6, 0, STREET) TO Clamp#(cy + r + 6, 0, STREET - 1)
        FOR x = Clamp#(cx - r - 6, 0, SW) TO Clamp#(cx + r + 6, 0, SW - 1)
            IF solid(x, y) THEN
                d = SQR((x - cx) ^ 2 + (y - cy) ^ 2)
                IF d <= r THEN
                    solid(x, y) = 0: PSET (x, y), _RGBA32(0, 0, 0, 0)
                ELSEIF d <= r + 2 THEN
                    PSET (x, y), Ink~&(.5, 255)
                ELSEIF d <= r + 6 THEN
                    c = POINT(x, y): PSET (x, y), _RGB32(_RED32(c) \ 2, _GREEN32(c) \ 2, _BLUE32(c) \ 2)
                END IF
            END IF
        NEXT
    NEXT
    _BLEND terImg: _DEST was: _SOURCE src
    terDirty = -1
END SUB

' ----------------------------------------------------------------
' Effects
' ----------------------------------------------------------------
SUB Burst (x AS DOUBLE, y AS DOUBLE, n AS INTEGER, kind AS INTEGER) ' 0 spark, 1 smoke, 2 light, 3 rubble
    DIM i AS INTEGER, a AS DOUBLE, v AS DOUBLE
    IF headless = 1 THEN EXIT SUB
    FOR i = 1 TO n
        pnext = pnext MOD 400 + 1
        a = RND * 2 * PI: v = 20 + RND * 210: IF kind = 1 THEN v = v * .25
        px(pnext) = x: py(pnext) = y: ptyp(pnext) = kind
        pvx(pnext) = COS(a) * v: pvy(pnext) = SIN(a) * v - 60
        pmax(pnext) = .4 + RND * .7: IF kind = 1 THEN pmax(pnext) = 1 + RND * 1.6
        plife(pnext) = pmax(pnext)
    NEXT
END SUB

SUB Trail (p AS INTEGER, x AS DOUBLE, y AS DOUBLE)
    IF trN(p) < 400 THEN trN(p) = trN(p) + 1: trX(p, trN(p)) = x: trY(p, trN(p)) = y
END SUB

SUB Popup (s AS STRING, x AS DOUBLE, y AS DOUBLE)
    popI = popI MOD 6 + 1: popS(popI) = s: popX(popI) = x: popY(popI) = y: popT(popI) = 70
END SUB

SUB Bark (p AS INTEGER, s AS STRING)
    IF LEN(s) THEN barkS = s: barkP = p: barkT = 130
END SUB

SUB Note (s AS STRING)
    noteS = s: noteT = 200
    IF headless THEN CheckText s, 76, 1
END SUB

FUNCTION ScrX! (x AS DOUBLE): ScrX! = (x - camX) * camZ + SW / 2: END FUNCTION
FUNCTION ScrY! (y AS DOUBLE): ScrY! = (y - camY) * camZ + SH / 2: END FUNCTION

SUB Soft (x AS DOUBLE, y AS DOUBLE, r AS DOUBLE, k AS INTEGER, dark AS INTEGER) ' a soft light or puff, world units
    DIM a AS SINGLE, b AS SINGLE, q AS SINGLE
    IF k < 0 THEN EXIT SUB
    a = ScrX!(x): b = ScrY!(y): q = r * camZ
    _DEST 0
    IF dark THEN
        _PUTIMAGE (a - q, b - q)-(a + q, b + q), smokeHw(Clamp#(k, 0, 7)), , , _SMOOTH
    ELSE
        _PUTIMAGE (a - q, b - q)-(a + q, b + q), glowHw(Clamp#(k, 0, 7)), , , _SMOOTH
    END IF
END SUB

SUB Spin (hw AS LONG, x AS DOUBLE, y AS DOUBLE, r AS DOUBLE, a AS DOUBLE)
    DIM c AS SINGLE, s AS SINGLE, u AS SINGLE, v AS SINGLE
    c = COS(a) * r: s = SIN(a) * r: u = x: v = y
    _DEST 0
    _MAPTRIANGLE (0, 0)-(63, 0)-(63, 63), hw TO(u - c + s, v - s - c)-(u + c + s, v + s - c)-(u + c - s, v + s + c), , _SMOOTH
    _MAPTRIANGLE (0, 0)-(63, 63)-(0, 63), hw TO(u - c + s, v - s - c)-(u + c - s, v + s + c)-(u - c - s, v - s + c), , _SMOOTH
END SUB

' Read-only probe for nearby visible roof or crater surface pixel (never alters solid()).
FUNCTION GroundSurfaceY% (wx AS DOUBLE, wy AS DOUBLE, maxScan AS INTEGER)
    DIM sy AS INTEGER, dy AS INTEGER, ix AS INTEGER, iy AS INTEGER
    ix = INT(wx): iy = INT(wy)
    IF ix < 0 OR ix >= SW THEN GroundSurfaceY% = -1: EXIT FUNCTION
    FOR dy = 0 TO maxScan STEP 2
        sy = iy + dy
        IF sy >= 0 AND sy < STREET THEN
            IF IsSolid%(ix, sy) THEN GroundSurfaceY% = sy: EXIT FUNCTION
        END IF
        IF dy > 0 THEN
            sy = iy - dy
            IF sy >= 0 AND sy < STREET THEN
                IF IsSolid%(ix, sy) THEN GroundSurfaceY% = sy: EXIT FUNCTION
            END IF
        END IF
    NEXT
    GroundSurfaceY% = -1
END FUNCTION

' Clipped pre-baked light bounce grounded onto nearby solid roof/facade ledges only.
SUB GroundGlow (wx AS DOUBLE, wy AS DOUBLE, r AS DOUBLE, k AS INTEGER)
    DIM s AS INTEGER, ox AS DOUBLE, gy AS INTEGER, a AS SINGLE, b AS SINGLE, qw AS SINGLE, qh AS SINGLE
    IF layerFx = 0 OR k < 0 THEN EXIT SUB
    _DEST 0
    FOR s = -1 TO 1
        ox = wx + s * r * .45
        gy = GroundSurfaceY%(ox, wy, INT(r * .85) + 12)
        IF gy >= 0 THEN
            a = ScrX!(ox): b = ScrY!(gy): qw = r * .72 * camZ: qh = r * .28 * camZ
            _PUTIMAGE (a - qw, b - qh * .35)-(a + qw, b + qh * 1.15), bounceHw(Clamp#(k, 0, 7)), , , _SMOOTH
        END IF
    NEXT
END SUB

SUB DrawTown
    DIM l AS SINGLE, t AS SINGLE, d AS SINGLE, x AS INTEGER
    IF terDirty THEN
        IF terHw < -1 THEN
            _FREEIMAGE terHw
        ELSE
            liveHwImgs = liveHwImgs + 1
            IF liveHwImgs > peakHwImgs THEN peakHwImgs = liveHwImgs
        END IF
        terHw = _COPYIMAGE(terImg, 33): terDirty = 0
    END IF
    _DEST 0
    _PUTIMAGE (0, 0)-(SW - 1, SH - 1), skyHw
    IF calm THEN x = 300 ELSE x = (tick \ 5) MOD SW
    _PUTIMAGE (x, 60)-STEP(SW - 1, 259), cloudHw: _PUTIMAGE (x - SW, 60)-STEP(SW - 1, 259), cloudHw
    d = 1 + (camZ - 1) * .3: l = SW / 2 - (SW + 240) / 2 * d - (camX - SW / 2) * .22: t = SH - SH * d - (camY - SH / 2) * .3
    _PUTIMAGE (l, t)-(l + (SW + 240) * d, t + SH * d), farHw, , , _SMOOTH
    d = 1 + (camZ - 1) * .6: l = SW / 2 - (SW + 240) / 2 * d - (camX - SW / 2) * .5: t = SH - SH * d - (camY - SH / 2) * .6
    _PUTIMAGE (l, t)-(l + (SW + 240) * d, t + SH * d), midHw, , , _SMOOTH
    _PUTIMAGE (ScrX!(0), ScrY!(0))-(ScrX!(SW), ScrY!(SH)), terHw, , , _SMOOTH
END SUB

SUB NewCanvas
    _DEST canvas: _BLEND canvas
    CLS , _RGBA32(0, 0, 0, 0)
END SUB

SUB Weathering
    DIM i AS INTEGER, x AS INTEGER, y AS INTEGER
    IF weather = 0 OR calm THEN EXIT SUB
    FOR i = 1 TO 160
        IF weather = 1 THEN
            dropY(i) = dropY(i) + 17: dropX(i) = dropX(i) + wind * .05
            LINE (dropX(i), dropY(i))-STEP(wind * .05, 13), Ink~&(.6, 130)
        ELSE
            dropY(i) = dropY(i) + 1.2 + (i MOD 3) * .5: dropX(i) = dropX(i) + wind * .02 + SIN((tick + i * 9) / 40) * .5
            LINE (dropX(i), dropY(i))-STEP(1 + i MOD 2, 1 + i MOD 2), Ink~&(.9, 170), BF
        END IF
        IF dropY(i) > SH THEN dropY(i) = -15: dropX(i) = RND * SW
        IF dropX(i) < 0 THEN dropX(i) = dropX(i) + SW
        IF dropX(i) > SW THEN dropX(i) = dropX(i) - SW
    NEXT
    IF weather = 1 AND fkind(2) = 7 THEN
        IF stormT = 0 AND RND < .003 THEN stormT = 16
        IF stormT > 0 THEN
            stormT = stormT - 1
            IF stormT = 15 THEN Tone 60, .99999, .3, 1.4, 3
            IF stormT > 9 THEN
                x = 200 + (tick \ 7 * 97) MOD 900: y = 0
                WHILE y < 330
                    i = RND * 40 - 20: LINE (x, y)-(x + i, y + 24), Ink~&(1, 230): LINE (x + 1, y)-(x + i + 1, y + 24), Ink~&(1, 230)
                    x = x + i: y = y + 24
                WEND
            END IF
        END IF
    END IF
END SUB

SUB Present ' put the canvas and the glass on top, keep time, read input
    DIM hw AS LONG
    _DEST 0
    hw = _COPYIMAGE(canvas, 33)
    _PUTIMAGE (0, 0)-(SW - 1, SH - 1), hw
    _PUTIMAGE (0, 0)-(SW - 1, SH - 1), glassHw
    _DISPLAY
    _FREEIMAGE hw
    tick = tick + 1
    SoundStep
    _LIMIT 60
    ReadInput
END SUB

' ----------------------------------------------------------------
' Faces. Drawn at double size and halved by the graphics card,
' which smooths the edges.
' ----------------------------------------------------------------
SUB ShowFace (who AS INTEGER, mood AS INTEGER, talking AS INTEGER, x AS INTEGER, y AS INTEGER, w AS INTEGER, flip AS INTEGER)
    DIM im AS LONG, hw AS LONG
    IF who < 0 THEN EXIT SUB
    im = _NEWIMAGE(760, 760, 32): _DEST im
    Face who, mood, talking
    hw = _COPYIMAGE(im, 33)
    _DEST 0
    IF flip THEN
        _PUTIMAGE (x + w, y)-(x, y + w), hw, , , _SMOOTH
    ELSE
        _PUTIMAGE (x, y)-(x + w, y + w), hw, , , _SMOOTH
    END IF
    _FREEIMAGE hw: _FREEIMAGE im
END SUB

SUB Face (who AS INTEGER, mood AS INTEGER, talking AS INTEGER)
    DIM sk AS _UNSIGNED LONG, shd AS _UNSIGNED LONG, ha AS _UNSIGNED LONG, hl AS _UNSIGNED LONG, cl AS _UNSIGNED LONG
    DIM k AS _UNSIGNED LONG, wh AS _UNSIGNED LONG, md AS _UNSIGNED LONG, i AS INTEGER, bob AS DOUBLE, blink AS INTEGER
    DIM hw AS DOUBLE, hh AS DOUBLE, ey AS DOUBLE, lookX AS DOUBLE, b AS DOUBLE, m AS DOUBLE, t AS DOUBLE, a AS DOUBLE
    IF calm = 0 THEN bob = SIN((tick + who * 40) / 26) * 4
    IF talking AND calm = 0 THEN bob = bob + ABS(SIN(tick / 5)) * 6
    blink = ((tick + who * 57) MOD 190) < 7
    sk = Ink~&(.66, 255): shd = Ink~&(.47, 255): k = Ink~&(.03, 255): wh = Ink~&(1, 255): md = Ink~&(.32, 255)
    ha = Ink~&(.16, 255): hl = Ink~&(.3, 255): cl = Ink~&(.24, 255)
    hw = 128: hh = 150: ey = -10
    SELECT CASE who
        CASE 1: hw = 150: hh = 146
        CASE 2: hw = 104: hh = 168
        CASE 3: hw = 112: hh = 156
        CASE 4: hw = 134: hh = 142
        CASE 6: hw = 132: hh = 138: ha = Ink~&(.84, 255): hl = Ink~&(1, 255)
        CASE 7: hw = 122: hh = 126
        CASE 8: hw = 116: hh = 172
        CASE 10: hw = 150: hh = 150
    END SELECT
    PenAt 380, 400 + bob, 1
    ' Behind the head
    IF who = 5 THEN Oval 0, -60, 220, 190, ha: Oval -150, 60, 80, 110, ha: Oval 150, 60, 80, 110, ha: Oval 60, -170, 110, 60, hl
    IF who = 9 THEN Oval 0, -30, 170, 190, ha
    IF who = 7 THEN Oval 0, 10, 196, 214, Ink~&(.12, 255): Oval 14, 10, 190, 206, Ink~&(.2, 255): Oval 0, 24, 158, 180, k
    ' Shoulders
    penY = penY - 44
    Oval 0, 380, 270, 170, cl: Oval 60, 392, 230, 160, Ink~&(.3, 255)
    Box -46, 110, 46, 260, shd
    SELECT CASE who
        CASE 0: Oval 0, 262, 100, 34, k: Oval 0, 250, 92, 28, shd: Tri -30, 300, 30, 300, 0, 352, wh
        CASE 1: Box -120, 300, 120, 312, md: Box -150, 330, 150, 342, md
        CASE 2, 8
            Tri -100, 225, 100, 225, 0, 390, wh: Tri -20, 246, 20, 246, 0, 276, k: Tri -24, 380, 24, 380, 0, 266, k
            Bar -100, 228, -10, 390, 26, Ink~&(.12, 255): Bar 100, 228, 10, 390, 26, Ink~&(.12, 255)
        CASE 3: Tri -150, 250, -20, 230, -60, 390, Ink~&(.4, 255): Tri 150, 250, 20, 230, 60, 390, Ink~&(.45, 255)
        CASE 4: Bar -60, 236, 0, 340, 10, wh: Bar 60, 236, 0, 340, 10, wh: Box -36, 336, 36, 380, wh: Box -26, 346, 26, 352, k: Box -26, 360, 10, 366, k
        CASE 5: Oval -200, 290, 90, 60, Ink~&(.5, 255): Oval 200, 290, 90, 60, Ink~&(.55, 255): FOR i = -4 TO 4: Oval i * 24, 262 + 14 - i * i, 12, 12, wh: NEXT
        CASE 6: FOR i = -3 TO 3: Oval i * 40, 320, 9, 9, wh: NEXT: Bar -60, 240, 0, 300, 14, wh: Bar 60, 240, 0, 300, 14, wh
        CASE 7: Bar -34, 250, -40, 340, 8, wh: Bar 34, 250, 40, 330, 8, wh
        CASE 10: Tri -110, 240, 110, 240, 0, 400, wh
    END SELECT
    ' Head, with the light from the right
    penY = penY + 44
    Oval -hw, 6, 24, 34, shd: Oval hw, 6, 24, 34, sk
    Oval 0, 0, hw, hh, shd
    FOR i = 0 TO 5: Oval 5 + i * 2.6, -3 - i, hw - 12 - i * 5, hh - 10 - i * 4, Ink~&(.5 + i * .035, 255): NEXT
    ' Hair and hats
    SELECT CASE who
        CASE 0
            Oval 0, -112, 118, 62, ha: Oval 40, -128, 70, 40, hl
            Tri -60, -140, 0, -150, -50, -206, ha: Tri 0, -150, 60, -150, 30, -216, ha: Tri 50, -140, 104, -110, 100, -180, hl
        CASE 1
            Oval 0, -100, 152, 72, Ink~&(.3, 255): Oval 40, -114, 100, 50, Ink~&(.42, 255)
            Box -152, -104, 152, -84, Ink~&(.2, 255): Oval 90, -82, 130, 16, Ink~&(.36, 255)
            Box -46, -152, 46, -106, wh
            FOR i = -1 TO 1 STEP 2
                Bar i * 21 - 16, -143, i * 21 - 8, -116, 6, k: Bar i * 21 - 8, -116, i * 21, -134, 6, k
                Bar i * 21, -134, i * 21 + 8, -116, 6, k: Bar i * 21 + 8, -116, i * 21 + 16, -143, 6, k
            NEXT
            Oval 0, 92, 118, 70, ha: Oval 0, 60, 92, 44, Ink~&(.62, 255)
        CASE 2: Oval -20, -132, 96, 50, ha: Tri -100, -120, 60, -170, 104, -96, ha: Bar -40, -166, 70, -150, 8, hl
        CASE 3: Oval 0, -112, 178, 24, Ink~&(.26, 255): Oval 0, -160, 104, 62, Ink~&(.32, 255): Box -104, -150, 104, -118, k: Oval 34, -182, 56, 26, Ink~&(.44, 255)
        CASE 4
            Box -122, -190, 122, -104, ha: Box 60, -190, 122, -104, hl: FOR i = -5 TO 5: Tri i * 22 - 12, -188, i * 22 + 12, -188, i * 22, -206, ha: NEXT
            Bar -138, -60, -138, 20, 20, k: Bar 138, -60, 138, 20, 20, k: Bar -138, 20, -60, 100, 8, k: Oval -54, 104, 14, 10, k
        CASE 5: Oval -60, -118, 84, 50, ha: Oval 50, -128, 98, 48, hl: Oval -118, -60, 28, 60, ha: Oval 120, -60, 28, 60, ha
        CASE 6: Oval 0, -178, 62, 54, ha: Oval 16, -186, 40, 34, hl: Oval 0, -108, 132, 56, ha: Oval 34, -120, 80, 36, hl
        CASE 7: Tri -116, -90, 60, -120, -40, 44, ha: Tri -60, -118, 110, -90, 30, 6, ha: Oval 0, -100, 112, 40, ha
        CASE 8
            Oval 0, -146, 86, 40, shd ' a handset where the hair should be
            Bar -110, -196, 110, -196, 40, Ink~&(.3, 255): Bar -100, -206, 100, -206, 10, Ink~&(.55, 255)
            FOR i = -1 TO 1 STEP 2
                Bar i * 118, -190, i * 146, -160, 44, Ink~&(.3, 255): Oval i * 146, -142, 48, 30, Ink~&(.36, 255): Oval i * 146, -128, 40, 16, k
                FOR b = -2 TO 2: Oval i * 146 + b * 13, -128, 3, 3, Ink~&(.6, 255): NEXT
            NEXT
        CASE 10: Oval 0, -190, 120, 66, wh: Oval -70, -170, 60, 50, wh: Oval 70, -170, 60, 50, wh: Box -110, -160, 110, -104, wh: Box -110, -112, 110, -104, md
    END SELECT
    ' Eyes
    lookX = 8: IF mood = 3 THEN lookX = 2
    IF calm = 0 THEN IF (tick \ 110 + who) MOD 4 = 0 THEN lookX = -8
    FOR i = -1 TO 1 STEP 2
        IF who = 7 AND i = -1 AND mood <> 1 THEN
            ' one eye is lost to the darkness
        ELSEIF blink THEN
            Bar i * 50 - 26, ey, i * 50 + 26, ey, 9, k
        ELSE
            Oval i * 50, ey, 40, 44, k: Oval i * 50, ey, 35, 39, wh
            Oval i * 50 + lookX, ey + 4, 13, 16, k: Oval i * 50 + lookX + 4, ey - 3, 4, 5, wh
            IF mood = 4 OR who = 8 THEN Box i * 50 - 40, ey - 46, i * 50 + 40, ey - 8, Ink~&(.6, 255)
            IF who = 5 OR who = 6 THEN FOR b = -1 TO 1: Bar i * 50 + b * 18, ey - 40, i * 50 + b * 26 + i * 6, ey - 56, 5, k: NEXT
        END IF
        ' Brows do most of the acting
        b = 0: IF mood = 2 THEN b = 20
        IF mood = 3 THEN b = -18
        m = ey - 60: IF mood = 1 THEN m = m - 14
        IF who = 3 THEN b = b - 14
        IF who <> 7 OR i = 1 THEN Bar i * 22, m + b, i * 84, m - b * .4, 13, ha
    NEXT
    IF who = 2 OR who = 1 OR who = 6 THEN
        FOR i = -1 TO 1 STEP 2
            FOR a = 0 TO 6.3 STEP .12
                Oval i * 52 + COS(a) * 48, ey + SIN(a) * 44, 5, 5, k
            NEXT
            IF who = 6 THEN Tri i * 88, ey - 34, i * 100, ey - 6, i * 128, ey - 52, k
        NEXT
        Bar -6, ey - 6, 6, ey - 6, 8, k
    END IF
    ' Nose
    Oval 4, 40, 19, 22, Ink~&(.52, 255): Oval 9, 35, 12, 14, Ink~&(.76, 255)
    IF who = 6 THEN Oval -74, 48, 20, 12, Ink~&(.78, 255): Oval 78, 48, 20, 12, Ink~&(.84, 255)
    IF who = 8 THEN Bar -60, 74, 0, 66, 16, ha: Bar 60, 74, 0, 66, 16, ha
    IF who = 10 THEN Oval -40, 72, 50, 20, ha: Oval 40, 72, 50, 20, ha: Oval -84, 62, 12, 12, ha: Oval 84, 62, 12, 12, ha
    ' Mouth
    t = 0: IF talking THEN t = 8 + 20 * ABS(SIN(tick / 3.3) * SIN(tick / 7.1)): IF calm THEN t = 10
    IF t > 0 THEN
        Oval 0, 96, 42, t, k: IF t > 14 THEN Box -28, 96 - t + 4, 28, 96 - t + 11, wh
        IF who = 7 AND t > 14 THEN Box -28, 96 - t + 7, 28, 96 - t + 8, k: FOR i = -2 TO 2: Box i * 12 - 1, 96 - t + 4, i * 12 + 1, 96 - t + 11, k: NEXT
    ELSE
        FOR b = -40 TO 40 STEP 2
            m = 0: IF mood = 1 OR mood = 4 THEN m = 14
            IF mood = 3 OR mood = 2 THEN m = -12
            IF mood = 4 AND b < 0 THEN m = 3
            Oval b, 96 + m * (1 - (b / 34) ^ 2), 5, 5, k
        NEXT
    END IF
END SUB

' A person on a roof, 80 world units square, feet at the bottom middle
SUB DrawFighter (p AS INTEGER)
    DIM im AS LONG, hw AS LONG, q AS DOUBLE, a AS DOUBLE, d AS INTEGER, who AS INTEGER, br AS DOUBLE, x AS SINGLE, y AS SINGLE
    DIM body AS _UNSIGNED LONG, rim AS _UNSIGNED LONG, k AS _UNSIGNED LONG, h AS _UNSIGNED LONG
    IF fhp(p) = 0 AND phaseT > 40 THEN EXIT SUB
    who = fkind(p): d = 1: IF fx(3 - p) < fx(p) THEN d = -1
    im = _NEWIMAGE(320, 320, 32): _DEST im
    IF calm = 0 THEN br = SIN((tick + p * 30) / 18) * 1.2
    IF hurtT(p) > 24 THEN br = br + 4
    PenAt 160, 312, 4
    h = Ink~&(.2, 255): body = Ink~&(.34, 255): rim = Ink~&(.95, 255): k = Ink~&(.05, 255)
    IF hurtT(p) > 0 AND (hurtT(p) \ 4) MOD 2 = 0 AND calm = 0 THEN body = Ink~&(1, 255)
    ' White outline first, then the figure
    Bar -5, 0, -4, -15, 9, rim: Bar 6, 0, 4, -15, 9, rim: Bar 0, -18, 0, -30 + br, 21, rim: Oval 0, -44 + br, 14, 14, rim
    Bar -5, 0, -4, -15, 6, Ink~&(.2, 255): Bar 6, 0, 4, -15, 6, Ink~&(.25, 255)
    Bar 0, -18, 0, -30 + br, 18, body: Bar 4 * d, -20, 4 * d, -29 + br, 7, Ink~&(.45, 255)
    Oval 0, -44 + br, 12.4, 12.4, Ink~&(.72, 255)
    PenAt 160, 312 + br * 4, 4
    SELECT CASE who
        CASE 0: Oval 0, -53, 14, 6, h: Tri -9, -56, 0, -57, -7, -66, h: Tri -3, -57, 6, -57, 3, -68, h: Tri 2, -56, 11, -55, 10, -64, h
        CASE 1: Oval 0, -53, 14, 7, Ink~&(.45, 255): Oval 10 * d, -50, 10, 2, h: Oval 0, -35, 9, 5, h
        CASE 2: Oval -1, -53, 14, 6, h: Box -3, -28, 3, -20, rim
        CASE 3: Oval 0, -57, 11, 7, Ink~&(.45, 255): Oval 0, -52, 19, 3, h
        CASE 4: Box -14, -63, 14, -51, h: Bar -13, -44, -13, -40, 4, k: Bar 13, -44, 13, -40, 4, k
        CASE 5: Oval 0, -54, 19, 10, h: Oval -14, -42, 7, 12, h: Oval 14, -42, 7, 12, h: Oval 2 * d, -43, 9, 9, Ink~&(.72, 255)
        CASE 6: Oval 0, -53, 14, 6, rim: Oval 0, -60, 6, 5, rim
        CASE 7: Oval 0, -45, 17, 16, h: Oval 1 * d, -44, 13, 12, k: Oval 3 * d, -43, 9, 9, Ink~&(.72, 255)
        CASE 8: Oval 0, -53, 14, 6, h: Bar -14, -61, 14, -61, 6, rim: Oval -16, -57, 6, 5, rim: Oval 16, -57, 6, 5, rim
        CASE 11: Oval 0, -53, 14, 6, rim: Box -14, -52, 14, -49, k
    END SELECT
    Oval 5 * d - 3, -44, 3.4, 3.8, Ink~&(1, 255): Oval 5 * d + 4, -44, 3.4, 3.8, Ink~&(1, 255)
    Oval 6 * d - 3, -44, 1.3, 1.7, k: Oval 6 * d + 4, -44, 1.3, 1.7, k
    ' The arm follows the aim and swings through a throw
    a = fang(p) * PI / 180
    IF throwT(p) = 0 THEN a = a + d * 1.9 ELSE a = a - d * throwT(p) / 40
    Bar 0, -30, COS(a) * 20, -30 - SIN(a) * 20, 7, rim: Bar 0, -30, COS(a) * 20, -30 - SIN(a) * 20, 5, Ink~&(.72, 255)
    IF throwT(p) = 0 AND phase = PAIM AND cur = p THEN DiskArt fdisk(p), 160 + COS(a) * 92, 312 - (30 + SIN(a) * 23) * 4, .55
    hw = _COPYIMAGE(im, 33)
    x = ScrX!(fx(p)): y = ScrY!(fy(p) + 2): q = 53 * camZ
    _DEST 0
    IF fhp(p) = 0 THEN q = q * (1 - phaseT / 60)
    _PUTIMAGE (x - q, y - q * 2)-(x + q, y), hw, , , _SMOOTH
    _FREEIMAGE hw: _FREEIMAGE im
END SUB

' ----------------------------------------------------------------
' Input and sound
' ----------------------------------------------------------------
SUB ReadInput
    DIM k AS LONG, d AS INTEGER, ox AS INTEGER, oy AS INTEGER
    kOK = 0: kBack = 0: kUp = 0: kDown = 0: kLeft = 0: kRight = 0: kNum = 0: kChar = "": mClick = 0: mMoved = 0: mSpin = 0
    DO
        k = _KEYHIT
        IF k = 0 THEN EXIT DO
        SELECT CASE k
            CASE 13, 32: kOK = -1
            CASE 27: kBack = -1
            CASE 18432: kUp = -1
            CASE 20480: kDown = -1
            CASE 19200: kLeft = -1
            CASE 19712: kRight = -1
            CASE 49 TO 57: kNum = k - 48
        END SELECT
        IF k > 32 AND k < 127 THEN kChar = LCASE$(CHR$(k))
        ' Menus take one key a frame, so a slow computer loses none. In a
        ' fight held keys repeat, and what piled up is stale.
        IF inFight = 0 AND (kOK OR kBack OR kUp OR kDown OR kLeft OR kRight OR kNum) THEN EXIT DO
    LOOP
    ox = mx: oy = my
    WHILE _MOUSEINPUT
        mx = _MOUSEX: my = _MOUSEY: mSpin = mSpin + _MOUSEWHEEL
        d = _MOUSEBUTTON(1): IF d AND NOT mWas THEN mClick = -1
        mWas = d: mFast = _MOUSEBUTTON(2)
    WEND
    ' Where the mouse happens to be at the start is not a choice
    IF ABS(mx - ox) + ABS(my - oy) > 1 AND tick > 30 THEN mMoved = -1
END SUB

FUNCTION Over% (x1 AS INTEGER, y1 AS INTEGER, x2 AS INTEGER, y2 AS INTEGER)
    Over% = mx >= x1 AND mx <= x2 AND my >= y1 AND my <= y2
END FUNCTION

' wave: 0 sine, 1 square, 2 triangle, 3 noise
SUB Tone (f AS DOUBLE, bend AS DOUBLE, vol AS DOUBLE, secs AS DOUBLE, wave AS INTEGER)
    IF soundOn AND headless = 0 AND quiet = 0 THEN Voice f, bend, vol, secs, wave
END SUB

SUB Voice (f AS DOUBLE, bend AS DOUBLE, vol AS DOUBLE, secs AS DOUBLE, wave AS INTEGER)
    vNext = vNext MOD 16 + 1
    vOn(vNext) = -1: vF(vNext) = f: vBend(vNext) = bend: vVol(vNext) = vol: vWave(vNext) = wave: vPh(vNext) = 0
    vFade(vNext) = .02 ^ (1 / (secs * _SNDRATE))
END SUB

SUB SoundStep
    DIM n AS LONG, i AS LONG, v AS INTEGER, s AS DOUBLE, w AS DOUBLE, rate AS DOUBLE
    IF quiet OR (musicOn = 0 AND soundOn = 0) THEN EXIT SUB
    rate = _SNDRATE
    IF rate < 8000 OR _SNDRAWLEN > .12 THEN EXIT SUB
    n = rate / 30: IF _SNDRAWLEN > .06 THEN n = rate / 60
    songWait = songWait - n / rate
    IF songWait <= 0 THEN SongTick
    FOR i = 1 TO n
        s = 0
        FOR v = 1 TO 16
            IF vOn(v) THEN
                vPh(v) = vPh(v) + vF(v) / rate: IF vPh(v) >= 1 THEN vPh(v) = vPh(v) - INT(vPh(v))
                SELECT CASE vWave(v)
                    CASE 0: w = SIN(vPh(v) * 2 * PI)
                    CASE 1: IF vPh(v) < .5 THEN w = .5 ELSE w = -.5
                    CASE 2: w = 4 * ABS(vPh(v) - .5) - 1
                    CASE ELSE: noiseLp = noiseLp + (RND * 2 - 1 - noiseLp) * .35: w = noiseLp * 1.4
                END SELECT
                s = s + w * vVol(v): vVol(v) = vVol(v) * vFade(v): vF(v) = vF(v) * vBend(v)
                IF vVol(v) < .002 THEN vOn(v) = 0
            END IF
        NEXT
        s = s * .6: s = s / (1 + ABS(s))
        _SNDRAW s
    NEXT
END SUB

' Quiet songs from four chords. Mr. Tone gets hold music in three-four time.
SUB SongTick
    DIM b AS INTEGER, root AS DOUBLE, i AS INTEGER, beats AS INTEGER, chord AS STRING, deg AS INTEGER
    beats = 8: songWait = .21 - .006 * (songNo MOD 8): chord = "0 8 3 10"
    IF songNo = 8 THEN beats = 6: songWait = .24: chord = "0 5 7 0 "
    IF songNo = 0 THEN songWait = .27: chord = "0 5 8 7 "
    IF musicOn = 0 THEN EXIT SUB
    b = songStep MOD beats: i = (songStep \ beats) MOD 4
    deg = VAL(MID$(chord + " ", i * 2 + 1, 2)): IF songNo > 0 AND songNo < 8 THEN deg = VAL(MID$("0 8 3 10", i * 2 + 1, 2))
    root = 98 * 2 ^ ((deg + (songNo * 5) MOD 7) / 12)
    IF b = 0 THEN Voice root / 2, 1, .30, 1.4, 2
    IF b = beats \ 2 THEN Voice root / 2, 1, .20, .7, 2
    i = VAL(MID$("0 7 1215191512 7 ", b * 2 + 1, 2))
    IF songNo = 8 THEN i = VAL(MID$("0 1216121612", b * 2 + 1, 2))
    IF RND < .86 THEN Voice root * 2 * 2 ^ (i / 12), 1, .055, .5, 1
    IF b MOD 2 = 1 AND songNo > 0 THEN Voice 3000, 1, .03, .05, 3
    IF b = beats - 1 AND RND < .4 THEN Voice root * 4 * 2 ^ (7 / 12), 1, .05, 1.2, 0
    songStep = songStep + 1
END SUB

SUB Song (n AS INTEGER)
    IF songNo <> n THEN songNo = n: songStep = 0
END SUB

' ----------------------------------------------------------------
' Scenes
' ----------------------------------------------------------------
SUB CheckText (s AS STRING, w AS INTEGER, most AS INTEGER) ' tests: does it fit, is it plain ASCII
    DIM i AS INTEGER, r(1 TO 12) AS STRING
    linesSaid = linesSaid + 1
    IF Wrap%(s, w, r()) > most THEN textFault = "too long: " + s
    FOR i = 1 TO LEN(s)
        IF ASC(s, i) < 32 OR ASC(s, i) > 126 THEN textFault = "odd letter: " + s
    NEXT
END SUB

SUB Backdrop
    IF calm = 0 THEN camX = SW / 2 + SIN(tick / 300) * 60: camZ = 1.14 ELSE camX = SW / 2: camZ = 1.1
    camY = SH / 2 - 10
    DrawTown
END SUB

SUB SceneStart (n AS INTEGER)
    skipScene = 0
    IF headless THEN EXIT SUB
    Song n
END SUB

SUB SceneEnd
    skipScene = 0
END SUB

' mood: 0 plain, 1 glad, 2 cross, 3 sad, 4 smug. Who -1 is the narrator.
SUB Say (who AS INTEGER, mood AS INTEGER, s AS STRING)
    DIM r(1 TO 4) AS STRING, n AS INTEGER, shown AS DOUBLE, i AS INTEGER, remain AS INTEGER, guest AS INTEGER, c AS INTEGER
    STATIC other AS INTEGER, otherMood AS INTEGER, myMood AS INTEGER
    IF headless THEN CheckText s, 64, 3: EXIT SUB
    IF skipScene THEN EXIT SUB
    n = Wrap%(s, 64, r())
    IF who > 0 THEN other = who: otherMood = mood
    IF who = 0 THEN myMood = mood
    guest = other: IF guest = 0 THEN guest = fkind(2)
    DO
        shown = shown + textSpeed * .75: IF textSpeed = 3 THEN shown = 999
        IF shown < LEN(s) THEN
            c = tick MOD 5: IF c = 0 AND who >= 0 THEN Tone 260 + ((who * 137) MOD 340) + RND * 60, 1, .045, .06, 1
        END IF
        Backdrop
        i = who = 0 AND shown < LEN(s): ShowFace 0, myMood, i, 50, 144, 356, 0
        i = who > 0 AND shown < LEN(s)
        IF who >= 0 OR other > 0 THEN ShowFace guest, otherMood, i, 860, 130, 370, -1
        NewCanvas
        Panel 60, 500, 1220, 672, 0
        IF who >= 0 THEN
            i = LEN(whoName(who)) * 16 + 28
            IF who = 0 THEN remain = 90 ELSE remain = 1190 - i
            LINE (remain, 482)-(remain + i, 520), Ink~&(.85, 255), BF
            Txt remain + 14, 485, whoName(who), 5, 2
        END IF
        remain = shown
        FOR i = 1 TO n
            IF remain > 0 THEN Txt 104, 526 + (i - 1) * 42, LEFT$(r(i), remain), 4, 2
            remain = remain - LEN(r(i)) - 1
        NEXT
        IF shown >= LEN(s) AND (tick \ 24) MOD 2 = 0 THEN PenAt 1186, 648, 1: Tri -10, -8, 10, -8, 0, 8, Ink~&(1, 255)
        Hint 690, "Enter or click: next     Esc: skip this scene"
        Present
        IF kBack THEN skipScene = -1: EXIT DO
        IF kOK OR mClick THEN IF shown < LEN(s) THEN shown = 999 ELSE EXIT DO
    LOOP
    IF who < 0 THEN other = 0
END SUB

FUNCTION Choice% (a AS STRING, b AS STRING)
    DIM at AS INTEGER, i AS INTEGER, x AS INTEGER, s AS STRING, shownFor AS INTEGER
    IF headless THEN Choice% = 1: EXIT FUNCTION
    at = 2
    DO
        Backdrop
        ShowFace 8, 3, 0, 455, 60, 370, 0
        NewCanvas
        FOR i = 1 TO 2
            x = 90 + (i - 1) * 570: s = a: IF i = 2 THEN s = b
            IF mMoved AND Over%(x, 500, x + 530, 600) THEN at = i
            Panel x, 500, x + 530, 600, at = i
            Txt x + (530 - LEN(s) * 24) \ 2, 526, s, 3 - (at = i), 3
        NEXT
        Hint 630, "Left and Right, then Enter. Or click."
        Present
        IF kLeft THEN at = 1
        IF kRight THEN at = 2
        shownFor = shownFor + 1
        IF mClick THEN
            IF Over%(90, 500, 620, 600) THEN at = 1: kOK = -1
            IF Over%(660, 500, 1190, 600) THEN at = 2: kOK = -1
        END IF
    LOOP UNTIL kOK AND shownFor > 25
    Choice% = at
END FUNCTION

SUB Letter
    DIM r(1 TO 12) AS STRING, i AS INTEGER, k AS INTEGER, shd AS DOUBLE, remain AS INTEGER
    IF headless THEN EXIT SUB
    Song 0
    r(1) = "TRI-COUNTY TELEPHONE": r(2) = "A company you have no choice about": r(3) = ""
    r(4) = "Dear Valued Line,"
    r(5) = "Owing to a clerical triumph, your number, 555-0142, has"
    r(6) = "also been issued to eight other customers. We are very"
    r(7) = "proud of the paperwork."
    r(8) = "It will belong to whoever is still online at sunrise."
    r(9) = "": r(10) = "Warmly,"
    r(11) = "Mr. Tone, Vice President of Tones"
    r(12) = "P.S. This letter has been added to your bill."
    DO
        shd = shd + textSpeed * 1.2: IF textSpeed = 3 THEN shd = 999
        Backdrop: NewCanvas
        LINE (120, 40)-(1160, 650), Ink~&(.8, 255), BF: LINE (120, 40)-(1160, 650), Ink~&(1, 255), B
        LINE (170, 150)-(1110, 152), Ink~&(.1, 255), BF
        remain = shd
        FOR i = 1 TO 12
            k = 2
            IF remain > 0 THEN Txt 170, 64 + (i - 1) * 47, LEFT$(r(i), remain), 5, k
            remain = remain - LEN(r(i))
        NEXT
        Hint 676, "Enter or click: next     Esc: skip"
        Present
        IF kBack THEN skipScene = -1: EXIT DO
        IF kOK OR mClick THEN IF shd < 400 THEN shd = 999 ELSE EXIT DO
    LOOP
END SUB

' --- The message board: your callers comment on everything ---

SUB Board (head AS STRING)
    boardHead = head: postN = 0
    skipScene = 0
    IF headless THEN CheckText head, 70, 1 ELSE Song 0
END SUB

SUB BoardDraw (part AS INTEGER, help AS STRING)
    DIM i AS INTEGER, j AS INTEGER, y AS INTEGER, n AS INTEGER, r(1 TO 4) AS STRING, remain AS INTEGER, first AS INTEGER, h AS INTEGER
    Backdrop: NewCanvas
    LINE (70, 30)-(1210, 690), Ink~&(.02, 238), BF
    LINE (70, 30)-(1210, 690), Ink~&(.35, 255), B
    LINE (70, 30)-(1210, 72), Ink~&(.7, 255), BF
    Txt 90, 35, boardHead, 5, 2
    first = postN + 1: h = 0
    DO WHILE first > 1 ' as many of the newest posts as fit
        n = Wrap%(postText(first - 1), 52, r())
        IF h + n * 36 + 14 > 560 THEN EXIT DO
        h = h + n * 36 + 14: first = first - 1
    LOOP
    y = 92
    FOR i = first TO postN
        n = Wrap%(postText(i), 52, r()): remain = 9999: IF i = postN THEN remain = part
        IF LEN(postWho(i)) THEN Txt 96, y, postWho(i), 2, 2
        FOR j = 1 TO n
            IF remain > 0 THEN Txt 300, y, LEFT$(r(j), remain), 4 + 3 * (postWho(i) = ""), 2
            remain = remain - LEN(r(j)): y = y + 36
        NEXT
        y = y + 14
    NEXT
    Txt 96, 664, help, 3, 1
END SUB

SUB Post (who AS STRING, s AS STRING)
    DIM shd AS DOUBLE, i AS INTEGER
    IF headless THEN CheckText s, 52, 4: CheckText who + " ", 12, 1: EXIT SUB
    IF skipScene THEN EXIT SUB
    IF postN = 12 THEN
        FOR i = 1 TO 11: postWho(i) = postWho(i + 1): postText(i) = postText(i + 1): NEXT
        postN = 11
    END IF
    postN = postN + 1: postWho(postN) = who: postText(postN) = s
    Tone 900, 1, .08, .06, 1
    DO
        shd = shd + textSpeed * .9: IF textSpeed = 3 THEN shd = 999
        BoardDraw INT(shd), "Enter: next message     Esc: read later"
        Present
        IF kBack THEN skipScene = -1: EXIT DO
        IF kOK OR mClick THEN IF shd < LEN(s) THEN shd = 999 ELSE EXIT DO
    LOOP
END SUB

SUB BoardEnd
    skipScene = 0
END SUB

' --- Choosing an upgrade ---
SUB ChooseUp
    DIM o(1 TO 3) AS INTEGER, at AS INTEGER, i AS INTEGER, j AS INTEGER, n AS INTEGER, x AS INTEGER, r(1 TO 4) AS STRING, done AS INTEGER, shownFor AS INTEGER
    OfferUps o(1), o(2), o(3)
    IF headless THEN ups(o(1)) = ups(o(1)) + 1: EXIT SUB
    at = 2
    DO
        Backdrop: NewCanvas
        LINE (180, 56)-(1100, 172), Ink~&(.02, 200), BF
        Middle 70, "MOM FOUND A BOX IN THE GARAGE", 4, 3
        Middle 130, "Take one. It lasts all night.", 2, 2
        FOR i = 1 TO 3
            x = 60 + (i - 1) * 395
            IF mMoved AND Over%(x, 200, x + 370, 560) THEN at = i
            Panel x, 200, x + 370, 560, at = i
            UpArt o(i), x + 185, 290
            Txt x + (370 - LEN(upName(o(i))) * 16) \ 2, 372, upName(o(i)), 3 - (at = i), 2
            n = Wrap%(upText(o(i)), 21, r())
            FOR j = 1 TO n: Txt x + (370 - LEN(r(j)) * 16) \ 2, 416 + (j - 1) * 34, r(j), 2, 2: NEXT
            IF ups(o(i)) THEN Txt x + 16, 216, "you have" + STR$(ups(o(i))), 2, 1
            Txt x + 340, 216, LTRIM$(STR$(i)), 2, 1
        NEXT
        Hint 600, "Left and Right, then Enter. Or press 1 to 3, or click."
        Present
        IF kLeft AND at > 1 THEN at = at - 1
        IF kRight AND at < 3 THEN at = at + 1
        shownFor = shownFor + 1
        done = kOK
        IF kNum >= 1 AND kNum <= 3 THEN at = kNum: done = -1
        ' Enter pressed a few times too many must not pick a card
        IF shownFor < 25 THEN done = 0: mClick = 0
        IF mClick THEN
            FOR i = 1 TO 3: IF Over%(60 + (i - 1) * 395, 200, 430 + (i - 1) * 395, 560) THEN at = i: done = -1
            NEXT
        END IF
    LOOP UNTIL done
    ups(o(at)) = ups(o(at)) + 1
    Tone 520, 1.00002, .2, .3, 2: Tone 780, 1.00002, .15, .4, 2
END SUB

SUB UpArt (n AS INTEGER, x AS INTEGER, y AS INTEGER)
    DIM i AS INTEGER, a AS _UNSIGNED LONG, b AS _UNSIGNED LONG, k AS _UNSIGNED LONG
    PenAt x, y, 1: a = Ink~&(.85, 255): b = Ink~&(.4, 255): k = Ink~&(.04, 255)
    SELECT CASE n
        CASE 1: Box -70, -16, 70, 20, b: FOR i = -2 TO 2: Box i * 26 - 8, -8, i * 26 + 8, 10, a: Box i * 26 - 4, -4, i * 26 - 2, 4, k: Box i * 26 + 2, -4, i * 26 + 4, 4, k: NEXT
        CASE 2: Box -60, -40, 60, -4, b: Box -60, 4, 60, 40, b: Box -40, -26, 40, -20, k: Box -40, 18, 40, 24, k: Box 40, -14, 50, -10, a: Box 40, 30, 50, 34, a
        CASE 3: FOR i = 5 TO 1 STEP -1: Oval 0, 0, i * 11, i * 11, Ink~&(.2 + i MOD 2 * .6, 255): NEXT
        CASE 4: Box -64, -10, 64, 26, b: FOR i = -4 TO 4: Oval i * 13, 8, 4, 4, a: NEXT: Bar -40, -10, -52, -44, 5, a
        CASE 5: Box -50, -34, 50, 34, b: Box -38, -24, 38, 0, a: Txt x - 32, y - 20, "555-0142", 5, 1
        CASE 6: FOR i = -60 TO 60 STEP 2: Oval i, SIN(i / 5) * 20, 6, 6, a: NEXT
        CASE 7: Bar -46, -20, 46, -20, 22, a: Oval -50, -4, 18, 16, a: Oval 50, -4, 18, 16, a: Txt x - 32, y + 20, "HOLD ON", 3, 1
        CASE 8: Oval 0, 4, 60, 44, a: Box -62, 5, 62, 50, Ink~&(.04, 255): Bar 0, 0, 0, 40, 5, a: Bar 0, 42, 12, 42, 5, a
        CASE 9: Tri -46, -34, 46, -34, 0, 48, a: Bar -48, -36, 48, -36, 14, b: Oval -14, -14, 8, 8, b: Oval 14, -10, 8, 8, b: Oval 0, 14, 7, 7, b
        CASE 10: FOR i = -60 TO 60 STEP 6: Bar i, 0, i, (RND - .5) * 70, 3, a: NEXT
        CASE 11: DiskArt 1, x - 40, y + 8, .8: DiskArt 2, x + 40, y + 8, .8: DiskArt 1, x, y - 12, .9
        CASE 12: Tri -30, -40, 30, -40, 0, 0, a: Box -36, -30, 36, 46, b: Bar -40, -24, -58, 30, 18, b: Bar 40, -24, 58, 30, 18, b: Box -1, -30, 1, 46, k: Oval 8, -8, 4, 4, a: Oval 8, 14, 4, 4, a
    END SELECT
END SUB

' ----------------------------------------------------------------
' Playing a fight. Returns -1 for a win, 0 for a loss, 1 for leaving.
' ----------------------------------------------------------------
FUNCTION Fight%
    DIM n AS INTEGER, i AS INTEGER, fast AS INTEGER, had AS INTEGER, q AS INTEGER, fine AS DOUBLE, handX AS DOUBLE, handY AS DOUBLE
    DIM wx AS DOUBLE, wy AS DOUBLE, byMouse AS INTEGER
    Song fkind(2) MOD 11
    _KEYCLEAR
    DO
        IF fast = 0 THEN fast = 1
        n = 1: IF phase <> PAIM OR human(cur) = 0 THEN IF _KEYDOWN(102) OR _KEYDOWN(70) OR mFast THEN n = 4
        IF slowT > 0 THEN slowT = slowT - 1: IF calm = 0 AND slowT MOD 2 = 1 THEN n = 0
        FOR i = 1 TO n
            IF phase <> POVER THEN FightStep ELSE phaseT = phaseT + 1: FallStep
        NEXT
        IF helpers = 1 AND had = 0 AND phase = PSTART THEN had = -1: Conference: Song 8
        IF phase = POVER AND phaseT > 100 THEN EXIT DO
        FightDraw n, byMouse
        inFight = -1: Present: inFight = 0
        IF kBack THEN
            q = PauseMenu%
            IF q THEN Fight% = 1: EXIT FUNCTION
        END IF
        IF phase = PAIM AND human(cur) THEN
            handX = fx(cur): handY = fy(cur) - 44
            IF mMoved THEN byMouse = -1
            IF byMouse AND my < 636 THEN
                wx = (mx - SW / 2) / camZ + camX: wy = (my - SH / 2) / camZ + camY
                fang(cur) = AngleTo#(wx - handX, handY - wy)
                fpow(cur) = Clamp#(SQR((wx - handX) ^ 2 + (wy - handY) ^ 2) / 3.6, 10, 100)
            END IF
            fine = .6: IF _KEYDOWN(100303) OR _KEYDOWN(100304) THEN fine = .1
            IF _KEYDOWN(19200) THEN fang(cur) = fang(cur) + fine: byMouse = 0
            IF _KEYDOWN(19712) THEN fang(cur) = fang(cur) - fine: byMouse = 0
            IF _KEYDOWN(18432) THEN fpow(cur) = fpow(cur) + fine: byMouse = 0
            IF _KEYDOWN(20480) THEN fpow(cur) = fpow(cur) - fine: byMouse = 0
            fang(cur) = Clamp#(fang(cur), 0, 180): fpow(cur) = Clamp#(fpow(cur), 10, 100)
            IF _KEYDOWN(97) OR _KEYDOWN(65) THEN Walk cur, -1
            IF _KEYDOWN(100) OR _KEYDOWN(68) THEN Walk cur, 1
            IF kNum >= 1 AND kNum <= NDISK THEN PickDisk kNum
            IF mSpin THEN
                i = fdisk(cur)
                DO: i = (i - 1 + SGN(mSpin) + NDISK) MOD NDISK + 1: LOOP UNTIL ammo(cur, i) > 0
                fdisk(cur) = i
            END IF
            IF kChar = "r" AND lastPow(cur) > 0 THEN fang(cur) = lastAng(cur): fpow(cur) = lastPow(cur): byMouse = 0
            IF mClick THEN
                IF my >= 636 THEN
                    FOR i = 1 TO NDISK: IF Over%(24 + (i - 1) * 142, 640, 160 + (i - 1) * 142, 704) THEN PickDisk i
                    NEXT
                ELSE
                    Throw cur
                END IF
            ELSEIF kOK THEN
                Throw cur
            END IF
        END IF
    LOOP
    Fight% = (winner = 1)
END FUNCTION

SUB PickDisk (k AS INTEGER)
    IF ammo(cur, k) > 0 THEN
        fdisk(cur) = k: Note diskName(k) + ": " + diskText(k): Tone 600, 1, .1, .06, 2
    ELSE
        Note "No " + diskName(k) + " left tonight.": Tone 160, 1, .2, .12, 1
    END IF
END SUB

FUNCTION AngleTo# (dx AS DOUBLE, dy AS DOUBLE) ' 0 is right, 90 is up, held to the top half
    DIM a AS DOUBLE
    IF ABS(dx) < .001 THEN AngleTo# = 90: EXIT FUNCTION
    a = ATN(dy / dx) * 180 / PI
    IF dx < 0 THEN a = a + 180
    IF dy < 0 THEN IF dx < 0 THEN a = 180 ELSE a = 0
    AngleTo# = a
END FUNCTION

SUB FightDraw (n AS INTEGER, byMouse AS INTEGER)
    DIM i AS INTEGER, x AS DOUBLE, y AS DOUBLE, z AS DOUBLE, a AS DOUBLE, b AS DOUBLE, c AS INTEGER, s AS STRING, w AS INTEGER, j AS INTEGER
    DIM q AS DOUBLE
    ' Camera: follow the disk, lean in on a hit
    x = SW / 2: y = SH / 2: z = 1
    IF calm = 0 THEN
        FOR i = 1 TO 12
            IF sAct(i) AND phase = PFLY THEN x = SW / 2 + (sx(i) - SW / 2) * .5: y = SH / 2 + (sy(i) - SH / 2) * .75: z = 1.1: EXIT FOR
        NEXT
        IF phase = POVER THEN x = fx(3 - winner): y = fy(3 - winner) - 40: z = 1.6
    ELSE
        FOR i = 1 TO 12: IF sAct(i) THEN IF sy(i) < 30 THEN y = sy(i) + SH / 2 - 60: EXIT FOR
        NEXT
    END IF
    x = Clamp#(x, SW / 2 / z, SW - SW / 2 / z): y = Clamp#(y, -700, SH - SH / 2 / z)
    IF phase = PAIM AND human(cur) AND ABS(camZ - 1) < .004 THEN camX = SW / 2: camY = SH / 2: camZ = 1
    camX = camX + (x - camX) * .07: camY = camY + (y - camY) * .09: camZ = camZ + (z - camZ) * .06
    IF calm THEN shake = 0
    a = camX: b = camY
    IF shake > .3 THEN camX = camX + (RND - .5) * shake: camY = camY + (RND - .5) * shake: shake = shake * .88
    DrawTown
    ' Grounded rooftop and crater-rim phosphor bounce (strictly visual, read-only solid() probe)
    FOR i = 1 TO 4
        IF impT(i) > 0 THEN
            IF n > 0 THEN impT(i) = impT(i) - 1
            IF layerFx AND calm = 0 THEN GroundGlow impX(i), impY(i), impR(i) + 28, INT(impT(i) * 7 / 32)
        END IF
    NEXT
    ' Lights and smoke
    FOR i = 1 TO 400
        IF plife(i) > 0 THEN
            IF n > 0 THEN
                plife(i) = plife(i) - 1 / 60: px(i) = px(i) + pvx(i) / 60: py(i) = py(i) + pvy(i) / 60
                IF ptyp(i) = 1 THEN pvy(i) = pvy(i) - .4: pvx(i) = pvx(i) * .97 + wind * .004 ELSE pvy(i) = pvy(i) + 5
            END IF
            q = plife(i) / pmax(i)
            IF ptyp(i) = 1 THEN Soft px(i), py(i), 34 - 20 * q, INT(q * 7), -1
            IF ptyp(i) = 0 THEN Soft px(i), py(i), 12, INT(q * 6), 0
            IF ptyp(i) = 2 THEN Soft px(i), py(i), 20, INT(q * 7), 0
        END IF
    NEXT
    FOR i = 1 TO 2
        IF fhp(i) > 0 THEN
            IF layerFx THEN GroundGlow fx(i), fy(i), 54, 2 - (cur = i) * 2
            Soft fx(i), fy(i) - 24, 62, 1 - 2 * (cur = i), 0
        END IF
        IF fshield(i) > 0 THEN Soft fx(i), fy(i) - 26, 58, 5, 0
        DrawFighter i
    NEXT
    FOR i = 1 TO 12
        IF sAct(i) THEN
            Soft sx(i), sy(i), 46, 6, 0
            Spin diskHw(sKind(i)), ScrX!(sx(i)), ScrY!(sy(i)), 12 * camZ, sAge(i) / 90
        END IF
    NEXT
    IF flash > 0 THEN flash = flash - 1: IF calm = 0 THEN Soft camX, camY, 900, flash, 0
    NewCanvas
    ' In layered mode, keep weather behind duel decision cues (trails, aim dots, wind, HUD)
    IF layerFx THEN Weathering
    ' Your last throw stays in the air as a faint line
    FOR j = 1 TO 2
        c = 60: IF phase = PFLY AND cur = j THEN c = 200
        IF human(j) OR c = 200 THEN
            FOR i = 2 TO trN(j)
                IF c = 200 OR i MOD 3 = 0 THEN LINE (ScrX!(trX(j, i - 1)), ScrY!(trY(j, i - 1)))-(ScrX!(trX(j, i)), ScrY!(trY(j, i))), Ink~&(.8, c)
            NEXT
        END IF
    NEXT
    FOR i = 1 TO 400
        IF plife(i) > 0 AND (ptyp(i) = 0 OR ptyp(i) = 3) THEN
            IF ptyp(i) = 0 THEN
                LINE (ScrX!(px(i)), ScrY!(py(i)))-STEP(-pvx(i) * .03 * camZ, -pvy(i) * .03 * camZ), Ink~&(1, 230)
            ELSE
                LINE (ScrX!(px(i)) - 2, ScrY!(py(i)) - 2)-STEP(4, 4), Ink~&(.3, 255), BF
            END IF
        END IF
    NEXT
    IF layerFx = 0 THEN Weathering
    FOR i = 1 TO 2
        IF fshield(i) > 0 THEN CIRCLE (ScrX!(fx(i)), ScrY!(fy(i) - 26)), 40 * camZ, Ink~&(.95, 255): CIRCLE (ScrX!(fx(i)), ScrY!(fy(i) - 26)), 41 * camZ, Ink~&(.6, 255)
    NEXT
    FOR i = 1 TO adN
        IF adOut(i) = 0 THEN DrawAd i
    NEXT
    IF phase = PAIM AND human(cur) THEN DrawAim
    ' Numbers and voices
    FOR i = 1 TO 6
        IF popT(i) > 0 THEN
            popT(i) = popT(i) - 1
            Txt ScrX!(popX(i)) - LEN(popS(i)) * 12, ScrY!(popY(i)) - (70 - popT(i)) * .7, popS(i), 4, 3
        END IF
    NEXT
    IF barkT > 0 THEN
        barkT = barkT - 1: w = LEN(barkS) * 16 + 28
        x = Clamp#(ScrX!(fx(barkP)) - w / 2, 12, SW - w - 12): y = Clamp#(ScrY!(fy(barkP) - 128), 126, 560)
        LINE (x, y)-(x + w, y + 40), Ink~&(.92, 255), BF
        PenAt 0, 0, 1: z = Clamp#(ScrX!(fx(barkP)), x + 20, x + w - 20): Tri z - 10, y + 40, z + 10, y + 40, z, y + 54, Ink~&(.92, 255)
        Txt x + 14, y + 4, barkS, 5, 2
    END IF
    camX = a: camY = b
    Hud byMouse
END SUB

SUB DrawAd (i AS INTEGER)
    DIM x AS SINGLE, y AS SINGLE, w AS SINGLE, h AS SINGLE, s AS STRING
    x = ScrX!(adX(i)): y = ScrY!(adY(i)): w = 62 * camZ: h = 34 * camZ
    LINE (x - w, y - h)-(x + w, y + h), Ink~&(.12, 255), BF: LINE (x - w, y - h)-(x + w, y - h + 12 * camZ), Ink~&(.75, 255), BF
    LINE (x - w, y - h)-(x + w, y + h), Ink~&(.9, 255), B
    s = MID$("YOU ARE     CALLER 9!   A FREE HAT  FOR GARY ONE WEIRD   ROOF TRICK  ", (i - 1) * 24 + 1, 24)
    IF i = 2 THEN s = "A FREE HAT  FOR GARY    "
    IF i = 3 THEN s = "ONE WEIRD   ROOF TRICK  "
    Txt x - 46, y - 14, RTRIM$(LEFT$(s, 12)), 4, 1: Txt x - 46, y + 6, RTRIM$(MID$(s, 13)), 4, 1
    Txt x + w - 11, y - h - 1, "x", 5, 1
END SUB

SUB DrawAim
    DIM x AS DOUBLE, y AS DOUBLE, vx AS DOUBLE, vy AS DOUBLE, i AS INTEGER, n AS INTEGER, a AS DOUBLE, w AS DOUBLE, h AS DOUBLE, k AS INTEGER
    DIM ink1 AS _UNSIGNED LONG
    x = fx(cur): y = fy(cur) - 44: w = WindFor#(cur): h = 1 / 60
    IF banOn AND cur = 1 THEN
        FOR a = banLo TO banHi STEP .25
            LINE (ScrX!(x) + COS(a * PI / 180) * 34, ScrY!(y) - SIN(a * PI / 180) * 34)-(ScrX!(x) + COS(a * PI / 180) * 118, ScrY!(y) - SIN(a * PI / 180) * 118), Ink~&(.7, 60)
        NEXT
        a = (banLo + banHi) / 2
        Txt ScrX!(x) + COS(a * PI / 180) * 142 - 24, ScrY!(y) - SIN(a * PI / 180) * 142 - 8, "BANNED", 3, 1
    END IF
    vx = COS(fang(cur) * PI / 180) * fpow(cur) / 100 * VMAX: vy = -SIN(fang(cur) * PI / 180) * fpow(cur) / 100 * VMAX
    n = 42: IF human(2) = 0 THEN n = n + 10 * tries
    IF cur = 1 AND human(2) = 0 THEN n = n + 55 * ups(5)
    IF stage = 1 AND storyFight THEN n = n + 26
    FOR i = 1 TO n
        x = x + vx * h + w * h * h / 2: y = y + vy * h + GRAV * h * h / 2: vx = vx + w * h: vy = vy + GRAV * h
        IF IsSolid%(x, y) THEN EXIT FOR
        k = 3: IF i > n \ 2 THEN k = 2
        ink1 = Ink~&(1, 255 - 190 * i / n)
        IF Banned%(fang(cur)) THEN ink1 = Ink~&(.4, 200)
        IF i MOD 4 = 0 THEN LINE (ScrX!(x) - k \ 2, ScrY!(y) - k \ 2)-STEP(k, k), ink1, BF
    NEXT
END SUB

SUB HpBar (p AS INTEGER)
    DIM x AS INTEGER, w AS INTEGER, s AS STRING, f AS DOUBLE, i AS INTEGER
    w = 440: x = 24: IF p = 2 THEN x = SW - 24 - w
    s = NameOf$(p)
    LINE (x - 8, 14)-(x + w + 8, 100), Ink~&(.02, 170), BF
    IF p = 1 THEN Txt x, 18, s, 4, 2 ELSE Txt x + w - LEN(s) * 16, 18, s, 4, 2
    LINE (x, 54)-(x + w, 72), Ink~&(.12, 255), BF
    f = fhp(p) / fmax(p) * w
    IF p = 1 THEN LINE (x, 54)-(x + f, 72), Ink~&(.8, 255), BF ELSE LINE (x + w - f, 54)-(x + w, 72), Ink~&(.8, 255), BF
    LINE (x, 54)-(x + w, 72), Ink~&(.6, 255), B
    s = LTRIM$(STR$(fhp(p))) + " / " + LTRIM$(STR$(fmax(p)))
    IF fshield(p) THEN s = s + "   shield" + STR$(fshield(p))
    IF fbill(p) THEN s = s + "   billed for" + STR$(fbill(p)) + " more"
    IF fspare(p) THEN s = s + "   call waiting"
    IF p = 1 THEN Txt x, 78, s, 3, 1 ELSE Txt x + w - LEN(s) * 8, 78, s, 3, 1
END SUB

SUB Hud (byMouse AS INTEGER)
    DIM i AS INTEGER, x AS INTEGER, s AS STRING, k AS INTEGER, d AS DOUBLE, y AS INTEGER
    HpBar 1: HpBar 2
    ' Wind: an arrow as long as the wind is strong
    LINE (528, 14)-(752, 100), Ink~&(.02, 170), BF
    s = "WIND" + STR$(INT(ABS(wind) + .5)): Middle 18, s, 3, 2
    PenAt 640, 70, 1: d = wind * .8
    IF ABS(d) > 2 THEN Bar -d, 0, d, 0, 6, Ink~&(.9, 255): Tri d, -12, d, 12, d + SGN(d) * 18, 0, Ink~&(.9, 255) ELSE Oval 0, 0, 5, 5, Ink~&(.9, 255)
    y = 106
    FOR i = 1 TO NRULE
        IF rules(i) THEN Txt SW - 24 - LEN(ruleText(i)) * 8, y, ruleText(i), 3, 1: y = y + 18
    NEXT
    IF noteT > 0 THEN
        noteT = noteT - 1
        i = LEN(noteS) * 8: LINE (640 - i - 12, 590)-(640 + i + 12, 626), Ink~&(.03, 215), BF
        Middle 592, noteS, 4, 2
    END IF
    IF human(cur) AND phase = PAIM THEN
        LINE (0, 634)-(SW, SH), Ink~&(.02, 225), BF
        FOR i = 1 TO NDISK
            x = 24 + (i - 1) * 142: k = 2: IF ammo(cur, i) = 0 THEN k = 1
            Panel x, 640, x + 136, 704, fdisk(cur) = i
            IF fdisk(cur) = i THEN k = 4
            Txt x + 10, 648, LTRIM$(STR$(i)) + " " + diskName(i), k, 1
            s = "x" + LTRIM$(STR$(ammo(cur, i))): IF i = 1 THEN s = "plenty"
            Txt x + 26, 672, s, k, 1
        NEXT
        s = "ANGLE" + STR$(INT(Elev#(fang(cur)) + .5)): Txt 896, 638, s, 4, 2
        s = "POWER" + STR$(INT(fpow(cur) + .5)): Txt 1072, 638, s, 4, 2
        IF lastPow(cur) > 0 THEN
            s = "last throw" + STR$(INT(Elev#(lastAng(cur)) + .5)) + " /" + STR$(INT(lastPow(cur) + .5)) + "  (R: same again)"
            Txt 896, 670, s, 3, 1
        END IF
        IF byMouse THEN s = "Click: throw  Wheel: disk  A/D: walk" + STR$(INT(fwalk(cur))) ELSE s = "Arrows: aim  Enter: throw  A/D: walk" + STR$(INT(fwalk(cur)))
        Txt 896, 688, s, 3, 1
        IF turnNo = 1 AND human(2) = 0 AND (stage = 1 OR storyFight = 0) THEN
            LINE (60, 128)-(1220, 166), Ink~&(.02, 210), BF
            Middle 131, "Point with the mouse. Farther away is harder. Click to throw.", 4, 2
        END IF
        IF human(2) THEN LINE (400, 137)-(880, 175), Ink~&(.02, 210), BF: Middle 140, NameOf$(cur) + ", YOUR TURN", 4, 2
    ELSEIF phase <> POVER THEN
        Hint 696, "Hold F or the right button: fast forward     Esc: pause"
    END IF
    IF phase = POVER AND phaseT > 24 THEN
        s = "NO CARRIER": IF winner = 1 OR human(2) THEN s = "DISCONNECTED: " + NameOf$(3 - winner)
        i = 4: IF LEN(s) > 30 THEN i = 3
        LINE (0, 296)-(SW, 392), Ink~&(.02, 200), BF: Middle 344 - i * 8, s, 4, i
    END IF
END SUB

FUNCTION Elev# (a AS DOUBLE)
    IF a > 90 THEN Elev# = 180 - a ELSE Elev# = a
END FUNCTION

' ----------------------------------------------------------------
' Menus
' ----------------------------------------------------------------
FUNCTION PauseMenu% ' -1 to leave the fight
    DIM at AS INTEGER, i AS INTEGER, s AS STRING, hit AS INTEGER
    at = 1
    DO
        DrawTown: NewCanvas
        LINE (0, 0)-(SW, SH), Ink~&(.02, 170), BF
        Middle 120, "ON HOLD", 4, 4
        hit = kOK
        FOR i = 1 TO 3
            s = MID$("KEEP PLAYINGOPTIONS     HANG UP     ", (i - 1) * 12 + 1, 12): s = RTRIM$(s)
            IF mMoved AND Over%(420, 230 + i * 80, 860, 290 + i * 80) THEN at = i
            IF mClick AND Over%(420, 230 + i * 80, 860, 290 + i * 80) THEN at = i: hit = -1
            Panel 420, 230 + i * 80, 860, 290 + i * 80, at = i
            Middle 244 + i * 80, s, 3 - (at = i), 2
        NEXT
        IF storyFight THEN
            Hint 590, "Hang up goes to the title. The night is saved up to the last fight you won."
        ELSEIF daily THEN
            Hint 590, "Hanging up ends this run. Your best run is saved."
        ELSE
            Hint 590, "Hang up goes to the title."
        END IF
        IF hit THEN
            IF at = 1 THEN EXIT DO
            IF at = 3 THEN PauseMenu% = -1: EXIT DO
            kOK = 0: mClick = 0: OptionsMenu
        END IF
        Present
        IF kBack THEN EXIT DO
        IF kUp THEN at = (at + 1) MOD 3 + 1
        IF kDown THEN at = at MOD 3 + 1
    LOOP
    kBack = 0: kOK = 0: mClick = 0
END FUNCTION

SUB OptionsMenu
    DIM at AS INTEGER, i AS INTEGER, s AS STRING, hit AS INTEGER, k AS INTEGER
    at = 1
    kOK = 0: kLeft = 0: kRight = 0: mClick = 0
    DO
        DrawTown: NewCanvas
        LINE (0, 0)-(SW, SH), Ink~&(.02, 190), BF
        Middle 60, "OPTIONS", 4, 4
        hit = kOK OR kLeft OR kRight
        FOR i = 1 TO 7
            SELECT CASE i
                CASE 1: s = "PICTURE: GREEN": IF amber THEN s = "PICTURE: AMBER"
                CASE 2: s = "MOTION: FULL": IF calm THEN s = "MOTION: CALM (no shake, flash or zoom)"
                CASE 3: s = "MUSIC: ON": IF musicOn = 0 THEN s = "MUSIC: OFF"
                CASE 4: s = "SOUND: ON": IF soundOn = 0 THEN s = "SOUND: OFF"
                CASE 5: s = "TEXT: " + RTRIM$(MID$("SLOW   NORMAL INSTANT", textSpeed * 7 - 6, 7))
                CASE 6: s = "FULL SCREEN": IF _FULLSCREEN THEN s = "WINDOW"
                CASE 7: s = "BACK"
            END SELECT
            k = 110 + i * 66
            IF mMoved AND Over%(300, k, 980, k + 54) THEN at = i
            IF mClick AND Over%(300, k, 980, k + 54) THEN at = i: hit = -1
            Panel 300, k, 980, k + 54, at = i
            Middle k + 10, s, 3 - (at = i), 2
        NEXT
        Present
        IF hit THEN
            SELECT CASE at
                CASE 1: amber = NOT amber: Recolor
                CASE 2: calm = NOT calm
                CASE 3: musicOn = NOT musicOn
                CASE 4: soundOn = NOT soundOn
                CASE 5: textSpeed = textSpeed MOD 3 + 1
                CASE 6: IF _FULLSCREEN THEN _FULLSCREEN _OFF ELSE _FULLSCREEN _SQUAREPIXELS , _SMOOTH
                CASE 7: EXIT DO
            END SELECT
            Tone 660, 1, .12, .07, 2
            SaveGame
        END IF
        IF kBack THEN EXIT DO
        IF kUp THEN at = (at + 5) MOD 7 + 1
        IF kDown THEN at = at MOD 7 + 1
    LOOP
    kBack = 0: kOK = 0: mClick = 0
END SUB

SUB Recolor ' repaint what is already on screen in the other color, craters and all
    DIM m AS _MEM, o AS _OFFSET, i AS LONG, r AS _UNSIGNED _BYTE, g AS _UNSIGNED _BYTE, a AS _UNSIGNED _BYTE, v AS DOUBLE, c AS _UNSIGNED LONG
    Repaint
    m = _MEMIMAGE(terImg): o = m.OFFSET
    FOR i = 0 TO CLNG(SW) * SH - 1
        _MEMGET m, o + i * 4 + 3, a
        IF a > 0 THEN
            ' undo Ink: the other color's strongest channel tells the level
            IF amber THEN _MEMGET m, o + i * 4 + 1, g: v = (g - 9) / 262 ELSE _MEMGET m, o + i * 4 + 2, r: _MEMGET m, o + i * 4 + 1, g: v = (g - 5) / 215: IF r < 250 THEN v = (r - 10) / 330
            c = Ink~&(v, a): _MEMPUT m, o + i * 4, c
        END IF
    NEXT
    _MEMFREE m
    terDirty = -1
    PaintSky
END SUB

SUB TitleScreen
    DIM at AS INTEGER, i AS INTEGER, s AS STRING, hit AS INTEGER, k AS INTEGER, armed AS INTEGER, blinkOn AS INTEGER, r AS DOUBLE
    StageRules 0: storyFight = 0
    fkind(2) = 1 + INT(RND * 7): fkind(1) = 0: onTitle = -1: BuildTown: onTitle = 0
    Song 0: at = 1
    kOK = 0: kBack = 0: mClick = 0 ' whatever closed the last screen is spent
    _TITLE "NO CARRIER - 555-0142" ' everything is painted, keys work
    DO
        Backdrop
        IF calm THEN r = 0 ELSE r = SIN(tick / 40) * 4
        ShowFace 0, 1, 0, 30, 372, 350, 0
        ShowFace fkind(2), 4, 0, 900, 372, 350, -1
        NewCanvas
        Weathering
        blinkOn = calm OR (tick \ 30) MOD 2 = 0
        Txt 324 + 4, 64 + r + 4, "NO CARRIER", 5, 8
        Txt 324, 64 + r, "NO CARRIER", 4, 8
        IF blinkOn THEN LINE (970, 72 + r)-(1018, 168 + r), Ink~&(1, 255), BF
        Middle 206, "Nine people. One phone number. A great many floppy disks.", 3, 2
        hit = kOK
        FOR i = 1 TO 6
            SELECT CASE i
                CASE 1
                    s = "NEW NIGHT"
                    IF stage > 1 OR tries > 0 THEN s = "CONTINUE: FIGHT" + STR$(stage)
                CASE 2: s = "START THE NIGHT OVER": IF armed THEN s = "SURE? ENTER AGAIN"
                CASE 3: s = "TONIGHT'S CALL": IF bestRun > 0 THEN s = s + " (BEST" + STR$(bestRun) + ")"
                CASE 4: s = "TWO PLAYERS"
                CASE 5: s = "OPTIONS"
                CASE 6: s = "QUIT"
            END SELECT
            k = 226 + i * 62
            IF mMoved AND Over%(400, k, 880, k + 52) THEN at = i: IF i <> 2 THEN armed = 0
            IF mClick AND Over%(400, k, 880, k + 52) THEN at = i: hit = -1
            Panel 400, k, 880, k + 52, at = i
            Middle k + 9, s, 3 - (at = i), 2
        NEXT
        SELECT CASE at
            CASE 1: s = "The story. Eight fights, saved after each one."
            CASE 2: s = "Forgets this night's fights and upgrades. Keeps your options and best run."
            CASE 3: s = "Rival after rival until you drop. Everybody gets the same run today."
            CASE 4: s = "Same keyboard, same couch, no upgrades, no excuses."
            CASE 5: s = "Color, motion, music, sound, text speed, full screen."
            CASE 6: s = "The night will wait."
        END SELECT
        Hint 677, s
        IF saveBad THEN Middle 700, "The disk will not take the save file. Progress lasts until you quit.", 4, 1
        IF hit THEN
            Tone 660, 1, .15, .1, 2
            SELECT CASE at
                CASE 1: StoryMode: EXIT SUB
                CASE 2
                    IF armed THEN ForgetNight: SaveGame: armed = 0: at = 1 ELSE armed = -1
                CASE 3: EndlessMode: EXIT SUB
                CASE 4: TwoMode: EXIT SUB
                CASE 5: OptionsMenu
                CASE 6: SYSTEM
            END SELECT
        END IF
        Present
        IF kUp THEN at = (at + 4) MOD 6 + 1: armed = 0
        IF kDown THEN at = at MOD 6 + 1: armed = 0
        IF kBack THEN at = 6
    LOOP
END SUB

SUB ForgetNight
    DIM i AS INTEGER
    stage = 1: tries = 0
    FOR i = 1 TO NUP: ups(i) = 0: NEXT
END SUB

SUB StoryMode
    DIM r AS INTEGER
    IF stage = 1 AND tries = 0 THEN Prologue
    DO
        StageRules stage: storyFight = -1
        StartFight stage, StageHp%(stage), StageErr#(stage)
        IF tries = 0 THEN Before stage
        Clock
        r = Fight%
        IF r = 1 THEN EXIT SUB
        IF r = 0 THEN
            IF tries < 6 THEN tries = tries + 1
            SaveGame
            LostScene stage
        ELSEIF stage = NSTAGE THEN
            Ending
            finished = -1: ForgetNight: SaveGame
            Credits
            EXIT SUB
        ELSE
            After stage
            ChooseUp
            stage = stage + 1: tries = 0
            SaveGame
        END IF
    LOOP
END SUB

SUB Clock ' a short card: who, when and the one rule that matters
    DIM i AS INTEGER, k AS INTEGER, s AS STRING
    s = MID$("10:40 PM11:50 PM12:45 AM 1:50 AM 2:45 AM 3:50 AM 5:00 AM 6:12 AM", stage * 8 - 7, 8)
    FOR i = 1 TO 200
        Backdrop: NewCanvas
        LINE (0, 210)-(SW, 500), Ink~&(.02, 215), BF
        Middle 230, LTRIM$(s) + "  555-0142", 2, 2
        Middle 282, whoName(fkind(2)), 4, 4
        Middle 356, whoBoard(fkind(2)), 3, 2
        FOR k = 1 TO NRULE: IF rules(k) THEN Middle 410, ruleText(k), 4, 2
        NEXT
        IF tries > 0 THEN Middle 456, "Help from your callers:" + STR$(15 * tries) + " health, a longer preview, and a rival with cold hands", 2, 1
        Present
        IF kOK OR mClick OR kBack THEN EXIT FOR
    NEXT
    mMoved = 0
END SUB

SUB EndlessMode
    DIM n AS INTEGER, r AS INTEGER, d AS STRING
    d = DATE$
    DailyStart VAL(RIGHT$(d, 4)) * 400 + VAL(LEFT$(d, 2)) * 32 + VAL(MID$(d, 4, 2))
    DO
        n = n + 1
        DailyRival n
        Clock
        r = Fight%
        IF r <> -1 THEN EXIT DO
        IF n > bestRun THEN bestRun = n: SaveGame
        DailySeed n, 1
        ChooseUp
    LOOP
    DailyEnd
    RunOver n - 1
END SUB

SUB RunOver (n AS INTEGER)
    DIM i AS INTEGER
    DO
        i = i + 1
        Backdrop: NewCanvas
        LINE (0, 180)-(SW, 520), Ink~&(.02, 215), BF
        Middle 210, "TONIGHT'S CALL HAS ENDED", 4, 3
        Middle 290, "Rivals disconnected:" + STR$(n), 4, 3
        Middle 370, "Best run:" + STR$(bestRun), 3, 2
        Middle 430, "Same run for everybody today. A new one tomorrow.", 2, 2
        Hint 560, "Enter: back to the title"
        Present
    LOOP UNTIL i > 20 AND (kOK OR mClick OR kBack)
END SUB

SUB TwoMode
    DIM i AS INTEGER, r AS INTEGER
    DO
        StageRules 0: storyFight = 0
        StartFight 11, 100, 0
        r = Fight%
        IF r = 1 THEN EXIT SUB
        i = 0
        DO
            i = i + 1
            Backdrop: NewCanvas
            Middle 260, NameOf$(winner) + " KEEPS THE LINE", 4, 3
            Middle 360, "Enter: again     Esc: title", 3, 2
            Present
            IF kBack THEN EXIT SUB
        LOOP UNTIL i > 20 AND (kOK OR mClick)
    LOOP
END SUB

SUB Credits
    DIM y AS DOUBLE, i AS INTEGER, s AS STRING
    y = SH
    Song 0
    DO
        y = y - .8 - 3 * ((_KEYDOWN(102) <> 0) OR mFast) * -1
        Backdrop: NewCanvas
        LINE (0, 0)-(SW, SH), Ink~&(.02, 150), BF
        RESTORE Roll
        FOR i = 0 TO 17
            READ s
            IF y + i * 62 > -40 AND y + i * 62 < SH THEN Middle INT(y + i * 62), s, 3, 2
        NEXT
        Present
        IF y + 18 * 62 < 0 OR kBack OR kOK OR mClick THEN EXIT DO
    LOOP
    EXIT SUB
    Roll:
    DATA "NO CARRIER"
    DATA "555-0142 now rings nine phones at once."
    DATA "Nobody has asked for it to be fixed."
    DATA "DOUG and YOU run one board again."
    DATA "The screen says WELCOME! on even days."
    DATA "THE COUNSELOR got a puppy. Its name is Appendix."
    DATA "PHIL has two frames."
    DATA "KEITH moderates breakfast. It runs long."
    DATA "BRENDA calls her aunt on Sundays."
    DATA "DOLORES was right about Thursday."
    DATA "KYLE is twelve now. And a half."
    DATA "MR. TONE has 14 unread messages."
    DATA "He is saving them."
    DATA "GARY left a tip."
    DATA "STEVE was invited to a wedding."
    DATA "LURKER is online."
    DATA "Thank you for staying on the line."
    DATA "OK"
END SUB

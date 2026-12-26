$CONSOLE:ONLY
OPTION _EXPLICIT
' PROOF.BAS - Magazine proofreader for qbarrage (docs/math.md)
' Every line is <= 72 characters. Pure QB64-PE BASIC, offline.

CONST PAGELEN = 55 ' printed lines per magazine page
CONST REACH = 60 ' how far the guide looks for the next match
CONST SYNCLEN = 4 ' matching codes in a row that count as back on track

REDIM SHARED tCode(1 TO 1) AS STRING ' codes of the typed file
REDIM SHARED pCode(1 TO 1) AS STRING ' codes of the printed sheet
DIM SHARED tN AS LONG, pN AS LONG

CHDIR _STARTDIR$

IF _COMMANDCOUNT = 0 THEN
    IF NOT RunSelfTest% THEN SYSTEM 1
    DIM inPath AS STRING
    LINE INPUT "File to proofread: ", inPath
    inPath = _TRIM$(inPath)
    IF LEN(inPath) = 0 THEN SYSTEM 0
    PrintReport inPath, 0
    SYSTEM 0
END IF

DIM arg1 AS STRING
arg1 = COMMAND$(1)
IF arg1 = "--selftest" THEN
    IF RunSelfTest% THEN SYSTEM 0 ELSE SYSTEM 1
ELSEIF arg1 = "--codes" AND _COMMANDCOUNT >= 2 THEN
    PrintReport COMMAND$(2), -1
    SYSTEM 0
ELSEIF arg1 = "--pages" AND _COMMANDCOUNT >= 2 THEN
    PrintReport COMMAND$(2), -2
    SYSTEM 0
ELSEIF arg1 = "--page" AND _COMMANDCOUNT >= 3 THEN
    DIM pageNo AS LONG
    pageNo = VAL(COMMAND$(2))
    IF pageNo < 1 THEN PRINT "ERROR: pages start at 1": SYSTEM 2
    PrintReport COMMAND$(3), pageNo
    SYSTEM 0
ELSEIF arg1 = "--enter" THEN
    IF _COMMANDCOUNT <> 3 THEN
        PRINT "Usage: proof --enter MYGAME.BAS QBARRAGE.chk"
        SYSTEM 2
    END IF
    ON ERROR GOTO EntryError
    IF EnterLines%(COMMAND$(2), COMMAND$(3)) THEN SYSTEM 0
    SYSTEM 1
ELSEIF arg1 = "--check" AND _COMMANDCOUNT >= 3 THEN
    IF CheckAgainstSheet%(COMMAND$(2), COMMAND$(3)) THEN
        SYSTEM 0
    ELSE
        SYSTEM 1
    END IF
ELSE
    PrintReport arg1, 0
    SYSTEM 0
END IF

EntryError:
PRINT "STOP: file or input error. Check the saved file."
SYSTEM 2

FUNCTION IsWordChar% (a AS LONG)
    IF (a >= 65 AND a <= 90) OR (a >= 48 AND a <= 57) THEN
        IsWordChar% = -1: EXIT FUNCTION
    END IF
    IF (a >= 35 AND a <= 38) OR a = 33 THEN
        IsWordChar% = -1: EXIT FUNCTION
    END IF
    IF a = 95 OR a = 46 THEN ' _DELAY .5
        IsWordChar% = -1: EXIT FUNCTION
    END IF
    IsWordChar% = 0
END FUNCTION

FUNCTION NormLine$ (raw AS STRING)
    DIM o AS STRING, ch AS STRING
    DIM i AS LONG, a AS LONG, lastA AS LONG
    DIM inQ AS INTEGER, pend AS INTEGER
    inQ = 0: pend = 0: lastA = 0
    FOR i = 1 TO LEN(raw)
        ch = MID$(raw, i, 1)
        a = ASC(ch)
        IF a = 34 THEN
            inQ = NOT inQ: pend = 0
            o = o + ch: lastA = a
        ELSEIF inQ THEN
            o = o + ch: lastA = a
        ELSEIF a = 32 OR a = 9 THEN
            pend = -1
        ELSE
            IF a >= 97 AND a <= 122 THEN a = a - 32
            IF pend AND LEN(o) > 0 THEN
                IF IsWordChar%(lastA) AND IsWordChar%(a) THEN
                    o = o + " "
                END IF
            END IF
            pend = 0
            o = o + CHR$(a)
            lastA = a
        END IF
    NEXT i
    NormLine$ = o
END FUNCTION

FUNCTION Hex2$ (v AS LONG)
    DIM h AS STRING
    h = "0123456789ABCDEF"
    Hex2$ = MID$(h, (v \ 16) + 1, 1) + MID$(h, (v MOD 16) + 1, 1)
END FUNCTION

FUNCTION Hex1$ (v AS LONG)
    Hex1$ = MID$("0123456789ABCDEF", (v MOD 16) + 1, 1)
END FUNCTION

SUB LineProof (raw AS STRING, cOut AS LONG, codeOut AS STRING)
    DIM n AS STRING, i AS LONG, s AS LONG
    n = NormLine$(raw)
    s = 0
    FOR i = 1 TO LEN(n)
        s = (s + i * ASC(MID$(n, i, 1))) MOD 251
    NEXT i
    cOut = s
    codeOut = Hex2$(s) + Hex1$(LEN(n) MOD 16)
END SUB

FUNCTION RunSelfTest% ()
    DIM sample AS STRING, code AS STRING, c1 AS LONG, c2 AS LONG
    DIM s1 AS LONG, s2 AS LONG, c2code AS STRING
    sample = "10 PRINT " + CHR$(34) + "SYSOP READY" + CHR$(34)
    LineProof sample, c1, code
    LineProof "20 END", c2, c2code
    s1 = c1 MOD 251: s2 = s1
    s1 = (s1 + c2) MOD 251: s2 = (s2 + s1) MOD 251
    IF code = "F45" AND s1 = ((244 + c2) MOD 251) THEN
        PRINT "SELFTEST PASS (sample=" + code + ")"
        RunSelfTest% = -1
    ELSE
        PRINT "SELFTEST FAIL (got=" + code + " want=F45)"
        RunSelfTest% = 0
    END IF
END FUNCTION

FUNCTION StripCR$ (s AS STRING)
    IF LEN(s) > 0 AND RIGHT$(s, 1) = CHR$(13) THEN
        StripCR$ = LEFT$(s, LEN(s) - 1)
    ELSE
        StripCR$ = s
    END IF
END FUNCTION

FUNCTION Num$ (v AS LONG)
    Num$ = _TRIM$(STR$(v))
END FUNCTION

SUB PrintReport (path AS STRING, mode AS LONG)
    ' mode 0 = every line, -1 = codes only, -2 = page checkpoints only,
    ' 1 and up = that printed page only
    IF NOT _FILEEXISTS(path) THEN
        PRINT "ERROR: file not found: " + path
        SYSTEM 2
    END IF
    DIM fh AS LONG, ln AS LONG, c AS LONG, s1 AS LONG, s2 AS LONG
    DIM raw AS STRING, code AS STRING, pg AS LONG
    fh = FREEFILE
    OPEN path FOR INPUT AS #fh
    DO WHILE NOT EOF(fh)
        LINE INPUT #fh, raw
        raw = StripCR$(raw)
        ln = ln + 1
        pg = (ln - 1) \ PAGELEN + 1
        LineProof raw, c, code
        s1 = (s1 + c) MOD 251
        s2 = (s2 + s1) MOD 251
        IF mode = -1 THEN
            PRINT Num$(ln) + " " + code
        ELSEIF mode = 0 OR mode = pg THEN
            PRINT RIGHT$("   " + Num$(ln), 4) + ": " + code;
            PRINT " | " + raw
        END IF
        IF ln MOD PAGELEN = 0 THEN
            IF mode = 0 OR mode = -2 OR mode = pg THEN
                PRINT "PAGE " + Num$(pg) + " CHECKPOINT @ LINE ";
                PRINT Num$(ln) + ": S1=" + Hex2$(s1);
                PRINT " S2=" + Hex2$(s2)
            END IF
        END IF
    LOOP
    CLOSE #fh
    IF mode = -1 THEN
        PRINT "PROG " + Hex2$(s1) + " " + Hex2$(s2) + " " + Num$(ln)
    ELSE
        PRINT "PROG S1=" + Hex2$(s1) + " S2=" + Hex2$(s2);
        PRINT " LINES=" + Num$(ln)
    END IF
END SUB

' --- RECOVERY GUIDE: where a line was dropped, added or mistyped ---

FUNCTION Where$ (j AS LONG)
    DIM s AS STRING
    s = "(page " + Num$((j - 1) \ PAGELEN + 1)
    Where$ = s + " row " + Num$((j - 1) MOD PAGELEN + 1) + ")"
END FUNCTION

FUNCTION Span$ (word AS STRING, a AS LONG, b AS LONG)
    IF a = b THEN
        Span$ = word + " " + Num$(a)
    ELSE
        Span$ = word + "s " + Num$(a) + "-" + Num$(b)
    END IF
END FUNCTION

FUNCTION InSync% (i AS LONG, j AS LONG)
    DIM k AS LONG
    InSync% = 0
    FOR k = 0 TO SYNCLEN - 1
        IF i + k > tN AND j + k > pN THEN EXIT FOR
        IF i + k > tN OR j + k > pN THEN EXIT FUNCTION
        IF tCode(i + k) <> pCode(j + k) THEN EXIT FUNCTION
    NEXT k
    InSync% = -1
END FUNCTION

SUB PrintGuide
    ' Advice only. The codes and S1/S2 alone decide PASS or FAIL.
    DIM i AS LONG, j AS LONG, a AS LONG, b AS LONG, w AS LONG
    DIM c AS LONG, ta AS LONG, tb AS LONG, maxB AS LONG, lo AS LONG
    DIM found AS LONG, okRun AS LONG, hints AS LONG, s AS STRING
    PRINT "GUIDE (rows are yours, lines are printed)"
    i = 1: j = 1
    DO WHILE i <= tN OR j <= pN
        IF i <= tN AND j <= pN THEN
            IF tCode(i) = pCode(j) THEN
                i = i + 1: j = j + 1: okRun = okRun + 1
                _CONTINUE
            END IF
        END IF
        IF hints >= 8 THEN
            PRINT "MORE: fix these first, then check again."
            EXIT DO
        END IF
        found = 0: maxB = 1
        IF i > tN THEN
            a = 0: b = pN - j + 1: found = 1
        ELSEIF j > pN THEN
            a = tN - i + 1: b = 0: found = 1
        ELSE
            FOR w = 1 TO REACH
                FOR c = -w TO w
                    ta = w: tb = w
                    IF c < 0 THEN ta = w + c
                    IF c > 0 THEN tb = w - c
                    IF i + ta <= tN + 1 AND j + tb <= pN + 1 THEN
                        IF InSync%(i + ta, j + tb) THEN
                            found = found + 1
                            IF found = 1 THEN a = ta: b = tb
                            IF tb > maxB THEN maxB = tb
                        END IF
                    END IF
                NEXT c
                IF found > 0 THEN EXIT FOR
            NEXT w
        END IF
        IF found = 0 THEN
            PRINT "LOST: nothing lines up from printed line ";
            PRINT Num$(j) + " " + Where$(j) + "."
            EXIT DO
        END IF
        hints = hints + 1
        IF found > 1 THEN
            PRINT "UNCLEAR: repeated codes allow " + Num$(found);
            PRINT " readings near row " + Num$(i) + "."
            s = Span$("printed line", j, j + maxB - 1)
            PRINT "  Compare " + s + " " + Where$(j) + " by eye."
            hints = hints + 1
        ELSEIF a = 0 THEN
            lo = j
            DO WHILE j - lo < okRun
                IF pCode(lo - 1) <> pCode(lo - 1 + b) THEN EXIT DO
                lo = lo - 1
            LOOP
            s = Span$("printed line", lo, j + b - 1)
            IF lo < j THEN s = Num$(b) + " of " + s
            PRINT "MISSING: " + s + " " + Where$(lo) + "."
            IF lo < j THEN PrintRepeatNote: hints = hints + 1
        ELSEIF b = 0 THEN
            lo = i
            DO WHILE i - lo < okRun
                IF tCode(lo - 1) <> tCode(lo - 1 + a) THEN EXIT DO
                lo = lo - 1
            LOOP
            s = "your " + Span$("row", lo, i + a - 1) + ", "
            IF lo < i THEN s = Num$(a) + " of " + s
            IF j > pN THEN
                s = s + "after the last printed line"
            ELSE
                s = s + "before printed line " + Num$(j)
                s = s + " " + Where$(j)
            END IF
            PRINT "EXTRA: " + s + "."
            IF lo < i THEN PrintRepeatNote: hints = hints + 1
        ELSE
            s = "your " + Span$("row", i, i + a - 1)
            IF a = b THEN
                s = "RETYPE: " + s + ", "
            ELSE
                s = "COMPARE: " + s + " with "
            END IF
            s = s + Span$("printed line", j, j + b - 1)
            PRINT s + " " + Where$(j) + "."
        END IF
        i = i + a: j = j + b: okRun = 0
    LOOP
END SUB

SUB PrintRepeatNote
    PRINT "  Their codes repeat, so compare them all by eye."
END SUB

FUNCTION CheckAgainstSheet% (srcPath AS STRING, chkPath AS STRING)
    IF NOT _FILEEXISTS(srcPath) OR NOT _FILEEXISTS(chkPath) THEN
        PRINT "ERROR: missing source or checksum file"
        CheckAgainstSheet% = 0: EXIT FUNCTION
    END IF
    DIM expS1 AS STRING, expS2 AS STRING, expLines AS LONG
    DIM fh AS LONG, lineIn AS STRING, p1 AS LONG, p2 AS LONG
    fh = FREEFILE
    OPEN chkPath FOR INPUT AS #fh
    DO WHILE NOT EOF(fh)
        LINE INPUT #fh, lineIn
        lineIn = _TRIM$(StripCR$(lineIn))
        IF LEFT$(lineIn, 5) = "PROG " THEN
            p1 = INSTR(6, lineIn, " ")
            IF p1 > 6 THEN p2 = INSTR(p1 + 1, lineIn, " ") ELSE p2 = 0
            IF p1 > 6 AND p2 > p1 THEN
                expS1 = MID$(lineIn, 6, p1 - 6)
                expS2 = MID$(lineIn, p1 + 1, p2 - p1 - 1)
                expLines = VAL(MID$(lineIn, p2 + 1))
            END IF
        ELSEIF LEN(lineIn) > 0 THEN
            p1 = INSTR(lineIn, " ")
            IF p1 > 0 THEN
                pN = pN + 1
                REDIM _PRESERVE pCode(1 TO pN) AS STRING
                pCode(pN) = _TRIM$(MID$(lineIn, p1 + 1))
            END IF
        END IF
    LOOP
    CLOSE #fh

    DIM c AS LONG, s1 AS LONG, s2 AS LONG, errs AS LONG, ln AS LONG
    DIM raw AS STRING, code AS STRING, want AS STRING, hint AS STRING
    fh = FREEFILE
    OPEN srcPath FOR INPUT AS #fh
    DO WHILE NOT EOF(fh)
        LINE INPUT #fh, raw
        LineProof StripCR$(raw), c, code
        s1 = (s1 + c) MOD 251
        s2 = (s2 + s1) MOD 251
        tN = tN + 1
        REDIM _PRESERVE tCode(1 TO tN) AS STRING
        tCode(tN) = code
        want = ""
        IF tN <= pN THEN want = pCode(tN)
        IF code <> want THEN errs = errs + 1
    LOOP
    CLOSE #fh
    IF errs > 0 OR tN <> pN THEN PrintGuide

    ' Row by row list, cut short so the guide stays on the screen
    DIM shown AS LONG
    FOR ln = 1 TO tN
        code = tCode(ln)
        want = ""
        IF ln <= pN THEN want = pCode(ln)
        IF code <> want THEN
            shown = shown + 1
            IF shown > 10 THEN
                PRINT "... and " + Num$(errs - 10) + " more rows differ"
                EXIT FOR
            END IF
            IF ln > pN THEN
                PRINT "EXTRA line " + Num$(ln) + ": " + code
            ELSE
                IF RIGHT$(code, 1) <> RIGHT$(want, 1) THEN
                    hint = "length changed: dropped/extra char"
                ELSE
                    hint = "same length: typo or swapped chars"
                END IF
                PRINT "MISMATCH line " + Num$(ln);
                PRINT ": got " + code + " want " + want;
                PRINT " (" + hint + ")"
            END IF
        END IF
    NEXT ln

    IF tN <> expLines THEN
        errs = errs + 1
        PRINT "LINE COUNT mismatch: got " + Num$(tN);
        PRINT " want " + Num$(expLines)
    END IF
    IF Hex2$(s1) <> expS1 OR Hex2$(s2) <> expS2 THEN
        errs = errs + 1
        PRINT "PROG CODE mismatch: got S1=" + Hex2$(s1);
        PRINT " S2=" + Hex2$(s2) + " want S1=" + expS1;
        PRINT " S2=" + expS2
    END IF
    IF errs = 0 THEN
        PRINT "PROOF CHECK PASS (" + Num$(tN) + " lines, ";
        PRINT "S1=" + Hex2$(s1) + " S2=" + Hex2$(s2) + ")"
        CheckAgainstSheet% = -1
    ELSE
        PRINT "PROOF CHECK FAIL (" + Num$(errs) + " issue(s))"
        CheckAgainstSheet% = 0
    END IF
END FUNCTION

' Require numbered rows and a consistent trailer before appending.
FUNCTION EntrySheet% (sheet AS STRING)
    DIM f AS LONG, s AS STRING, prefix AS STRING, code AS STRING
    DIM c AS LONG, a AS LONG, b AS LONG, last AS STRING
    IF NOT _FILEEXISTS(sheet) THEN EXIT FUNCTION
    f = FREEFILE
    OPEN sheet FOR INPUT AS #f
    DO WHILE NOT EOF(f)
        LINE INPUT #f, s
        s = StripCR$(s)
        IF LEFT$(s, 5) = "PROG " THEN
            last = "PROG " + Hex2$(a) + " " + Hex2$(b)
            last = last + " " + Num$(pN)
            IF s = last AND pN > 0 AND EOF(f) THEN EntrySheet% = -1
            EXIT DO
        END IF
        prefix = Num$(pN + 1) + " "
        code = RIGHT$(s, 3)
        IF s <> prefix + code THEN EXIT DO
        c = VAL("&H" + LEFT$(code, 2))
        IF c > 250 OR Hex2$(c) <> LEFT$(code, 2) THEN EXIT DO
        IF INSTR("0123456789ABCDEF", RIGHT$(code, 1)) = 0 THEN EXIT DO
        a = (a + c) MOD 251: b = (b + a) MOD 251
        pN = pN + 1
        REDIM _PRESERVE pCode(1 TO pN) AS STRING
        pCode(pN) = code
    LOOP
    CLOSE #f
END FUNCTION

FUNCTION EnterLines% (dest AS STRING, sheet AS STRING)
    DIM f AS LONG, n AS LONG, raw AS STRING, code AS STRING
    DIM c AS LONG, j AS LONG, tail AS STRING * 1
    IF NOT EntrySheet%(sheet) THEN
        PRINT "STOP: missing or invalid checksum sheet"
        EXIT FUNCTION
    END IF
    f = FREEFILE
    n = 1
    IF _FILEEXISTS(dest) THEN
        OPEN dest FOR INPUT AS #f
        DO WHILE NOT EOF(f)
            LINE INPUT #f, raw
            LineProof StripCR$(raw), c, code
            IF n > pN THEN
                CLOSE #f
                PRINT "STOP: extra file line " + Num$(n)
                EXIT FUNCTION
            END IF
            IF code <> pCode(n) THEN
                CLOSE #f
                PRINT "STOP: file line " + Num$(n) + " " + Where$(n)
                EXIT FUNCTION
            END IF
            n = n + 1
        LOOP
        CLOSE #f
        OPEN dest FOR BINARY AS #f
        IF LOF(f) > 0 THEN GET #f, LOF(f), tail
        CLOSE #f
        IF n > 1 AND n <= pN AND tail <> CHR$(10) THEN
            PRINT "STOP: add a newline after the last saved line"
            EXIT FUNCTION
        END IF
        IF n > 1 THEN
            PRINT "RESUME: lines 1-" + Num$(n - 1) + " verified"
        END IF
    END IF
    DO WHILE n <= pN
        PRINT "Line " + Num$(n) + " " + Where$(n) + " (*Q stops)";
        LINE INPUT " > ", raw
        raw = StripCR$(raw)
        IF UCASE$(raw) = "*Q" THEN EnterLines% = -1: EXIT FUNCTION
        LineProof raw, c, code
        IF code = pCode(n) THEN
            OPEN dest FOR APPEND AS #f
            PRINT #f, raw
            CLOSE #f
            n = n + 1
        ELSE
            PRINT CHR$(7) + "REFUSED line " + Num$(n);
            PRINT " " + Where$(n) + " want " + pCode(n)
            FOR j = n + 1 TO n + 2
                IF j > pN THEN EXIT FOR
                IF code = pCode(j) THEN
                    PRINT "Maybe line " + Num$(j) + ". Skipped one?"
                    EXIT FOR
                END IF
            NEXT j
        END IF
    LOOP
    pN = 0
    EnterLines% = CheckAgainstSheet%(dest, sheet)
END FUNCTION

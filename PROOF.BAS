$CONSOLE:ONLY
OPTION _EXPLICIT
' PROOF.BAS - Magazine proofreader for qbarrage (docs/math.md)
' Every line is <= 72 characters. Pure QB64-PE BASIC, offline.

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

FUNCTION IsWordChar% (a AS LONG)
    IF (a >= 65 AND a <= 90) OR (a >= 48 AND a <= 57) THEN
        IsWordChar% = -1: EXIT FUNCTION
    END IF
    IF a = 36 OR a = 37 OR a = 38 OR a = 33 OR a = 35 THEN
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

SUB PrintReport (path AS STRING, compact AS INTEGER)
    IF NOT _FILEEXISTS(path) THEN
        PRINT "ERROR: file not found: " + path
        SYSTEM 2
    END IF
    DIM fh AS LONG, ln AS LONG, c AS LONG, s1 AS LONG, s2 AS LONG
    DIM raw AS STRING, code AS STRING
    fh = FREEFILE
    OPEN path FOR INPUT AS #fh
    DO WHILE NOT EOF(fh)
        LINE INPUT #fh, raw
        raw = StripCR$(raw)
        ln = ln + 1
        LineProof raw, c, code
        s1 = (s1 + c) MOD 251
        s2 = (s2 + s1) MOD 251
        IF compact THEN
            PRINT _TRIM$(STR$(ln)) + " " + code
        ELSE
            DIM pad AS STRING
            pad = RIGHT$("   " + _TRIM$(STR$(ln)), 4)
            PRINT pad + ": " + code + " | " + raw
        END IF
    LOOP
    CLOSE #fh
    DIM lnS AS STRING: lnS = _TRIM$(STR$(ln))
    IF compact THEN
        PRINT "PROG " + Hex2$(s1) + " " + Hex2$(s2) + " " + lnS
    ELSE
        PRINT "PROG S1=" + Hex2$(s1) + " S2=" + Hex2$(s2);
        PRINT " LINES=" + lnS
    END IF
END SUB

FUNCTION CheckAgainstSheet% (srcPath AS STRING, chkPath AS STRING)
    IF NOT _FILEEXISTS(srcPath) OR NOT _FILEEXISTS(chkPath) THEN
        PRINT "ERROR: missing source or checksum file"
        CheckAgainstSheet% = 0: EXIT FUNCTION
    END IF
    DIM expCodes() AS STRING, expCount AS LONG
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
                expCount = expCount + 1
                REDIM _PRESERVE expCodes(1 TO expCount) AS STRING
                expCodes(expCount) = _TRIM$(MID$(lineIn, p1 + 1))
            END IF
        END IF
    LOOP
    CLOSE #fh

    DIM ln AS LONG, c AS LONG, s1 AS LONG, s2 AS LONG, errs AS LONG
    DIM raw AS STRING, code AS STRING, want AS STRING, hint AS STRING
    fh = FREEFILE
    OPEN srcPath FOR INPUT AS #fh
    DO WHILE NOT EOF(fh)
        LINE INPUT #fh, raw
        raw = StripCR$(raw)
        ln = ln + 1
        LineProof raw, c, code
        s1 = (s1 + c) MOD 251
        s2 = (s2 + s1) MOD 251
        IF ln <= expCount THEN
            want = expCodes(ln)
            IF code <> want THEN
                errs = errs + 1
                IF RIGHT$(code, 1) <> RIGHT$(want, 1) THEN
                    hint = "length changed: dropped/extra char"
                ELSE
                    hint = "same length: typo or swapped chars"
                END IF
                PRINT "MISMATCH line " + _TRIM$(STR$(ln));
                PRINT ": got " + code + " want " + want;
                PRINT " (" + hint + ")"
            END IF
        ELSE
            errs = errs + 1
            PRINT "EXTRA line " + _TRIM$(STR$(ln)) + ": " + code
        END IF
    LOOP
    CLOSE #fh

    IF ln <> expLines THEN
        errs = errs + 1
        PRINT "LINE COUNT mismatch: got " + _TRIM$(STR$(ln));
        PRINT " want " + _TRIM$(STR$(expLines))
    END IF
    IF Hex2$(s1) <> expS1 OR Hex2$(s2) <> expS2 THEN
        errs = errs + 1
        PRINT "PROG CODE mismatch: got S1=" + Hex2$(s1);
        PRINT " S2=" + Hex2$(s2) + " want S1=" + expS1;
        PRINT " S2=" + expS2
    END IF
    IF errs = 0 THEN
        PRINT "PROOF CHECK PASS (" + _TRIM$(STR$(ln)) + " lines, ";
        PRINT "S1=" + Hex2$(s1) + " S2=" + Hex2$(s2) + ")"
        CheckAgainstSheet% = -1
    ELSE
        PRINT "PROOF CHECK FAIL (" + _TRIM$(STR$(errs)) + " issue(s))"
        CheckAgainstSheet% = 0
    END IF
END FUNCTION

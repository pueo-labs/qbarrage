$CONSOLE:ONLY
OPTION _EXPLICIT

' AUDIT.BAS - Language-rule and formatting auditor for qbarrage.
' Enforces: QB64-PE BASIC only, no external library declarations,
' no external $INCLUDE, no C/C++/shared-lib references, sockets
' restricted to NETPLAY.BAS, clean-room terms, and <= 72 chars/line
' in QBARRAGE.BAS, PROOF.BAS, STARTER.BAS and the steps.

DIM SHARED gViolations AS LONG
DIM SHARED gFilesChecked AS LONG
DIM SHARED gRootMode AS INTEGER

DIM targetDir AS STRING
CHDIR _STARTDIR$

IF _COMMANDCOUNT >= 1 THEN
    targetDir = COMMAND$(1)
    gRootMode = 0
ELSE
    targetDir = _STARTDIR$
    gRootMode = -1
END IF

targetDir = TrimTrailingSep$(targetDir)
IF NOT _DIREXISTS(targetDir) THEN
    PRINT "AUDIT ERROR: directory not found: " + targetDir
    SYSTEM 2
END IF

ScanDirectory targetDir, ""

IF gViolations = 0 THEN
    PRINT "AUDIT PASS (" + _TRIM$(STR$(gFilesChecked)) + " files checked)"
    SYSTEM 0
ELSE
    PRINT "AUDIT FAIL (" + _TRIM$(STR$(gViolations)) + " violations in " + _TRIM$(STR$(gFilesChecked)) + " files)"
    SYSTEM 1
END IF

FUNCTION TrimTrailingSep$ (p AS STRING)
    DIM s AS STRING
    s = p
    DO WHILE LEN(s) > 1 AND (RIGHT$(s, 1) = "/" OR RIGHT$(s, 1) = "\")
        IF LEN(s) = 3 AND MID$(s, 2, 1) = ":" THEN EXIT DO
        s = LEFT$(s, LEN(s) - 1)
    LOOP
    TrimTrailingSep$ = s
END FUNCTION

FUNCTION JoinPath$ (baseDir AS STRING, child AS STRING)
    IF RIGHT$(baseDir, 1) = "/" OR RIGHT$(baseDir, 1) = "\" THEN
        JoinPath$ = baseDir + child
    ELSE
        JoinPath$ = baseDir + "/" + child
    END IF
END FUNCTION

FUNCTION ShouldSkipDir% (relName AS STRING)
    DIM u AS STRING
    u = UCASE$(relName)
    IF u = ".GIT" OR u = ".AGENTS" OR u = ".GITHUB" THEN
        ShouldSkipDir% = -1: EXIT FUNCTION
    END IF
    IF gRootMode THEN
        IF u = "BUILD" OR u = "LISTING" OR u = "INTERNAL" OR u = "DOCS" OR u = "TOOLS" OR u = "TEST" THEN
            ShouldSkipDir% = -1: EXIT FUNCTION
        END IF
    END IF
    ShouldSkipDir% = 0
END FUNCTION

FUNCTION GetExtUpper$ (nameOnly AS STRING)
    DIM i AS LONG
    FOR i = LEN(nameOnly) TO 1 STEP -1
        IF MID$(nameOnly, i, 1) = "." THEN
            GetExtUpper$ = UCASE$(MID$(nameOnly, i))
            EXIT FUNCTION
        END IF
    NEXT i
    GetExtUpper$ = ""
END FUNCTION

FUNCTION IsForbiddenSourceExt% (extUpper AS STRING)
    DIM bad AS STRING
    bad = "|" + "." + "C" + "|" + "." + "CC" + "|" + "." + "CPP" + "|"
    bad = bad + "." + "CXX" + "|" + "." + "H" + "|" + "." + "HH" + "|"
    bad = bad + "." + "HPP" + "|" + "." + "DLL" + "|" + "." + "SO" + "|"
    bad = bad + "." + "DYLIB" + "|" + "." + "PY" + "|" + "." + "JS" + "|"
    bad = bad + "." + "TS" + "|" + "." + "RS" + "|" + "." + "GO" + "|"
    bad = bad + "." + "JAVA" + "|" + "." + "CS" + "|" + "." + "O" + "|"
    bad = bad + "." + "OBJ" + "|" + "." + "LIB" + "|" + "." + "A" + "|"
    IF LEN(extUpper) > 0 AND INSTR(bad, "|" + extUpper + "|") > 0 THEN
        IsForbiddenSourceExt% = -1
    ELSE
        IsForbiddenSourceExt% = 0
    END IF
END FUNCTION

SUB ReportViolation (relPath AS STRING, lineNum AS LONG, msg AS STRING)
    gViolations = gViolations + 1
    IF lineNum > 0 THEN
        PRINT "FAIL: " + relPath + ":" + _TRIM$(STR$(lineNum)) + ": " + msg
    ELSE
        PRINT "FAIL: " + relPath + ": " + msg
    END IF
END SUB

SUB ScanDirectory (dirPath AS STRING, relPrefix AS STRING)
    DIM entries() AS STRING
    DIM count AS LONG
    DIM f AS STRING
    DIM sep AS STRING
    sep = "/"
    f = _FILES$(dirPath + sep + "*")
    DO WHILE LEN(f) > 0
        IF f <> "./" AND f <> "../" AND f <> ".\" AND f <> "..\" AND f <> "." AND f <> ".." THEN
            count = count + 1
            REDIM _PRESERVE entries(1 TO count) AS STRING
            entries(count) = f
        END IF
        f = _FILES$
    LOOP

    DIM i AS LONG
    DIM entry AS STRING
    DIM isDir AS INTEGER
    DIM cleanName AS STRING
    DIM fullPath AS STRING
    DIM relPath AS STRING
    DIM extU AS STRING

    FOR i = 1 TO count
        entry = entries(i)
        isDir = 0
        IF RIGHT$(entry, 1) = "/" OR RIGHT$(entry, 1) = "\" THEN
            isDir = -1
            cleanName = LEFT$(entry, LEN(entry) - 1)
        ELSE
            cleanName = entry
        END IF

        fullPath = JoinPath$(dirPath, cleanName)
        IF LEN(relPrefix) > 0 THEN
            relPath = relPrefix + "/" + cleanName
        ELSE
            relPath = cleanName
        END IF

        IF isDir THEN
            IF NOT ShouldSkipDir%(cleanName) THEN
                ScanDirectory fullPath, relPath
            END IF
        ELSE
            gFilesChecked = gFilesChecked + 1
            extU = GetExtUpper$(cleanName)
            IF IsForbiddenSourceExt%(extU) THEN
                ReportViolation relPath, 0, "non-BASIC source or binary artifact in product tree (" + extU + ")"
            ELSEIF extU = ".BAS" OR extU = ".BI" OR extU = ".BM" THEN
                AuditBasicFile fullPath, relPath, UCASE$(cleanName)
            END IF
        END IF
    NEXT i
END SUB

FUNCTION IsIdentChar% (c AS STRING)
    IF LEN(c) = 0 THEN IsIdentChar% = 0: EXIT FUNCTION
    DIM a AS LONG
    a = ASC(c)
    IF (a >= 65 AND a <= 90) OR (a >= 97 AND a <= 122) OR (a >= 48 AND a <= 57) OR a = 95 THEN
        IsIdentChar% = -1
    ELSE
        IsIdentChar% = 0
    END IF
END FUNCTION

FUNCTION HasToken% (upperLine AS STRING, tok AS STRING)
    DIM posn AS LONG
    DIM startPos AS LONG
    DIM beforeOk AS INTEGER
    DIM afterOk AS INTEGER
    DIM prevC AS STRING
    DIM nextC AS STRING
    startPos = 1
    DO
        posn = INSTR(startPos, upperLine, tok)
        IF posn = 0 THEN EXIT DO
        IF posn = 1 THEN
            beforeOk = -1
        ELSE
            prevC = MID$(upperLine, posn - 1, 1)
            beforeOk = NOT IsIdentChar%(prevC)
        END IF
        IF posn + LEN(tok) - 1 >= LEN(upperLine) THEN
            afterOk = -1
        ELSE
            nextC = MID$(upperLine, posn + LEN(tok), 1)
            afterOk = NOT IsIdentChar%(nextC)
        END IF
        IF beforeOk AND afterOk THEN
            HasToken% = -1
            EXIT FUNCTION
        END IF
        startPos = posn + 1
    LOOP
    HasToken% = 0
END FUNCTION

FUNCTION HasExtRef% (upperLine AS STRING, extTok AS STRING)
    ' Matches filename.extTok where char before '.' is ident and char after extTok is not ident.
    DIM posn AS LONG
    DIM startPos AS LONG
    DIM prevC AS STRING
    DIM nextC AS STRING
    startPos = 1
    DO
        posn = INSTR(startPos, upperLine, extTok)
        IF posn = 0 THEN EXIT DO
        IF posn > 1 THEN
            prevC = MID$(upperLine, posn - 1, 1)
            IF IsIdentChar%(prevC) THEN
                IF posn + LEN(extTok) - 1 >= LEN(upperLine) THEN
                    HasExtRef% = -1: EXIT FUNCTION
                ELSE
                    nextC = MID$(upperLine, posn + LEN(extTok), 1)
                    IF NOT IsIdentChar%(nextC) THEN
                        HasExtRef% = -1: EXIT FUNCTION
                    END IF
                END IF
            END IF
        END IF
        startPos = posn + 1
    LOOP
    HasExtRef% = 0
END FUNCTION

FUNCTION StripCodeOnly$ (rawLine AS STRING)
    ' Returns code outside string literals and comments, upper-cased.
    DIM outStr AS STRING
    DIM inStrLit AS INTEGER
    DIM i AS LONG
    DIM ch AS STRING
    inStrLit = 0
    FOR i = 1 TO LEN(rawLine)
        ch = MID$(rawLine, i, 1)
        IF ch = CHR$(34) THEN
            inStrLit = NOT inStrLit
            outStr = outStr + " "
        ELSEIF NOT inStrLit THEN
            IF ch = "'" THEN EXIT FOR
            outStr = outStr + UCASE$(ch)
        END IF
    NEXT i
    ' Trim trailing REM comment
    DIM remPos AS LONG
    remPos = INSTR(outStr, " REM ")
    IF remPos > 0 THEN outStr = LEFT$(outStr, remPos)
    IF LEFT$(LTRIM$(outStr), 4) = "REM " OR LTRIM$(outStr) = "REM" THEN outStr = ""
    StripCodeOnly$ = outStr
END FUNCTION

SUB AuditBasicFile (fullPath AS STRING, relPath AS STRING, baseUpper AS STRING)
    DIM fh AS LONG
    fh = FREEFILE
    OPEN fullPath FOR INPUT AS #fh

    DIM rawLine AS STRING
    DIM lineNum AS LONG
    DIM codeUpper AS STRING
    DIM rawUpper AS STRING

    ' Build forbidden tokens dynamically so AUDIT.BAS itself stays clean.
    DIM tokDecl AS STRING: tokDecl = "DEC" + "LARE"
    DIM tokLib AS STRING: tokLib = "LIB" + "RARY"
    DIM tokInc AS STRING: tokInc = "$" + "INC" + "LUDE"
    DIM tokHost AS STRING: tokHost = "_OPEN" + "HOST"
    DIM tokClient AS STRING: tokClient = "_OPEN" + "CLIENT"
    DIM tokConn AS STRING: tokConn = "_OPEN" + "CONNECTION"
    DIM tokG1 AS STRING: tokG1 = "GOR" + "ILLA"
    DIM tokG2 AS STRING: tokG2 = "BAN" + "ANA"
    DIM tokHttp AS STRING: tokHttp = "HT" + "TP:"
    DIM tokHttps AS STRING: tokHttps = "HT" + "TPS:"

    DIM extH AS STRING: extH = "." + "H"
    DIM extC AS STRING: extC = "." + "C"
    DIM extCpp AS STRING: extCpp = "." + "CPP"
    DIM extDll AS STRING: extDll = "." + "DLL"
    DIM extSo AS STRING: extSo = "." + "SO"
    DIM extDylib AS STRING: extDylib = "." + "DYLIB"

    DIM checkWidth AS INTEGER
    checkWidth = (baseUpper = "QBARRAGE.BAS" OR baseUpper = "PROOF.BAS" OR baseUpper = "STARTER.BAS" OR LEFT$(baseUpper, 4) = "STEP")

    DO WHILE NOT EOF(fh)
        LINE INPUT #fh, rawLine
        IF LEN(rawLine) > 0 AND RIGHT$(rawLine, 1) = CHR$(13) THEN
            rawLine = LEFT$(rawLine, LEN(rawLine) - 1)
        END IF
        lineNum = lineNum + 1

        IF checkWidth AND LEN(rawLine) > 72 THEN
            ReportViolation relPath, lineNum, "line exceeds 72 chars (" + _TRIM$(STR$(LEN(rawLine))) + ")"
        END IF

        rawUpper = UCASE$(rawLine)
        codeUpper = StripCodeOnly$(rawLine)

        ' 1. Forbidden external library declaration
        IF HasToken%(codeUpper, tokDecl) AND HasToken%(codeUpper, tokLib) THEN
            ReportViolation relPath, lineNum, "external library declaration forbidden"
        END IF

        ' 2. External $INCLUDE check (metacommands live in comments)
        DIM incPos AS LONG
        incPos = INSTR(rawUpper, tokInc)
        IF incPos > 0 THEN
            DIM q1 AS LONG, q2 AS LONG, incTarget AS STRING
            q1 = INSTR(incPos, rawLine, "'")
            IF q1 > 0 THEN q2 = INSTR(q1 + 1, rawLine, "'") ELSE q2 = 0
            IF q1 > 0 AND q2 > q1 THEN
                incTarget = MID$(rawLine, q1 + 1, q2 - q1 - 1)
                IF INSTR(incTarget, "..") > 0 OR LEFT$(incTarget, 1) = "/" OR LEFT$(incTarget, 1) = "\" OR INSTR(incTarget, ":") > 0 THEN
                    ReportViolation relPath, lineNum, "external include path forbidden: " + incTarget
                END IF
            END IF
        END IF

        ' 3. References to C/C++ headers, sources, or shared libraries
        IF HasExtRef%(rawUpper, extH) OR HasExtRef%(rawUpper, extC) OR HasExtRef%(rawUpper, extCpp) OR HasExtRef%(rawUpper, extDll) OR HasExtRef%(rawUpper, extSo) OR HasExtRef%(rawUpper, extDylib) THEN
            ReportViolation relPath, lineNum, "reference to C/C++ or native library file forbidden"
        END IF

        ' 4. Network socket calls outside NETPLAY.BAS
        IF baseUpper <> "NETPLAY.BAS" THEN
            IF HasToken%(codeUpper, tokHost) OR HasToken%(codeUpper, tokClient) OR HasToken%(codeUpper, tokConn) THEN
                ReportViolation relPath, lineNum, "socket API only allowed in NETPLAY.BAS"
            END IF
        END IF

        ' 5. No HTTP/HTTPS outbound calls anywhere in BASIC product code
        IF INSTR(rawUpper, tokHttp) > 0 OR INSTR(rawUpper, tokHttps) > 0 THEN
            ReportViolation relPath, lineNum, "HTTP/HTTPS client URL forbidden in product code"
        END IF

        ' 6. Clean-room guardrail
        IF INSTR(rawUpper, tokG1) > 0 OR INSTR(rawUpper, tokG2) > 0 THEN
            ReportViolation relPath, lineNum, "clean-room vocabulary violation"
        END IF
    LOOP

    CLOSE #fh
END SUB

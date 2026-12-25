       IDENTIFICATION DIVISION.
       PROGRAM-ID. ABNDANLZ.
      *****************************************************************
      * ABEND ANALYZER                                                *
      *                                                               *
      * READS A JOB LOG, FINDS ABENDS AND JCL ERRORS, AND PRINTS THE  *
      * LIKELY CAUSE OF EACH ONE AND WHAT TO CHECK FIRST.             *
      *                                                               *
      * FILES    JOBLOG   - JOB LOG TO READ                           *
      *          ABNDTAB  - ABEND CODE TABLE (80-BYTE RECORDS)        *
      *          REPORT   - PRINTED REPORT                            *
      *                                                               *
      * MESSAGES IEF450I  - STEP ABENDED                              *
      *          IEF452I  - JOB NOT RUN, JCL ERROR                    *
      *          IEF453I  - JOB FAILED, JCL ERROR                     *
      *                                                               *
      * RETURN   0  - NO PROBLEMS FOUND                               *
      * CODES    4  - PROBLEMS FOUND, ALL CODES KNOWN                 *
      *          8  - PROBLEMS FOUND, SOME CODES NOT IN THE TABLE     *
      *          16 - A FILE OR THE CODE TABLE COULD NOT BE USED      *
      *****************************************************************
       ENVIRONMENT DIVISION.
       INPUT-OUTPUT SECTION.
       FILE-CONTROL.
           SELECT JOBLOG-FILE ASSIGN TO JOBLOG
               ORGANIZATION IS LINE SEQUENTIAL
               FILE STATUS IS WS-JOBLOG-STATUS.
           SELECT TABLE-FILE  ASSIGN TO ABNDTAB
               ORGANIZATION IS LINE SEQUENTIAL
               FILE STATUS IS WS-TABLE-STATUS.
           SELECT REPORT-FILE ASSIGN TO REPORT1
               ORGANIZATION IS LINE SEQUENTIAL
               FILE STATUS IS WS-REPORT-STATUS.

       DATA DIVISION.
       FILE SECTION.
       FD  JOBLOG-FILE.
       01  JOBLOG-RECORD               PIC X(133).

       FD  TABLE-FILE.
       01  TABLE-RECORD.
           05  TR-CODE                 PIC X(05).
           05  FILLER                  PIC X(01).
           05  TR-TYPE                 PIC X(01).
               88  TR-CAUSE            VALUE 'C'.
               88  TR-ACTION           VALUE 'A'.
           05  FILLER                  PIC X(01).
           05  TR-TEXT                 PIC X(72).

       FD  REPORT-FILE.
       01  REPORT-RECORD               PIC X(100).

       WORKING-STORAGE SECTION.
       01  WS-FILE-STATUSES.
           05  WS-JOBLOG-STATUS        PIC X(02) VALUE SPACES.
           05  WS-TABLE-STATUS         PIC X(02) VALUE SPACES.
           05  WS-REPORT-STATUS        PIC X(02) VALUE SPACES.

       01  WS-SWITCHES.
           05  WS-JOBLOG-EOF-SW        PIC X(01) VALUE 'N'.
               88  JOBLOG-EOF          VALUE 'Y'.
           05  WS-TABLE-EOF-SW         PIC X(01) VALUE 'N'.
               88  TABLE-EOF           VALUE 'Y'.
           05  WS-FOUND-SW             PIC X(01) VALUE 'N'.
               88  CODE-FOUND          VALUE 'Y'.
               88  CODE-NOT-FOUND      VALUE 'N'.

       01  WS-COUNTERS.
           05  WS-LINES-READ           PIC 9(07) COMP VALUE ZERO.
           05  WS-PROBLEM-COUNT        PIC 9(05) COMP VALUE ZERO.
           05  WS-ABEND-COUNT          PIC 9(05) COMP VALUE ZERO.
           05  WS-JCL-ERROR-COUNT      PIC 9(05) COMP VALUE ZERO.
           05  WS-UNKNOWN-COUNT        PIC 9(05) COMP VALUE ZERO.

      * THE MESSAGE IS NOT AT A FIXED COLUMN: JES CAN PUT A TIME AND
      * JOB NUMBER IN FRONT OF IT. SO IT IS LOCATED BEFORE PARSING.
       01  WS-PARSE-AREA.
           05  WS-OFFSET               PIC 9(04) COMP VALUE ZERO.
           05  WS-MESSAGE              PIC X(133) VALUE SPACES.
           05  WS-MSG-ID               PIC X(08) VALUE SPACES.
           05  WS-NAMES                PIC X(40) VALUE SPACES.
           05  WS-DETAIL               PIC X(80) VALUE SPACES.
           05  WS-AFTER-REASON         PIC X(80) VALUE SPACES.
           05  WS-SKIP                 PIC X(80) VALUE SPACES.
           05  WS-PTR                  PIC 9(04) COMP VALUE ZERO.

       01  WS-PROBLEM.
           05  WS-JOB-NAME             PIC X(08) VALUE SPACES.
           05  WS-STEP-NAME            PIC X(17) VALUE SPACES.
           05  WS-SYSTEM-CODE          PIC X(05) VALUE SPACES.
           05  WS-USER-CODE            PIC X(05) VALUE SPACES.
           05  WS-LOOKUP-CODE          PIC X(05) VALUE SPACES.
           05  WS-REASON-CODE          PIC X(08) VALUE SPACES.

      * THE LOOKUP IS SERIAL ON PURPOSE. SEARCH ALL NEEDS SORTED KEYS,
      * AND LETTERS SORT BEFORE DIGITS IN EBCDIC BUT AFTER THEM IN
      * ASCII, SO ONE TABLE FILE COULD NOT BE IN ORDER ON BOTH.
       01  WS-CODE-TABLE.
           05  WS-TABLE-MAX            PIC 9(04) COMP VALUE 200.
           05  WS-TABLE-COUNT          PIC 9(04) COMP VALUE ZERO.
           05  WS-CODE-ENTRY           OCCURS 200 TIMES
                                       INDEXED BY CODE-IDX.
               10  CT-CODE             PIC X(05).
               10  CT-CAUSE            PIC X(72).
               10  CT-ACTION           PIC X(72).
               10  CT-HITS             PIC 9(05) COMP.

       01  WS-ERROR-TEXT               PIC X(60) VALUE SPACES.

       01  WS-PROBLEM-LINE.
           05  FILLER                  PIC X(01) VALUE '#'.
           05  PL-NUMBER               PIC ZZZZ9.
           05  FILLER                  PIC X(07) VALUE '  JOB: '.
           05  PL-JOB                  PIC X(08).
           05  FILLER                  PIC X(08) VALUE '  STEP: '.
           05  PL-STEP                 PIC X(17).
           05  FILLER                  PIC X(08) VALUE '  CODE: '.
           05  PL-CODE                 PIC X(05).
           05  FILLER                  PIC X(10) VALUE '  REASON: '.
           05  PL-REASON               PIC X(08).

       01  WS-TEXT-LINE.
           05  TL-LABEL                PIC X(16).
           05  TL-TEXT                 PIC X(72).

       01  WS-TOTAL-LINE.
           05  TT-LABEL                PIC X(26).
           05  TT-VALUE                PIC Z,ZZZ,ZZ9.

       PROCEDURE DIVISION.
       0000-MAIN.
           PERFORM 1000-INITIALIZE
           PERFORM 2000-READ-JOBLOG
           PERFORM UNTIL JOBLOG-EOF
               PERFORM 3000-CHECK-LINE
               PERFORM 2000-READ-JOBLOG
           END-PERFORM
           PERFORM 8000-PRINT-SUMMARY
           PERFORM 9000-FINISH
           STOP RUN.

       1000-INITIALIZE.
           OPEN INPUT TABLE-FILE
           IF WS-TABLE-STATUS NOT = '00'
               STRING 'CANNOT OPEN ABNDTAB, FILE STATUS '
                      WS-TABLE-STATUS
                   DELIMITED BY SIZE INTO WS-ERROR-TEXT
               PERFORM 9900-STOP-WITH-ERROR
           END-IF
           PERFORM 1100-LOAD-TABLE
           CLOSE TABLE-FILE

           OPEN INPUT JOBLOG-FILE
           IF WS-JOBLOG-STATUS NOT = '00'
               STRING 'CANNOT OPEN JOBLOG, FILE STATUS '
                      WS-JOBLOG-STATUS
                   DELIMITED BY SIZE INTO WS-ERROR-TEXT
               PERFORM 9900-STOP-WITH-ERROR
           END-IF

           OPEN OUTPUT REPORT-FILE
           IF WS-REPORT-STATUS NOT = '00'
               STRING 'CANNOT OPEN REPORT1, FILE STATUS '
                      WS-REPORT-STATUS
                   DELIMITED BY SIZE INTO WS-ERROR-TEXT
               PERFORM 9900-STOP-WITH-ERROR
           END-IF

           MOVE 'ABEND ANALYZER REPORT' TO REPORT-RECORD
           PERFORM 7000-WRITE-REPORT
           MOVE ALL '=' TO REPORT-RECORD
           PERFORM 7000-WRITE-REPORT.

      * EACH CODE HAS TWO RECORDS: 'C' (CAUSE) THEN 'A' (ACTION).
       1100-LOAD-TABLE.
           PERFORM 1200-READ-TABLE
           PERFORM UNTIL TABLE-EOF
               IF TABLE-RECORD NOT = SPACES AND TR-CODE(1:1) NOT = '*'
                   PERFORM 1300-STORE-RECORD
               END-IF
               PERFORM 1200-READ-TABLE
           END-PERFORM
           IF WS-TABLE-COUNT = ZERO
               MOVE 'ABNDTAB HAS NO CODES IN IT' TO WS-ERROR-TEXT
               PERFORM 9900-STOP-WITH-ERROR
           END-IF.

       1200-READ-TABLE.
           READ TABLE-FILE
               AT END SET TABLE-EOF TO TRUE
           END-READ
           IF WS-TABLE-STATUS NOT = '00' AND NOT = '10'
               STRING 'CANNOT READ ABNDTAB, FILE STATUS '
                      WS-TABLE-STATUS
                   DELIMITED BY SIZE INTO WS-ERROR-TEXT
               PERFORM 9900-STOP-WITH-ERROR
           END-IF.

       1300-STORE-RECORD.
           EVALUATE TRUE
               WHEN TR-CAUSE
                   IF WS-TABLE-COUNT >= WS-TABLE-MAX
                       MOVE 'ABNDTAB HAS TOO MANY CODES'
                           TO WS-ERROR-TEXT
                       PERFORM 9900-STOP-WITH-ERROR
                   END-IF
                   ADD 1 TO WS-TABLE-COUNT
                   MOVE TR-CODE TO CT-CODE(WS-TABLE-COUNT)
                   MOVE TR-TEXT TO CT-CAUSE(WS-TABLE-COUNT)
                   MOVE SPACES  TO CT-ACTION(WS-TABLE-COUNT)
                   MOVE ZERO    TO CT-HITS(WS-TABLE-COUNT)
               WHEN TR-ACTION
                   IF WS-TABLE-COUNT = ZERO
                       PERFORM 1400-BAD-RECORD
                   END-IF
                   IF TR-CODE NOT = CT-CODE(WS-TABLE-COUNT)
                       PERFORM 1400-BAD-RECORD
                   END-IF
                   MOVE TR-TEXT TO CT-ACTION(WS-TABLE-COUNT)
               WHEN OTHER
                   PERFORM 1400-BAD-RECORD
           END-EVALUATE.

       1400-BAD-RECORD.
           STRING 'BAD ABNDTAB RECORD: ' TABLE-RECORD(1:40)
               DELIMITED BY SIZE INTO WS-ERROR-TEXT
           PERFORM 9900-STOP-WITH-ERROR.

      * STATUS 04 OR 06 MEANS A LINE WAS LONGER THAN THE RECORD.
      * THE START OF THE LINE IS ALL THAT IS NEEDED, SO CARRY ON.
       2000-READ-JOBLOG.
           READ JOBLOG-FILE
               AT END SET JOBLOG-EOF TO TRUE
               NOT AT END ADD 1 TO WS-LINES-READ
           END-READ
           IF WS-JOBLOG-STATUS(1:1) NOT = '0' AND NOT = '1'
               STRING 'CANNOT READ JOBLOG, FILE STATUS '
                      WS-JOBLOG-STATUS
                   DELIMITED BY SIZE INTO WS-ERROR-TEXT
               PERFORM 9900-STOP-WITH-ERROR
           END-IF.

       3000-CHECK-LINE.
           MOVE ZERO TO WS-OFFSET
           INSPECT JOBLOG-RECORD TALLYING WS-OFFSET
               FOR CHARACTERS BEFORE INITIAL 'IEF45'
           IF WS-OFFSET < LENGTH OF JOBLOG-RECORD
               MOVE JOBLOG-RECORD(WS-OFFSET + 1:) TO WS-MESSAGE
               MOVE WS-MESSAGE(1:8) TO WS-MSG-ID
               EVALUATE WS-MSG-ID
                   WHEN 'IEF450I '
                       PERFORM 4000-HANDLE-ABEND
                   WHEN 'IEF452I '
                   WHEN 'IEF453I '
                       PERFORM 5000-HANDLE-JCL-ERROR
                   WHEN OTHER
                       CONTINUE
               END-EVALUATE
           END-IF.

      * IEF450I JOB STEP - ABEND=S0C7 U0000 REASON=00000007
       4000-HANDLE-ABEND.
           INITIALIZE WS-PROBLEM
           MOVE SPACES TO WS-NAMES WS-DETAIL WS-AFTER-REASON
           UNSTRING WS-MESSAGE(9:) DELIMITED BY ' - ABEND='
               INTO WS-NAMES WS-DETAIL
           END-UNSTRING
           IF WS-DETAIL NOT = SPACES
               PERFORM 4100-SPLIT-NAMES
               UNSTRING WS-DETAIL DELIMITED BY ALL SPACES
                   INTO WS-SYSTEM-CODE WS-USER-CODE
               END-UNSTRING
               UNSTRING WS-DETAIL DELIMITED BY 'REASON='
                   INTO WS-SKIP WS-AFTER-REASON
               END-UNSTRING
               MOVE WS-AFTER-REASON(1:8) TO WS-REASON-CODE
               IF WS-SYSTEM-CODE = 'S000'
                   MOVE WS-USER-CODE TO WS-LOOKUP-CODE
               ELSE
                   MOVE WS-SYSTEM-CODE TO WS-LOOKUP-CODE
               END-IF
               ADD 1 TO WS-ABEND-COUNT
               PERFORM 6000-REPORT-PROBLEM
           END-IF.

      * A STEP INSIDE A PROCEDURE HAS TWO NAMES. BOTH ARE KEPT, IN THE
      * ORDER THE LOG SHOWS THEM.
       4100-SPLIT-NAMES.
           MOVE 1 TO WS-PTR
           UNSTRING WS-NAMES DELIMITED BY ALL SPACES
               INTO WS-JOB-NAME
               WITH POINTER WS-PTR
           END-UNSTRING
           IF WS-PTR <= LENGTH OF WS-NAMES
               MOVE WS-NAMES(WS-PTR:) TO WS-STEP-NAME
           END-IF.

      * IEF453I JOB - JOB FAILED - JCL ERROR
       5000-HANDLE-JCL-ERROR.
           INITIALIZE WS-PROBLEM
           UNSTRING WS-MESSAGE(9:) DELIMITED BY ALL SPACES
               INTO WS-JOB-NAME
           END-UNSTRING
           MOVE 'JCLER' TO WS-LOOKUP-CODE
           ADD 1 TO WS-JCL-ERROR-COUNT
           PERFORM 6000-REPORT-PROBLEM.

       6000-REPORT-PROBLEM.
           ADD 1 TO WS-PROBLEM-COUNT
           PERFORM 6100-FIND-CODE

           MOVE SPACES TO REPORT-RECORD
           PERFORM 7000-WRITE-REPORT
           MOVE WS-PROBLEM-COUNT TO PL-NUMBER
           MOVE WS-JOB-NAME      TO PL-JOB
           MOVE WS-STEP-NAME     TO PL-STEP
           IF WS-STEP-NAME = SPACES
               MOVE 'N/A' TO PL-STEP
           END-IF
           MOVE WS-LOOKUP-CODE   TO PL-CODE
           MOVE WS-REASON-CODE   TO PL-REASON
           IF WS-REASON-CODE = SPACES
               MOVE 'N/A' TO PL-REASON
           END-IF
           MOVE WS-PROBLEM-LINE  TO REPORT-RECORD
           PERFORM 7000-WRITE-REPORT

           MOVE '  LIKELY CAUSE:' TO TL-LABEL
           EVALUATE TRUE
               WHEN CODE-FOUND
                   MOVE CT-CAUSE(CODE-IDX) TO TL-TEXT
               WHEN WS-LOOKUP-CODE(1:1) = 'U'
                   MOVE 'User abend set by the program or product.'
                       TO TL-TEXT
               WHEN OTHER
                   MOVE 'This code is not in the abend table.'
                       TO TL-TEXT
           END-EVALUATE
           MOVE WS-TEXT-LINE TO REPORT-RECORD
           PERFORM 7000-WRITE-REPORT

           MOVE '  CHECK FIRST:' TO TL-LABEL
           EVALUATE TRUE
               WHEN CODE-FOUND
                   MOVE CT-ACTION(CODE-IDX) TO TL-TEXT
               WHEN WS-LOOKUP-CODE(1:1) = 'U'
                   MOVE 'Read the messages in SYSOUT just before it.'
                       TO TL-TEXT
               WHEN OTHER
                   MOVE 'Look it up in the MVS System Codes manual.'
                       TO TL-TEXT
           END-EVALUATE
           MOVE WS-TEXT-LINE TO REPORT-RECORD
           PERFORM 7000-WRITE-REPORT.

       6100-FIND-CODE.
           SET CODE-NOT-FOUND TO TRUE
           PERFORM VARYING CODE-IDX FROM 1 BY 1
                   UNTIL CODE-IDX > WS-TABLE-COUNT OR CODE-FOUND
               IF CT-CODE(CODE-IDX) = WS-LOOKUP-CODE
                   SET CODE-FOUND TO TRUE
               END-IF
           END-PERFORM
           IF CODE-FOUND
               SET CODE-IDX DOWN BY 1
               ADD 1 TO CT-HITS(CODE-IDX)
           ELSE
               ADD 1 TO WS-UNKNOWN-COUNT
           END-IF.

       7000-WRITE-REPORT.
           WRITE REPORT-RECORD
           IF WS-REPORT-STATUS NOT = '00'
               STRING 'CANNOT WRITE REPORT1, FILE STATUS '
                      WS-REPORT-STATUS
                   DELIMITED BY SIZE INTO WS-ERROR-TEXT
               PERFORM 9900-STOP-WITH-ERROR
           END-IF.

       8000-PRINT-SUMMARY.
           MOVE SPACES TO REPORT-RECORD
           PERFORM 7000-WRITE-REPORT
           MOVE 'SUMMARY' TO REPORT-RECORD
           PERFORM 7000-WRITE-REPORT
           MOVE ALL '-' TO REPORT-RECORD
           PERFORM 7000-WRITE-REPORT

           MOVE 'LINES READ'           TO TT-LABEL
           MOVE WS-LINES-READ          TO TT-VALUE
           PERFORM 8100-WRITE-TOTAL
           MOVE 'ABENDS'               TO TT-LABEL
           MOVE WS-ABEND-COUNT         TO TT-VALUE
           PERFORM 8100-WRITE-TOTAL
           MOVE 'JCL ERRORS'           TO TT-LABEL
           MOVE WS-JCL-ERROR-COUNT     TO TT-VALUE
           PERFORM 8100-WRITE-TOTAL
           MOVE 'CODES NOT IN TABLE'   TO TT-LABEL
           MOVE WS-UNKNOWN-COUNT       TO TT-VALUE
           PERFORM 8100-WRITE-TOTAL

           PERFORM VARYING CODE-IDX FROM 1 BY 1
                   UNTIL CODE-IDX > WS-TABLE-COUNT
               IF CT-HITS(CODE-IDX) > ZERO
                   MOVE SPACES TO TT-LABEL
                   STRING '  TIMES SEEN: ' CT-CODE(CODE-IDX)
                       DELIMITED BY SIZE INTO TT-LABEL
                   MOVE CT-HITS(CODE-IDX) TO TT-VALUE
                   PERFORM 8100-WRITE-TOTAL
               END-IF
           END-PERFORM

           IF WS-PROBLEM-COUNT = ZERO
               MOVE 'NO ABENDS OR JCL ERRORS FOUND' TO REPORT-RECORD
               PERFORM 7000-WRITE-REPORT
           END-IF.

       8100-WRITE-TOTAL.
           MOVE WS-TOTAL-LINE TO REPORT-RECORD
           PERFORM 7000-WRITE-REPORT.

       9000-FINISH.
           CLOSE JOBLOG-FILE REPORT-FILE
           EVALUATE TRUE
               WHEN WS-UNKNOWN-COUNT > ZERO
                   MOVE 8 TO RETURN-CODE
               WHEN WS-PROBLEM-COUNT > ZERO
                   MOVE 4 TO RETURN-CODE
               WHEN OTHER
                   MOVE 0 TO RETURN-CODE
           END-EVALUATE.

       9900-STOP-WITH-ERROR.
           DISPLAY 'ABNDANLZ: ' WS-ERROR-TEXT
           MOVE 16 TO RETURN-CODE
           STOP RUN.

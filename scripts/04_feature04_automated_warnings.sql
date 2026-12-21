-- ===========================================================================
-- Feature 4 - Automated warnings
-- A student failing two or more courses gets a warning, once. The procedure
-- is called twice in this script to show that the second call adds nothing.
-- ===========================================================================
SET SERVEROUTPUT ON SIZE UNLIMITED
SET DEFINE OFF
SET LINESIZE 200
SET PAGESIZE 500

-- One warning per student who fails at least two distinct courses
CREATE OR REPLACE PROCEDURE ISSUE_FAILURE_WARNINGS
AS
    -- The aggregation is done in SQL: group, count, and keep the groups that fail twice
    CURSOR C_FAILING IS
        SELECT R.STUDENT_ID,
               COUNT(DISTINCT R.COURSE_ID) AS FAILED_COURSES,
               LISTAGG(R.COURSE_ID, ', ') WITHIN GROUP (ORDER BY R.COURSE_ID) AS COURSE_LIST
          FROM REGISTER R
          JOIN EXAMRESULTS ER ON ER.REGISTRATION_ID = R.ID
         WHERE ER.STATUS = 'Fail'
         GROUP BY R.STUDENT_ID
        HAVING COUNT(DISTINCT R.COURSE_ID) >= 2;

    V_EXISTS NUMBER;
    V_ADDED  NUMBER := 0;
    V_NAME   STUDENTS.NAME%TYPE;
BEGIN
    DBMS_OUTPUT.PUT_LINE('--- Students failing two or more courses');

    FOR rec IN C_FAILING LOOP

        SELECT NAME INTO V_NAME FROM STUDENTS WHERE ID = rec.STUDENT_ID;

        -- Idempotency: the reason prefix acts as the type of the warning
        SELECT COUNT(*)
          INTO V_EXISTS
          FROM WARNINGS
         WHERE STUDENT_ID = rec.STUDENT_ID
           AND WARNING_REASON LIKE 'FAIL_IN_TWO_OR_MORE_COURSES%';

        IF V_EXISTS = 0 THEN
            INSERT INTO WARNINGS (ID, STUDENT_ID, WARNING_REASON, WARNING_DATE)
            VALUES (SEQ_WARNINGS.NEXTVAL,
                    rec.STUDENT_ID,
                    'FAIL_IN_TWO_OR_MORE_COURSES: ' || rec.FAILED_COURSES ||
                    ' (' || rec.COURSE_LIST || ')',
                    SYSDATE);

            V_ADDED := V_ADDED + 1;
            DBMS_OUTPUT.PUT_LINE('ADDED: student ' || rec.STUDENT_ID || ' - ' || V_NAME ||
                                 ' (' || rec.FAILED_COURSES || ' failed courses: ' || rec.COURSE_LIST || ')');
        ELSE
            DBMS_OUTPUT.PUT_LINE('SKIPPED: student ' || rec.STUDENT_ID || ' - ' || V_NAME ||
                                 ' already has this warning');
        END IF;

    END LOOP;

    IF V_ADDED = 0 THEN
        DBMS_OUTPUT.PUT_LINE('No new warning was needed.');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Warnings added: ' || V_ADDED);
    END IF;

    COMMIT;
END ISSUE_FAILURE_WARNINGS;
/

PROMPT
BEGIN
    ISSUE_FAILURE_WARNINGS;
END;
/

PROMPT
BEGIN
    ISSUE_FAILURE_WARNINGS;
END;
/

PROMPT
SELECT W.ID, W.STUDENT_ID, S.NAME, W.WARNING_REASON,
       TO_CHAR(W.WARNING_DATE, 'YYYY-MM-DD') AS W_DATE
FROM WARNINGS W
JOIN STUDENTS S ON S.ID = W.STUDENT_ID
ORDER BY W.STUDENT_ID, W.ID;

PROMPT ==================== 4 - Feature 4: automated warnings ====================

-- ===========================================================================
-- Feature 6 - Course performance report
-- Per course: every enrolled student with score, grade and status, then the
-- pass, fail and no-result counts and the pass rate.
-- ===========================================================================
SET SERVEROUTPUT ON SIZE UNLIMITED
SET DEFINE OFF
SET LINESIZE 200
SET PAGESIZE 500

-- A LEFT JOIN keeps the students who are enrolled but have no result yet;
-- an inner join would hide them and the no-result count would always be 0.
CREATE OR REPLACE PROCEDURE REPORT_COURSE_PERFORMANCE (P_COURSE_ID IN COURSES.ID%TYPE)
AS
    CURSOR C_STUDENTS IS
        SELECT S.ID AS STUDENT_ID, S.NAME, ER.EXAM_SCORE, ER.GRADE, ER.STATUS
          FROM REGISTER R
          JOIN STUDENTS S      ON S.ID = R.STUDENT_ID
          LEFT JOIN EXAMRESULTS ER ON ER.REGISTRATION_ID = R.ID
         WHERE R.COURSE_ID = P_COURSE_ID
         ORDER BY S.ID;

    V_COURSE_NAME COURSES.NAME%TYPE;
    V_PASS   NUMBER := 0;
    V_FAIL   NUMBER := 0;
    V_NONE   NUMBER := 0;
    V_TOTAL  NUMBER := 0;
BEGIN
    SELECT NAME INTO V_COURSE_NAME FROM COURSES WHERE ID = P_COURSE_ID;

    DBMS_OUTPUT.PUT_LINE('==================================================');
    DBMS_OUTPUT.PUT_LINE('Course: ' || V_COURSE_NAME || ' (' || P_COURSE_ID || ')');
    DBMS_OUTPUT.PUT_LINE('==================================================');

    -- One pass over the rows, counting as we print
    FOR rec IN C_STUDENTS LOOP
        V_TOTAL := V_TOTAL + 1;

        IF rec.STATUS = 'Pass' THEN
            V_PASS := V_PASS + 1;
        ELSIF rec.STATUS = 'Fail' THEN
            V_FAIL := V_FAIL + 1;
        ELSE
            V_NONE := V_NONE + 1;
        END IF;

        DBMS_OUTPUT.PUT_LINE(
            ' ' || RPAD(rec.STUDENT_ID, 4) ||
            ' | ' || RPAD(rec.NAME, 18) ||
            ' | Score: ' || RPAD(NVL(TO_CHAR(rec.EXAM_SCORE), '-'), 6) ||
            ' | Grade: ' || RPAD(NVL(rec.GRADE, '-'), 3) ||
            ' | ' || NVL(rec.STATUS, 'no result yet'));
    END LOOP;

    IF V_TOTAL = 0 THEN
        DBMS_OUTPUT.PUT_LINE('This course has no enrolled students.');
        RETURN;
    END IF;

    -- Summary footer
    DBMS_OUTPUT.PUT_LINE('--------------------------------------------------');
    DBMS_OUTPUT.PUT_LINE('Students: ' || V_TOTAL);
    DBMS_OUTPUT.PUT_LINE('Passed: ' || V_PASS);
    DBMS_OUTPUT.PUT_LINE('Failed: ' || V_FAIL);
    DBMS_OUTPUT.PUT_LINE('No result yet: ' || V_NONE);
    DBMS_OUTPUT.PUT_LINE('Pass rate: ' || ROUND(V_PASS * 100 / V_TOTAL, 1) || '%');
    DBMS_OUTPUT.PUT_LINE('==================================================');

EXCEPTION
    WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('Course ' || P_COURSE_ID || ' does not exist.');
END REPORT_COURSE_PERFORMANCE;
/

PROMPT
BEGIN
    REPORT_COURSE_PERFORMANCE(101);
END;
/

PROMPT
BEGIN
    REPORT_COURSE_PERFORMANCE(103);
END;
/

PROMPT
BEGIN
    REPORT_COURSE_PERFORMANCE(999);
END;
/

PROMPT ==================== 6 - Feature 6: course performance ====================

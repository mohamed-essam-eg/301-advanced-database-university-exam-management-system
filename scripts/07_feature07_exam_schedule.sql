-- ===========================================================================
-- Feature 7 - Exam schedule
-- Lists the exams of one course in date order, and tells the two empty cases
-- apart: a course with no exams, and a course that does not exist.
-- ===========================================================================
SET SERVEROUTPUT ON SIZE UNLIMITED
SET DEFINE OFF
SET LINESIZE 200
SET PAGESIZE 500

-- V_FOUND separates 'no exams for this course' from 'no such course':
-- NO_DATA_FOUND alone cannot tell them apart.
CREATE OR REPLACE PROCEDURE PRINT_EXAM_SCHEDULE (P_COURSE_ID IN COURSES.ID%TYPE)
AS
    V_COURSE_NAME COURSES.NAME%TYPE;
    V_FOUND       BOOLEAN := FALSE;
BEGIN
    SELECT NAME INTO V_COURSE_NAME FROM COURSES WHERE ID = P_COURSE_ID;

    DBMS_OUTPUT.PUT_LINE('=== Exams for ' || V_COURSE_NAME || ' (' || P_COURSE_ID || ') ===');

    FOR rec IN (SELECT EXAM_DATE, EXAM_TYPE
                  FROM EXAMS
                 WHERE COURSE_ID = P_COURSE_ID
                 ORDER BY EXAM_DATE)
    LOOP
        -- At least one exam, so the 'no exams' message must not be printed
        V_FOUND := TRUE;
        DBMS_OUTPUT.PUT_LINE('Date: ' || TO_CHAR(rec.EXAM_DATE, 'YYYY-MM-DD') ||
                             ' | Type: ' || rec.EXAM_TYPE);
    END LOOP;

    IF NOT V_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('This course has no exams scheduled.');
    END IF;

EXCEPTION
    WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('=== Course ' || P_COURSE_ID || ' does not exist ===');
END PRINT_EXAM_SCHEDULE;
/

PROMPT
DECLARE
    TYPE t_ids IS TABLE OF NUMBER;
    V_IDS t_ids := t_ids(101, 102, 103, 999);
BEGIN
    FOR i IN 1 .. V_IDS.COUNT LOOP
        PRINT_EXAM_SCHEDULE(V_IDS(i));
        DBMS_OUTPUT.PUT_LINE('');
    END LOOP;
END;
/

PROMPT
SELECT E.ID AS EXAM_ID, C.ID AS COURSE_ID, C.NAME AS COURSE_NAME,
       TO_CHAR(E.EXAM_DATE, 'YYYY-MM-DD') AS EXAM_DATE, E.EXAM_TYPE
FROM EXAMS E
JOIN COURSES C ON C.ID = E.COURSE_ID
ORDER BY E.EXAM_DATE;

PROMPT ==================== 7 - Feature 7: exam schedule ====================

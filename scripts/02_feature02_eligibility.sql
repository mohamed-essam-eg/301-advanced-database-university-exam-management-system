-- ===========================================================================
-- Feature 2 - Registration eligibility (prerequisite check)
-- A student cannot register for a course before passing its prerequisite.
-- ===========================================================================
SET SERVEROUTPUT ON SIZE UNLIMITED
SET DEFINE OFF
SET LINESIZE 200
SET PAGESIZE 500

-- Compound trigger: the rows of one insert statement are collected in
-- AFTER EACH ROW and validated together in AFTER STATEMENT, so a
-- multi-row insert is checked as a set and REGISTER is not read while
-- it is still being modified.
CREATE OR REPLACE TRIGGER TRG_VALIDATE_PREREQUISITE
FOR INSERT ON REGISTER
COMPOUND TRIGGER

    TYPE t_reg IS RECORD (
        STUDENT_ID NUMBER,
        COURSE_ID  NUMBER
    );
    TYPE t_reg_tab IS TABLE OF t_reg INDEX BY PLS_INTEGER;

    -- The rows of the current insert statement
    G_ROWS  t_reg_tab;
    G_COUNT PLS_INTEGER := 0;

    -- 1. Collect every new row
    AFTER EACH ROW IS
    BEGIN
        G_COUNT := G_COUNT + 1;
        G_ROWS(G_COUNT).STUDENT_ID := :NEW.STUDENT_ID;
        G_ROWS(G_COUNT).COURSE_ID  := :NEW.COURSE_ID;
    END AFTER EACH ROW;

    -- 2. Validate the collected rows once, after the statement finished
    AFTER STATEMENT IS
        V_PREREQ_ID   COURSES.PREREQUISITE_COURSE_ID%TYPE;
        V_PREREQ_NAME COURSES.NAME%TYPE;
        V_COURSE_NAME COURSES.NAME%TYPE;
        V_STUDENT     STUDENTS.NAME%TYPE;
        V_PASSED      NUMBER;
    BEGIN
        FOR i IN 1 .. G_COUNT LOOP

            SELECT C.NAME, C.PREREQUISITE_COURSE_ID
              INTO V_COURSE_NAME, V_PREREQ_ID
              FROM COURSES C
             WHERE C.ID = G_ROWS(i).COURSE_ID;

            -- Courses without a prerequisite are always allowed
            IF V_PREREQ_ID IS NOT NULL THEN

                SELECT NAME INTO V_STUDENT
                  FROM STUDENTS
                 WHERE ID = G_ROWS(i).STUDENT_ID;

                SELECT COUNT(*)
                  INTO V_PASSED
                  FROM REGISTER R
                  JOIN EXAMRESULTS ER ON ER.REGISTRATION_ID = R.ID
                 WHERE R.STUDENT_ID = G_ROWS(i).STUDENT_ID
                   AND R.COURSE_ID  = V_PREREQ_ID
                   AND ER.STATUS    = 'Pass';

                IF V_PASSED = 0 THEN
                    SELECT NAME INTO V_PREREQ_NAME FROM COURSES WHERE ID = V_PREREQ_ID;

                    RAISE_APPLICATION_ERROR(-20001,
                        'Prerequisite not passed: student ' || V_STUDENT ||
                        ' has not passed ' || V_PREREQ_NAME || ' (' || V_PREREQ_ID || ')' ||
                        ', so registration for ' || V_COURSE_NAME || ' (' || G_ROWS(i).COURSE_ID || ') is refused');
                END IF;
            END IF;

        END LOOP;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RAISE_APPLICATION_ERROR(-20002, 'Student or course not found while checking the prerequisite');
    END AFTER STATEMENT;

END TRG_VALIDATE_PREREQUISITE;
/

PROMPT
SELECT TRIGGER_NAME, TRIGGER_TYPE, TRIGGERING_EVENT, STATUS
FROM USER_TRIGGERS
WHERE TRIGGER_NAME = 'TRG_VALIDATE_PREREQUISITE';

PROMPT
SELECT ID, NAME, PREREQUISITE_COURSE_ID
FROM COURSES
WHERE ID = 201;

PROMPT
SELECT S.ID AS STUDENT_ID, S.NAME, C.ID AS COURSE_ID, C.NAME AS COURSE_NAME,
       ER.EXAM_SCORE, ER.GRADE, ER.STATUS
FROM STUDENTS S
JOIN REGISTER R ON R.STUDENT_ID = S.ID
JOIN COURSES  C ON C.ID = R.COURSE_ID
LEFT JOIN EXAMRESULTS ER ON ER.REGISTRATION_ID = R.ID
WHERE S.ID IN (2, 3)
  AND C.ID = 101
ORDER BY S.ID;

SET SERVEROUTPUT ON SIZE UNLIMITED;
DECLARE
    E_PREREQ EXCEPTION;
    PRAGMA EXCEPTION_INIT(E_PREREQ, -20001);
    V_MSG VARCHAR2(400);
BEGIN
    DBMS_OUTPUT.PUT_LINE('--- Test 1: student 3 (failed course 101) registers for 201');
    SAVEPOINT SP_F2_LINA;

    BEGIN
        INSERT INTO REGISTER (ID, STUDENT_ID, COURSE_ID)
        VALUES (SEQ_REGISTER.NEXTVAL, 3, 201);

        ROLLBACK TO SP_F2_LINA;
        DBMS_OUTPUT.PUT_LINE('FAIL: the registration was accepted, the prerequisite rule did not fire');

    EXCEPTION
        WHEN E_PREREQ THEN
            V_MSG := SQLERRM;
            ROLLBACK TO SP_F2_LINA;
            DBMS_OUTPUT.PUT_LINE('PASS: registration for course 201 was refused');
            DBMS_OUTPUT.PUT_LINE('PASS: ' || V_MSG);

        WHEN OTHERS THEN
            V_MSG := SQLERRM;
            ROLLBACK TO SP_F2_LINA;
            DBMS_OUTPUT.PUT_LINE('UNEXPECTED ERROR: ' || V_MSG);
    END;
END;
/

DECLARE
    E_PREREQ EXCEPTION;
    PRAGMA EXCEPTION_INIT(E_PREREQ, -20001);
    V_MSG VARCHAR2(400);
BEGIN
    DBMS_OUTPUT.PUT_LINE('--- Test 2: student 2 (passed course 101) registers for 201');
    SAVEPOINT SP_F2_SARA;

    BEGIN
        INSERT INTO REGISTER (ID, STUDENT_ID, COURSE_ID)
        VALUES (SEQ_REGISTER.NEXTVAL, 2, 201);

        DBMS_OUTPUT.PUT_LINE('PASS: registration for course 201 accepted, the prerequisite is passed');

        ROLLBACK TO SP_F2_SARA;
        DBMS_OUTPUT.PUT_LINE('PASS: rolled back to the savepoint, the sample data is unchanged');

    EXCEPTION
        WHEN E_PREREQ THEN
            V_MSG := SQLERRM;
            ROLLBACK TO SP_F2_SARA;
            DBMS_OUTPUT.PUT_LINE('FAIL: expected the registration to succeed, got: ' || V_MSG);

        WHEN OTHERS THEN
            V_MSG := SQLERRM;
            ROLLBACK TO SP_F2_SARA;
            DBMS_OUTPUT.PUT_LINE('UNEXPECTED ERROR: ' || V_MSG);
    END;
END;
/

DECLARE
    E_PREREQ EXCEPTION;
    PRAGMA EXCEPTION_INIT(E_PREREQ, -20001);
    V_MSG VARCHAR2(400);
BEGIN
    DBMS_OUTPUT.PUT_LINE('--- Test 3: student 5 registers for 102, which has no prerequisite');
    SAVEPOINT SP_F2_NO_PREREQ;

    BEGIN
        INSERT INTO REGISTER (ID, STUDENT_ID, COURSE_ID)
        VALUES (SEQ_REGISTER.NEXTVAL, 5, 102);

        DBMS_OUTPUT.PUT_LINE('PASS: registration accepted, course 102 has no prerequisite');

        ROLLBACK TO SP_F2_NO_PREREQ;
        DBMS_OUTPUT.PUT_LINE('PASS: rolled back to the savepoint');

    EXCEPTION
        WHEN E_PREREQ THEN
            V_MSG := SQLERRM;
            ROLLBACK TO SP_F2_NO_PREREQ;
            DBMS_OUTPUT.PUT_LINE('FAIL: expected the registration to succeed, got: ' || V_MSG);

        WHEN OTHERS THEN
            V_MSG := SQLERRM;
            ROLLBACK TO SP_F2_NO_PREREQ;
            DBMS_OUTPUT.PUT_LINE('UNEXPECTED ERROR: ' || V_MSG);
    END;
END;
/

PROMPT
SELECT ID, STUDENT_ID, COURSE_ID
FROM REGISTER
WHERE (STUDENT_ID = 3 AND COURSE_ID = 201)
   OR (STUDENT_ID = 2 AND COURSE_ID = 201)
   OR (STUDENT_ID = 5 AND COURSE_ID = 102);

PROMPT ==================== 2 - Feature 2: registration eligibility ====================

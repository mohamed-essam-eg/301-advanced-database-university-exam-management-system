-- ===========================================================================
-- Feature 10 - GPA and grade integrity
-- A credit-weighted GPA on the 4.0 scale, and a trigger that refuses any
-- change of EXAMRESULTS.GRADE from a user outside AUTHORIZED_USERS.
-- ===========================================================================
SET SERVEROUTPUT ON SIZE UNLIMITED
SET DEFINE OFF
SET LINESIZE 200
SET PAGESIZE 500

-- The weighting is done in SQL, in one pass over the results of the student
CREATE OR REPLACE FUNCTION GET_STUDENT_GPA (P_STUDENT_ID IN STUDENTS.ID%TYPE)
RETURN NUMBER
AS
    V_WEIGHTED NUMBER;
    V_CREDITS  NUMBER;
BEGIN
    -- Letter grade to its 4.0 value, multiplied by the credit hours of the course
    SELECT SUM(CASE ER.GRADE
                  WHEN 'A' THEN 4
                  WHEN 'B' THEN 3
                  WHEN 'C' THEN 2
                  WHEN 'D' THEN 1
                  ELSE 0
               END * C.CREDIT_HOURS),
           SUM(C.CREDIT_HOURS)
      INTO V_WEIGHTED, V_CREDITS
      FROM REGISTER R
      JOIN COURSES C      ON C.ID = R.COURSE_ID
      JOIN EXAMRESULTS ER ON ER.REGISTRATION_ID = R.ID
     WHERE R.STUDENT_ID = P_STUDENT_ID;

    IF V_CREDITS IS NULL OR V_CREDITS = 0 THEN
        RETURN 0;
    END IF;

    RETURN ROUND(V_WEIGHTED / V_CREDITS, 2);
END GET_STUDENT_GPA;
/

PROMPT
DECLARE
    CURSOR C_ST IS SELECT ID, NAME FROM STUDENTS ORDER BY ID;
BEGIN
    FOR rec IN C_ST LOOP
        DBMS_OUTPUT.PUT_LINE('Student ' || RPAD(rec.ID, 3) || ' | ' ||
                             RPAD(rec.NAME, 18) || ' | GPA = ' || GET_STUDENT_GPA(rec.ID));
    END LOOP;
END;
/

-- The policy on its own, so it can be tested and reused separately from
-- the trigger that enforces it
CREATE OR REPLACE FUNCTION IS_GRADE_AUTHORIZED (P_USER IN VARCHAR2)
RETURN BOOLEAN
AS
    V_CNT NUMBER;
BEGIN
    IF P_USER IS NULL THEN
        RETURN FALSE;
    END IF;

    SELECT COUNT(*)
      INTO V_CNT
      FROM AUTHORIZED_USERS
     WHERE UPPER(USERNAME) = UPPER(P_USER);

    IF V_CNT > 0 THEN
        RETURN TRUE;
    END IF;

    RETURN FALSE;
END IS_GRADE_AUTHORIZED;
/

-- Column-level trigger: a correction that touches only EXAM_SCORE is not
-- affected, while anything that writes GRADE is checked.
CREATE OR REPLACE TRIGGER TRG_GRADE_AUTH
BEFORE UPDATE OF GRADE ON EXAMRESULTS
FOR EACH ROW
BEGIN
    IF NOT IS_GRADE_AUTHORIZED(USER) THEN
        RAISE_APPLICATION_ERROR(-20050,
            'Grade change refused: user ' || USER ||
            ' is not in AUTHORIZED_USERS. Ask the schema owner or a member of GRADE_ADMIN.');
    END IF;
END;
/

PROMPT --- Test 1: the schema owner is authorized, so the update is accepted
PROMPT
DECLARE
    V_MSG VARCHAR2(400);
BEGIN
    UPDATE EXAMRESULTS SET GRADE = 'A' WHERE ID = 5001;
    DBMS_OUTPUT.PUT_LINE('PASS: grade change accepted for ' || USER || ', who is authorized.');
    ROLLBACK;
    DBMS_OUTPUT.PUT_LINE('ROLLBACK: the change was undone.');
EXCEPTION
    WHEN OTHERS THEN
        V_MSG := SQLERRM;
        ROLLBACK;
        DBMS_OUTPUT.PUT_LINE('FAIL: expected the update to succeed, got: ' || V_MSG);
END;
/

PROMPT --- Test 2: with AUTHORIZED_USERS empty, the same update must be refused
PROMPT
DECLARE
    V_CODE      NUMBER;
    V_MSG       VARCHAR2(400);
    V_CNT_AFTER NUMBER;
BEGIN
    DELETE FROM AUTHORIZED_USERS;

    BEGIN
        UPDATE EXAMRESULTS SET GRADE = 'A' WHERE ID = 5002;
        DBMS_OUTPUT.PUT_LINE('FAIL: the update was accepted even though AUTHORIZED_USERS is empty!');
        ROLLBACK;

    EXCEPTION
        WHEN OTHERS THEN
            V_CODE := SQLCODE;
            V_MSG  := SQLERRM;
            ROLLBACK;

            IF V_CODE = -20050 THEN
                DBMS_OUTPUT.PUT_LINE('PASS: the grade change was refused.');
                DBMS_OUTPUT.PUT_LINE('PASS: ' || V_MSG);
            ELSE
                DBMS_OUTPUT.PUT_LINE('UNEXPECTED: ' || V_MSG);
            END IF;
    END;

    SELECT COUNT(*) INTO V_CNT_AFTER FROM AUTHORIZED_USERS;
    DBMS_OUTPUT.PUT_LINE('AUTHORIZED_USERS rows after the rollback: ' || V_CNT_AFTER);
END;
/

PROMPT
DECLARE
    V_GRADE VARCHAR2(2);
    V_MSG   VARCHAR2(400);
BEGIN
    UPDATE EXAMRESULTS SET EXAM_SCORE = 77 WHERE ID = 5004;
    V_GRADE := CALCULATE_GRADE(5004);
    DBMS_OUTPUT.PUT_LINE('Feature 3 check: score 77 -> grade ' || V_GRADE);

    UPDATE EXAMRESULTS SET EXAM_SCORE = 72 WHERE ID = 5004;
    V_GRADE := CALCULATE_GRADE(5004);
    DBMS_OUTPUT.PUT_LINE('Feature 8 check: score 72 -> grade ' || V_GRADE);

    COMMIT;
EXCEPTION
    WHEN OTHERS THEN
        V_MSG := SQLERRM;
        ROLLBACK;
        DBMS_OUTPUT.PUT_LINE('FAIL: ' || V_MSG);
END;
/

PROMPT ==================== 10 - Feature 10: GPA and grade integrity ====================

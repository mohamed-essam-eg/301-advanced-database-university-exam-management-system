-- ===========================================================================
-- Feature 8 - Multi-row grade update
-- Two results are corrected in one transaction. If any row of the batch
-- fails, the whole batch is rolled back to the savepoint.
-- ===========================================================================
SET SERVEROUTPUT ON SIZE UNLIMITED
SET DEFINE OFF
SET LINESIZE 200
SET PAGESIZE 500

PROMPT
DECLARE
    TYPE t_num IS TABLE OF NUMBER;
-- Case 1: both registrations exist, so the batch commits
    V_REGS   t_num := t_num(2, 7);
    V_SCORES t_num := t_num(85, 95);
    V_RESULT_ID NUMBER;
    V_GRADE     VARCHAR2(2);
BEGIN
    -- Marks the point to come back to if anything fails
    SAVEPOINT SP_FEATURE8_OK;

    FOR i IN 1 .. V_REGS.COUNT LOOP
        SELECT ID INTO V_RESULT_ID
          FROM EXAMRESULTS
         WHERE REGISTRATION_ID = V_REGS(i);

        UPDATE EXAMRESULTS SET EXAM_SCORE = V_SCORES(i) WHERE ID = V_RESULT_ID;

        V_GRADE := CALCULATE_GRADE(V_RESULT_ID);

        DBMS_OUTPUT.PUT_LINE('Registration ' || V_REGS(i) ||
                             ' -> score ' || V_SCORES(i) ||
                             ' | grade ' || V_GRADE);
    END LOOP;

    COMMIT;
    DBMS_OUTPUT.PUT_LINE('COMMIT: every row in the batch was updated.');

EXCEPTION
    WHEN OTHERS THEN
        ROLLBACK TO SP_FEATURE8_OK;
        DBMS_OUTPUT.PUT_LINE('ROLLBACK: the batch failed, nothing was kept -> ' || SQLERRM);
END;
/

PROMPT
DECLARE
    TYPE t_num IS TABLE OF NUMBER;
-- Case 2: registration 999 does not exist, so the batch must undo itself
    V_REGS   t_num := t_num(1, 999);
    V_SCORES t_num := t_num(99, 99);
    V_RESULT_ID NUMBER;
    V_GRADE     VARCHAR2(2);
    V_MSG       VARCHAR2(400);
BEGIN
    -- The rollback target for the failing batch
    SAVEPOINT SP_FEATURE8_FAIL;

    FOR i IN 1 .. V_REGS.COUNT LOOP
        SELECT ID INTO V_RESULT_ID
          FROM EXAMRESULTS
         WHERE REGISTRATION_ID = V_REGS(i);

        UPDATE EXAMRESULTS SET EXAM_SCORE = V_SCORES(i) WHERE ID = V_RESULT_ID;
        V_GRADE := CALCULATE_GRADE(V_RESULT_ID);

        DBMS_OUTPUT.PUT_LINE('Registration ' || V_REGS(i) || ' -> score ' || V_SCORES(i));
    END LOOP;

    COMMIT;
    DBMS_OUTPUT.PUT_LINE('COMMIT: every row in the batch was updated.');

EXCEPTION
    WHEN OTHERS THEN
        V_MSG := SQLERRM;
        ROLLBACK TO SP_FEATURE8_FAIL;
        DBMS_OUTPUT.PUT_LINE('The batch failed as expected: ' || V_MSG);
        DBMS_OUTPUT.PUT_LINE('ROLLBACK TO SAVEPOINT: registration 1 was undone with the failed batch.');
END;
/

PROMPT
SELECT R.ID AS REGISTRATION_ID, R.STUDENT_ID, R.COURSE_ID, ER.EXAM_SCORE, ER.GRADE, ER.STATUS
FROM REGISTER R
JOIN EXAMRESULTS ER ON ER.REGISTRATION_ID = R.ID
WHERE R.ID IN (1, 2, 7)
ORDER BY R.ID;

PROMPT ==================== 8 - Feature 8: multi-row grade update ====================

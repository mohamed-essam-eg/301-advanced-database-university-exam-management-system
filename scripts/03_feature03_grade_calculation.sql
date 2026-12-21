-- ===========================================================================
-- Feature 3 - Grade calculation
-- One function turns a score into a letter grade and writes GRADE and
-- STATUS back to EXAMRESULTS, so a grade can never disagree with its score.
-- ===========================================================================
SET SERVEROUTPUT ON SIZE UNLIMITED
SET DEFINE OFF
SET LINESIZE 200
SET PAGESIZE 500

-- The grade rule, in one place, callable from PL/SQL and from SQL
CREATE OR REPLACE FUNCTION CALCULATE_GRADE (P_EXAMRESULT_ID IN EXAMRESULTS.ID%TYPE)
RETURN VARCHAR2
AS
    V_SCORE  EXAMRESULTS.EXAM_SCORE%TYPE;
    V_GRADE  VARCHAR2(2);
    V_STATUS VARCHAR2(10);
BEGIN
    SELECT EXAM_SCORE
      INTO V_SCORE
      FROM EXAMRESULTS
     WHERE ID = P_EXAMRESULT_ID;

    IF V_SCORE IS NULL THEN
        RAISE_APPLICATION_ERROR(-20010, 'The result has no score yet, so there is nothing to grade');
    END IF;

    IF V_SCORE < 0 OR V_SCORE > 100 THEN
        RAISE_APPLICATION_ERROR(-20011, 'Score out of range: it must be between 0 and 100');
    END IF;

    -- 90+ A, 80+ B, 70+ C, 60+ D, below 60 F
    V_GRADE := CASE
                  WHEN V_SCORE >= 90 THEN 'A'
                  WHEN V_SCORE >= 80 THEN 'B'
                  WHEN V_SCORE >= 70 THEN 'C'
                  WHEN V_SCORE >= 60 THEN 'D'
                  ELSE 'F'
               END;

    -- The status follows the letter, never the other way round
    V_STATUS := CASE WHEN V_GRADE = 'F' THEN 'Fail' ELSE 'Pass' END;

    UPDATE EXAMRESULTS
       SET GRADE  = V_GRADE,
           STATUS = V_STATUS
     WHERE ID = P_EXAMRESULT_ID;

    RETURN V_GRADE;

EXCEPTION
    WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20012, 'No exam result with ID ' || P_EXAMRESULT_ID);
END CALCULATE_GRADE;
/

PROMPT --- Tests: the boundaries, the restore, and the two error cases
PROMPT
DECLARE
    V_OLD_SCORE EXAMRESULTS.EXAM_SCORE%TYPE;
    V_OLD_GRADE EXAMRESULTS.GRADE%TYPE;
    V_NEW_GRADE EXAMRESULTS.GRADE%TYPE;
BEGIN
    SELECT EXAM_SCORE, GRADE INTO V_OLD_SCORE, V_OLD_GRADE
    FROM EXAMRESULTS WHERE ID = 5001;

    DBMS_OUTPUT.PUT_LINE('Original: score ' || V_OLD_SCORE || ' -> grade ' || V_OLD_GRADE);

    UPDATE EXAMRESULTS SET EXAM_SCORE = 95 WHERE ID = 5001;
    V_NEW_GRADE := CALCULATE_GRADE(5001);
    DBMS_OUTPUT.PUT_LINE('Score 95 -> grade ' || V_NEW_GRADE || ' (Pass)');

    UPDATE EXAMRESULTS SET EXAM_SCORE = 58 WHERE ID = 5001;
    V_NEW_GRADE := CALCULATE_GRADE(5001);
    DBMS_OUTPUT.PUT_LINE('Score 58 -> grade ' || V_NEW_GRADE || ' (Fail)');

    UPDATE EXAMRESULTS SET EXAM_SCORE = 70 WHERE ID = 5001;
    V_NEW_GRADE := CALCULATE_GRADE(5001);
    DBMS_OUTPUT.PUT_LINE('Score 70 -> grade ' || V_NEW_GRADE || ' (Pass)');

    UPDATE EXAMRESULTS SET EXAM_SCORE = V_OLD_SCORE WHERE ID = 5001;
    V_NEW_GRADE := CALCULATE_GRADE(5001);
    DBMS_OUTPUT.PUT_LINE('Restored: score ' || V_OLD_SCORE || ' -> grade ' || V_NEW_GRADE);
END;
/

PROMPT
DECLARE
    V_GRADE VARCHAR2(2);
BEGIN
    BEGIN
        UPDATE EXAMRESULTS SET EXAM_SCORE = 120 WHERE ID = 5001;
        DBMS_OUTPUT.PUT_LINE('FAIL: a score of 120 was accepted');
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('PASS: score 120 refused -> ' || SQLERRM);
    END;

    BEGIN
        V_GRADE := CALCULATE_GRADE(999999);
        DBMS_OUTPUT.PUT_LINE('FAIL: an unknown result was graded as ' || V_GRADE);
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('PASS: unknown result refused -> ' || SQLERRM);
    END;
END;
/

PROMPT
SELECT ID, REGISTRATION_ID, EXAM_SCORE, GRADE, STATUS
FROM EXAMRESULTS
ORDER BY ID;

PROMPT ==================== 3 - Feature 3: grade calculation ====================

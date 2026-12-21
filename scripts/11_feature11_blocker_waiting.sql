-- ===========================================================================
-- Feature 11 (bonus) - A session waiting on a lock
-- Session 1 takes an exclusive lock on STUDENTS and updates a row, session 2
-- inserts into REGISTER and waits until session 1 commits.
-- ===========================================================================
SET SERVEROUTPUT ON SIZE UNLIMITED
SET DEFINE OFF
SET LINESIZE 200
SET PAGESIZE 500

PROMPT --- What this demo does (a single session cannot block itself)
BEGIN
    DBMS_OUTPUT.PUT_LINE('Feature 11: blocker waiting.');
    DBMS_OUTPUT.PUT_LINE('  Session 1 (USER1): LOCK TABLE STUDENTS IN EXCLUSIVE MODE + UPDATE');
    DBMS_OUTPUT.PUT_LINE(' Session 2 (USER2): INSERT INTO REGISTER  COMMIT');
    DBMS_OUTPUT.PUT_LINE('Follow these two steps in two separate sessions to see the wait.');
END;
/

PROMPT ==================== 11 - Feature 11 (bonus): blocking session ====================

-- ===========================================================================
-- Feature 12 (bonus) - Session and lock diagnostics
-- Reads the live session and lock state out of V$SESSION and V$LOCK: who
-- waits, who blocks, and the blocking chain.
-- ===========================================================================
SET SERVEROUTPUT ON SIZE UNLIMITED
SET DEFINE OFF
SET LINESIZE 200
SET PAGESIZE 500

PROMPT --- 12.1  The sessions of this demo and what each one is doing
SELECT S.SID, S.SERIAL#, S.USERNAME, S.STATUS, S.EVENT,
       S.SECONDS_IN_WAIT, S.BLOCKING_SESSION
FROM V$SESSION S
WHERE S.USERNAME IN ('USER1', 'USER2', 'EXAM_MANAGER')
ORDER BY S.SID;

PROMPT --- 12.2  Each waiting session next to the session that blocks it
SELECT W.SID              AS WAITING_SID,
       W.SERIAL#          AS WAITING_SERIAL,
       W.USERNAME         AS WAITING_USER,
       W.EVENT            AS WAIT_EVENT,
       W.SECONDS_IN_WAIT,
       B.SID              AS BLOCKER_SID,
       B.SERIAL#          AS BLOCKER_SERIAL,
       B.USERNAME         AS BLOCKER_USER
FROM V$SESSION W
JOIN V$SESSION B ON B.SID = W.BLOCKING_SESSION
WHERE W.BLOCKING_SESSION IS NOT NULL
ORDER BY W.SID;

-- CONNECT BY walks the chain to any depth, which a single self-join cannot
PROMPT --- 12.3  The blocking chain, as an indented tree
SELECT LEVEL AS LVL,
       LPAD(' ', (LEVEL - 1) * 3) || S.SID || ',' || S.SERIAL# AS SESSION_INFO,
       S.USERNAME,
       S.EVENT,
       S.BLOCKING_SESSION
FROM V$SESSION S
WHERE S.USERNAME IN ('USER1', 'USER2', 'EXAM_MANAGER')
START WITH S.BLOCKING_SESSION IS NULL
CONNECT BY PRIOR S.SID = S.BLOCKING_SESSION;

PROMPT --- 12.4  The table and transaction locks held or requested
SELECT S.SID, S.SERIAL#, S.USERNAME,
       L.TYPE, L.LMODE, L.REQUEST, L.BLOCK
FROM V$LOCK L
JOIN V$SESSION S ON S.SID = L.SID
WHERE L.TYPE IN ('TM', 'TX')
  AND S.USERNAME IN ('USER1', 'USER2', 'EXAM_MANAGER')
ORDER BY S.SID;

-- V$LOCK is read as well because a session can wait on a lock that
-- BLOCKING_SESSION does not name, and LMODE/REQUEST separate holder from waiter
PROMPT --- 12.5  A short summary of the current blocking state
DECLARE
    V_WAITERS NUMBER;
    V_BLOCKERS NUMBER;
BEGIN
    SELECT COUNT(*) INTO V_WAITERS  FROM V$SESSION WHERE BLOCKING_SESSION IS NOT NULL;
    SELECT COUNT(DISTINCT BLOCKING_SESSION) INTO V_BLOCKERS
      FROM V$SESSION WHERE BLOCKING_SESSION IS NOT NULL;

    IF V_WAITERS = 0 THEN
        DBMS_OUTPUT.PUT_LINE('No session is waiting on a lock right now.');
        DBMS_OUTPUT.PUT_LINE('Run the demo in feature 11 (and COMMIT in session 1) to create a wait.');
        DBMS_OUTPUT.PUT_LINE('Nothing is blocked, so there is no blocker to report.');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Waiters: ' || V_WAITERS || ' | blockers: ' || V_BLOCKERS || '.');
        DBMS_OUTPUT.PUT_LINE('Read the SID and SERIAL# columns above to identify each session.');
    END IF;
END;
/

PROMPT ====================   12 - Feature 12 (Bonus) ====================

PROMPT --- Closing checks: what the schema now contains
SELECT TABLE_NAME FROM USER_TABLES ORDER BY TABLE_NAME;

PROMPT --- The triggers created by the feature scripts
SELECT TRIGGER_NAME, TRIGGER_TYPE, TRIGGERING_EVENT, STATUS
FROM USER_TRIGGERS
ORDER BY TRIGGER_NAME;

PROMPT --- The functions and procedures created by the feature scripts
SELECT OBJECT_NAME, OBJECT_TYPE, STATUS
FROM USER_OBJECTS
WHERE OBJECT_TYPE IN ('FUNCTION', 'PROCEDURE')
ORDER BY OBJECT_TYPE, OBJECT_NAME;

PROMPT --- Row counts per table
SELECT 'PROFESSORS' AS TAB_NAME, COUNT(*) AS CNT FROM PROFESSORS
UNION ALL SELECT 'COURSES',     COUNT(*) FROM COURSES
UNION ALL SELECT 'STUDENTS',    COUNT(*) FROM STUDENTS
UNION ALL SELECT 'REGISTER',    COUNT(*) FROM REGISTER
UNION ALL SELECT 'EXAMS',       COUNT(*) FROM EXAMS
UNION ALL SELECT 'EXAMRESULTS', COUNT(*) FROM EXAMRESULTS
UNION ALL SELECT 'WARNINGS',    COUNT(*) FROM WARNINGS
UNION ALL SELECT 'AUDITTRAIL',  COUNT(*) FROM AUDITTRAIL
UNION ALL SELECT 'AUTHORIZED_USERS', COUNT(*) FROM AUTHORIZED_USERS;

COMMIT;

PROMPT ==================================================================
PROMPT     Feature 12 - session and lock diagnostics complete.
PROMPT ==================================================================

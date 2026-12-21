-- ===========================================================================
-- Feature 1 - Users, roles and privileges
-- Cleans up the objects of the previous run, creates the demo accounts and
-- the GRADE_ADMIN role, and logs every user creation with a database trigger.
-- ===========================================================================
SET SERVEROUTPUT ON SIZE UNLIMITED
SET DEFINE OFF
SET LINESIZE 200
SET PAGESIZE 500

-- 0.0  Clean up: drop the triggers, tables, functions, procedures and
--      sequences of the whole project, so the scripts can be run again.
DECLARE
    TYPE t_names IS TABLE OF VARCHAR2(40);

    V_DROPPED NUMBER := 0;

    PROCEDURE TRY_DDL (P_STMT IN VARCHAR2) IS
    BEGIN
        EXECUTE IMMEDIATE P_STMT;
        V_DROPPED := V_DROPPED + 1;
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE NOT IN (-942, -4080, -4043, -2289, -2275, -1031) THEN
                DBMS_OUTPUT.PUT_LINE('Warning: could not drop ' || P_STMT || ' -> ' || SQLERRM);
            END IF;
    END TRY_DDL;

    V_TRIGGERS t_names := t_names(
        'TRG_LOG_NEW_USER',
        'TRG_VALIDATE_PREREQUISITE',
        'TRG_AUDIT_REGISTER_INS',
        'TRG_AUDIT_REGISTER_DEL',
        'TRG_GRADE_AUTH');

    V_TABLES t_names := t_names(
        'EXAMRESULTS',
        'EXAMS',
        'REGISTER',
        'WARNINGS',
        'AUDITTRAIL',
        'COURSES',
        'STUDENTS',
        'PROFESSORS',
        'AUTHORIZED_USERS',
        'DBUSERCREATIONLOG');

    V_FUNCS t_names := t_names(
        'CALCULATE_GRADE',
        'GET_STUDENT_GPA',
        'IS_GRADE_AUTHORIZED');

    V_PROCS t_names := t_names(
        'ISSUE_FAILURE_WARNINGS',
        'SUSPEND_WARNED_STUDENTS',
        'REPORT_COURSE_PERFORMANCE',
        'PRINT_EXAM_SCHEDULE');

    V_SEQS t_names := t_names(
        'SEQ_REGISTER',
        'SEQ_EXAMRESULTS',
        'SEQ_AUDITTRAIL',
        'SEQ_WARNINGS');
BEGIN
    DBMS_OUTPUT.PUT_LINE('--- 0.0: cleaning up the objects of the previous run');

    FOR i IN 1 .. V_TRIGGERS.COUNT LOOP
        TRY_DDL('DROP TRIGGER ' || V_TRIGGERS(i));
    END LOOP;

    FOR i IN 1 .. V_TABLES.COUNT LOOP
        TRY_DDL('DROP TABLE ' || V_TABLES(i) || ' CASCADE CONSTRAINTS PURGE');
    END LOOP;

    FOR i IN 1 .. V_FUNCS.COUNT LOOP
        TRY_DDL('DROP FUNCTION ' || V_FUNCS(i));
    END LOOP;

    FOR i IN 1 .. V_PROCS.COUNT LOOP
        TRY_DDL('DROP PROCEDURE ' || V_PROCS(i));
    END LOOP;

    FOR i IN 1 .. V_SEQS.COUNT LOOP
        TRY_DDL('DROP SEQUENCE ' || V_SEQS(i));
    END LOOP;

    DBMS_OUTPUT.PUT_LINE(V_DROPPED || ' objects dropped.');
END;
/

-- 0.1  The log the system trigger writes into
CREATE TABLE DBUSERCREATIONLOG (
    USERNAME      VARCHAR2(30)  NOT NULL,
    CREATED_BY    VARCHAR2(30)  NOT NULL,
    CREATION_DATE TIMESTAMP DEFAULT SYSTIMESTAMP
);

-- 0.2  System trigger: fires on every CREATE in the database and records
--      it when the created object is a user.
CREATE OR REPLACE TRIGGER TRG_LOG_NEW_USER
AFTER CREATE ON DATABASE
DECLARE
    V_DUMMY NUMBER;
BEGIN
    IF ORA_DICT_OBJ_TYPE = 'USER' THEN
        INSERT INTO DBUSERCREATIONLOG (USERNAME, CREATED_BY, CREATION_DATE)
        VALUES (ORA_DICT_OBJ_NAME, ORA_LOGIN_USER, SYSTIMESTAMP);
    END IF;
END TRG_LOG_NEW_USER;
/

-- 0.3  The demo schema user: created if it is missing, reset if it is there
DECLARE
    V_CNT NUMBER;
BEGIN
    SELECT COUNT(*) INTO V_CNT FROM DBA_USERS WHERE USERNAME = 'EXAM_MANAGER';

    IF V_CNT = 0 THEN
        EXECUTE IMMEDIATE 'CREATE USER EXAM_MANAGER IDENTIFIED BY "<change-me>"';
        DBMS_OUTPUT.PUT_LINE('EXAM_MANAGER created (password: <change-me>)');
    ELSE
        EXECUTE IMMEDIATE 'ALTER USER EXAM_MANAGER IDENTIFIED BY "<change-me>" ACCOUNT UNLOCK';
        DBMS_OUTPUT.PUT_LINE('EXAM_MANAGER already existed - password reset, account unlocked');
    END IF;
END;
/

-- 0.4  Only the object-creation privileges this project needs
GRANT CREATE SESSION, CREATE TABLE, CREATE VIEW, CREATE SEQUENCE,
      CREATE PROCEDURE, CREATE TRIGGER TO EXAM_MANAGER;

DECLARE
    V_CNT NUMBER;
BEGIN
    SELECT COUNT(*) INTO V_CNT FROM DBA_TABLESPACES WHERE TABLESPACE_NAME = 'USERS';
    IF V_CNT > 0 THEN
        EXECUTE IMMEDIATE 'ALTER USER EXAM_MANAGER QUOTA UNLIMITED ON USERS';
    ELSE
        EXECUTE IMMEDIATE 'GRANT UNLIMITED TABLESPACE TO EXAM_MANAGER';
    END IF;
END;
/

BEGIN
    EXECUTE IMMEDIATE 'GRANT SELECT ON SYS.V_$SESSION TO EXAM_MANAGER';
    EXECUTE IMMEDIATE 'GRANT SELECT ON SYS.V_$LOCK    TO EXAM_MANAGER';
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('Could not grant access to V$SESSION and V$LOCK: ' || SQLERRM);
END;
/

-- 0.5  A role for the grade administrators, used by feature 10
DECLARE
    V_CNT NUMBER;
BEGIN
    SELECT COUNT(*) INTO V_CNT FROM DBA_ROLES WHERE ROLE = 'GRADE_ADMIN';
    IF V_CNT = 0 THEN
        EXECUTE IMMEDIATE 'CREATE ROLE GRADE_ADMIN';
        DBMS_OUTPUT.PUT_LINE('Role created: GRADE_ADMIN');
    END IF;
END;
/
GRANT GRADE_ADMIN TO EXAM_MANAGER;

-- 0.6  The two demo users the locking demo of feature 11 needs
DECLARE
    TYPE t_users IS TABLE OF VARCHAR2(30);
    V_USERS t_users := t_users('USER1', 'USER2');
    V_CNT   NUMBER;
BEGIN
    FOR i IN 1 .. V_USERS.COUNT LOOP
        SELECT COUNT(*) INTO V_CNT FROM DBA_USERS WHERE USERNAME = V_USERS(i);

        IF V_CNT = 0 THEN
            EXECUTE IMMEDIATE 'CREATE USER ' || V_USERS(i) || ' IDENTIFIED BY "<change-me>"';
            DBMS_OUTPUT.PUT_LINE(V_USERS(i) || ' created (password: <change-me>)');
        ELSE
            EXECUTE IMMEDIATE 'ALTER USER ' || V_USERS(i) || ' IDENTIFIED BY "<change-me>" ACCOUNT UNLOCK';
            DBMS_OUTPUT.PUT_LINE(V_USERS(i) || ' already existed - password reset, account unlocked');
        END IF;
    END LOOP;
END;
/

GRANT CREATE SESSION, CREATE TABLE TO USER1;

GRANT CREATE SESSION TO USER2;

DECLARE
    V_CNT NUMBER;
BEGIN
    SELECT COUNT(*) INTO V_CNT FROM DBA_TABLESPACES WHERE TABLESPACE_NAME = 'USERS';
    IF V_CNT > 0 THEN
        EXECUTE IMMEDIATE 'ALTER USER USER1 QUOTA UNLIMITED ON USERS';
    ELSE
        EXECUTE IMMEDIATE 'GRANT UNLIMITED TABLESPACE TO USER1';
    END IF;
END;
/

-- 0.7  A throwaway user, created only to show the trigger firing
DECLARE
    V_CNT NUMBER;
BEGIN
    SELECT COUNT(*) INTO V_CNT FROM DBA_USERS WHERE USERNAME = 'DEMO_TEMP_USER';

    IF V_CNT = 0 THEN
        EXECUTE IMMEDIATE 'CREATE USER DEMO_TEMP_USER IDENTIFIED BY "<change-me>"';
        DBMS_OUTPUT.PUT_LINE('DEMO_TEMP_USER created - the trigger should log it');
    ELSE
        DBMS_OUTPUT.PUT_LINE('DEMO_TEMP_USER already existed');
    END IF;
END;
/

PROMPT --- Rows written by the user-creation trigger
SELECT USERNAME,
       CREATED_BY,
       TO_CHAR(CREATION_DATE, 'YYYY-MM-DD HH24:MI:SS') AS CREATION_DATE
FROM DBUSERCREATIONLOG
ORDER BY CREATION_DATE;

DECLARE
BEGIN
    EXECUTE IMMEDIATE 'DROP USER DEMO_TEMP_USER CASCADE';
    DBMS_OUTPUT.PUT_LINE('DEMO_TEMP_USER dropped again');
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('Could not drop DEMO_TEMP_USER: ' || SQLERRM);
END;
/

PROMPT ==================== 0 - Feature 1: users and privileges ====================

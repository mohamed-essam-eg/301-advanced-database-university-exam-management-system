-- ===========================================================================
-- Feature 5 - Audit trail on REGISTER
-- Every insert and delete of an enrolment is written to AUDITTRAIL with the
-- old and new row image, whoever caused the change.
-- ===========================================================================
SET SERVEROUTPUT ON SIZE UNLIMITED
SET DEFINE OFF
SET LINESIZE 200
SET PAGESIZE 500

-- BEFORE INSERT: the log row is written even if a later constraint on the
-- same row fails.
CREATE OR REPLACE TRIGGER TRG_AUDIT_REGISTER_INS
BEFORE INSERT ON REGISTER
FOR EACH ROW
BEGIN
    INSERT INTO AUDITTRAIL (ID, TABLE_NAME, OPERATION, OLD_DATA, NEW_DATA, "TIMESTAMP")
    VALUES (SEQ_AUDITTRAIL.NEXTVAL,
            'Register',
            'INSERT',
            NULL,
            'ID=' || :NEW.ID || ' | STUDENT_ID=' || :NEW.STUDENT_ID ||
            ' | COURSE_ID=' || :NEW.COURSE_ID,
            SYSTIMESTAMP);
END;
/

-- BEFORE DELETE: the old image is kept, so a removed enrolment leaves a trace
CREATE OR REPLACE TRIGGER TRG_AUDIT_REGISTER_DEL
BEFORE DELETE ON REGISTER
FOR EACH ROW
BEGIN
    INSERT INTO AUDITTRAIL (ID, TABLE_NAME, OPERATION, OLD_DATA, NEW_DATA, "TIMESTAMP")
    VALUES (SEQ_AUDITTRAIL.NEXTVAL,
            'Register',
            'DELETE',
            'ID=' || :OLD.ID || ' | STUDENT_ID=' || :OLD.STUDENT_ID ||
            ' | COURSE_ID=' || :OLD.COURSE_ID,
            NULL,
            SYSTIMESTAMP);
END;
/

PROMPT --- Test: one insert, then one delete, each committed
PROMPT
DECLARE
    V_NEW_ID NUMBER;
BEGIN
    V_NEW_ID := SEQ_REGISTER.NEXTVAL;

    INSERT INTO REGISTER (ID, STUDENT_ID, COURSE_ID)
    VALUES (V_NEW_ID, 5, 103);

    DBMS_OUTPUT.PUT_LINE('Enrolment inserted with ID ' || V_NEW_ID);

    COMMIT;
END;
/

PROMPT
DECLARE
    V_ID NUMBER;
BEGIN
    SELECT MAX(ID) INTO V_ID
    FROM REGISTER
    WHERE STUDENT_ID = 5 AND COURSE_ID = 103;

    DELETE FROM REGISTER WHERE ID = V_ID;
    DBMS_OUTPUT.PUT_LINE('Enrolment deleted: ID ' || V_ID);

    COMMIT;
END;
/

PROMPT
SELECT ID, TABLE_NAME, OPERATION, OLD_DATA, NEW_DATA,
       TO_CHAR("TIMESTAMP", 'YYYY-MM-DD HH24:MI:SS') AS TS
FROM AUDITTRAIL
ORDER BY ID;

PROMPT ==================== 5 - Feature 5: audit trail ====================

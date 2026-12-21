-- ===========================================================================
-- Feature 9 - Suspension
-- A student with three warnings or more loses the Active status. The change
-- is written to AUDITTRAIL, and a second run changes nothing.
-- ===========================================================================
SET SERVEROUTPUT ON SIZE UNLIMITED
SET DEFINE OFF
SET LINESIZE 200
SET PAGESIZE 500

-- The condition is a count of related rows, so it belongs in HAVING
CREATE OR REPLACE PROCEDURE SUSPEND_WARNED_STUDENTS
AS
    CURSOR C_WARNED IS
        SELECT S.ID, S.NAME, S.ACADEMIC_STATUS, COUNT(W.ID) AS WARN_COUNT
          FROM STUDENTS S
          JOIN WARNINGS W ON W.STUDENT_ID = S.ID
         GROUP BY S.ID, S.NAME, S.ACADEMIC_STATUS
        HAVING COUNT(W.ID) >= 3;

    V_OLD_STATUS VARCHAR2(20);
    V_UPDATED    NUMBER := 0;
BEGIN
    DBMS_OUTPUT.PUT_LINE('--- Students with three warnings or more');

    FOR rec IN C_WARNED LOOP

        -- Already suspended: report it and leave the row alone
        IF rec.ACADEMIC_STATUS = 'Suspended' THEN
            DBMS_OUTPUT.PUT_LINE('ALREADY SUSPENDED: ' || rec.ID || ' - ' || rec.NAME ||
                                 ' (' || rec.WARN_COUNT || ' warnings).');
        ELSE
            V_OLD_STATUS := rec.ACADEMIC_STATUS;

            UPDATE STUDENTS
               SET ACADEMIC_STATUS = 'Suspended'
             WHERE ID = rec.ID;

            -- No trigger covers STUDENTS, so the audit row is written here,
            -- next to the change it records
            INSERT INTO AUDITTRAIL (ID, TABLE_NAME, OPERATION, OLD_DATA, NEW_DATA, "TIMESTAMP")
            VALUES (SEQ_AUDITTRAIL.NEXTVAL,
                    'Students',
                    'UPDATE',
                    'ID=' || rec.ID || ' | ACADEMIC_STATUS=' || V_OLD_STATUS,
                    'ID=' || rec.ID || ' | ACADEMIC_STATUS=Suspended',
                    SYSTIMESTAMP);

            V_UPDATED := V_UPDATED + 1;
            DBMS_OUTPUT.PUT_LINE('SUSPENDED: ' || rec.ID || ' - ' || rec.NAME ||
                                 ' was ' || V_OLD_STATUS || ', now Suspended (' ||
                                 rec.WARN_COUNT || ' warnings).');
        END IF;

    END LOOP;

    DBMS_OUTPUT.PUT_LINE('Students suspended in this run: ' || V_UPDATED);

    COMMIT;
END SUSPEND_WARNED_STUDENTS;
/

PROMPT
BEGIN
    SUSPEND_WARNED_STUDENTS;
END;
/

PROMPT
BEGIN
    SUSPEND_WARNED_STUDENTS;
END;
/

PROMPT
SELECT ID, NAME, ACADEMIC_STATUS FROM STUDENTS ORDER BY ID;

SELECT ID, TABLE_NAME, OPERATION, OLD_DATA, NEW_DATA,
       TO_CHAR("TIMESTAMP", 'YYYY-MM-DD HH24:MI:SS') AS TS
FROM AUDITTRAIL
WHERE TABLE_NAME = 'Students'
ORDER BY ID;

PROMPT ==================== 9 - Feature 9: suspension ====================

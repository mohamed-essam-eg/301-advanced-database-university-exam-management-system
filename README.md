# 301 Advanced Databases — University Exam Management System (Oracle)

An Oracle Database schema and PL/SQL layer for a university exam management system, built for the **301 Advanced Databases** course, Task 3.

The system keeps professors, courses and their prerequisites, student registrations, exams, exam results, warnings and an audit trail. On top of the tables it implements twelve features in PL/SQL: triggers that enforce registration and grade-change rules, functions for grade calculation and GPA, procedures for warnings, course reports and suspensions, transaction control for multi-row grade updates, and two bonus features on locking and session diagnostics.

Everything runs in one schema named **`manager`**, on Oracle Database 19c or later (tested on Oracle Database Express Edition).

## Repository layout

```
301-advanced-database-university-exam-management-system/
  README.md
  scripts/
    01_schema_setup.sql                     tables, constraints, sequences, sample data
    00_feature01_users_and_privileges.sql   feature 1  users, roles and privileges
    02_feature02_eligibility.sql            feature 2  prerequisite check on registration
    03_feature03_grade_calculation.sql      feature 3  score to grade
    04_feature04_automated_warnings.sql     feature 4  failure warnings
    05_feature05_audit_trail.sql            feature 5  audit trail on REGISTER
    06_feature06_course_performance.sql     feature 6  per-course performance report
    07_feature07_exam_schedule.sql          feature 7  exam schedule per course
    08_feature08_multi_exam_update.sql      feature 8  multi-row grade update in one transaction
    09_feature09_suspension.sql             feature 9  suspend warned students
    10_feature10_gpa_and_integrity.sql      feature 10 GPA and grade-change authorization
    11_feature11_blocker_waiting.sql        feature 11 bonus: a session waiting on a lock
    12_feature12_blocker_sessions.sql       feature 12 bonus: blocker diagnostics from V$SESSION
  docs/
    report.md    the full written report
    erd.png      schema diagram
    erd.svg      the same diagram as vector
    erd.dot      the diagram source (Graphviz)
```

The file names carry the order they were written in. The order you must **run** them in is the one in [How to run](#how-to-run): `01_schema_setup.sql` comes first, then `00` to `12`.

## Schema

![Schema diagram](docs/erd.png)

Nine tables:

| Table | What it holds | Keys and rules |
|---|---|---|
| `PROFESSORS` | teaching staff | `ID` PK |
| `COURSES` | courses, their professor and their prerequisite | `ID` PK, `PROFESSOR_ID` FK to `PROFESSORS`, `PREREQUISITE_COURSE_ID` FK to `COURSES` (self-reference), `CREDIT_HOURS` between 1 and 6 |
| `STUDENTS` | students and their academic standing | `ID` PK, `ACADEMIC_STATUS` is `Active` or `Suspended` |
| `REGISTER` | one row per student-course enrolment | `ID` PK, FKs to `STUDENTS` and `COURSES`, `UNIQUE (STUDENT_ID, COURSE_ID)` |
| `EXAMS` | exam dates per course | `ID` PK, `COURSE_ID` FK, `EXAM_TYPE` is `Midterm`, `Final` or `Quiz` |
| `EXAMRESULTS` | the result of an enrolment | `ID` PK, `REGISTRATION_ID` FK and `UNIQUE` (one result per enrolment), `EXAM_SCORE` between 0 and 100, `STATUS` is `Pass` or `Fail` |
| `WARNINGS` | warnings issued to a student | `ID` PK, `STUDENT_ID` FK |
| `AUDITTRAIL` | every change the triggers log | `ID` PK, no FK: it records rows from more than one table |
| `AUTHORIZED_USERS` | the database users allowed to change a grade | `USERNAME` PK |

A tenth table, `DBUSERCREATIONLOG`, is created by feature 1 rather than by the schema script: the system trigger `TRG_LOG_NEW_USER` writes a row into it for every database user that is created. It appears in the diagram because that trigger belongs to it.

Four sequences feed the surrogate keys: `SEQ_REGISTER` (from 1000), `SEQ_EXAMRESULTS` (from 6000), `SEQ_AUDITTRAIL` (from 1) and `SEQ_WARNINGS` (from 100).

`01_schema_setup.sql` also loads sample data: 3 professors, 5 courses (two of them with a prerequisite), 6 students, 12 enrolments, 12 results, 6 exams and 3 warnings, then grants read and write privileges to the two demo users `USER1` and `USER2`.

## Features

| # | Feature | File | Object created | What it does |
|---|---|---|---|---|
| 1 | Users and privileges | `scripts/00_feature01_users_and_privileges.sql` | table `DBUSERCREATIONLOG`, trigger `TRG_LOG_NEW_USER`, users `EXAM_MANAGER` / `USER1` / `USER2`, role `GRADE_ADMIN` | Cleans the old objects, then creates the accounts, the role and the object privileges. A database-level trigger logs every user creation into `DBUSERCREATIONLOG`. |
| 2 | Registration eligibility | `scripts/02_feature02_eligibility.sql` | compound trigger `TRG_VALIDATE_PREREQUISITE` | Refuses an enrolment in a course whose prerequisite the student has not passed. Validates the whole statement, so a multi-row insert is checked as a set. |
| 3 | Grade calculation | `scripts/03_feature03_grade_calculation.sql` | function `CALCULATE_GRADE` | Turns a score into a letter grade (A 90+, B 80+, C 70+, D 60+, F below) and writes `GRADE` and `STATUS` back to `EXAMRESULTS`. Rejects a missing result and an out-of-range score. |
| 4 | Automated warnings | `scripts/04_feature04_automated_warnings.sql` | procedure `ISSUE_FAILURE_WARNINGS` | Issues a warning to every student failing two or more courses, and does not issue the same warning twice. |
| 5 | Audit trail | `scripts/05_feature05_audit_trail.sql` | triggers `TRG_AUDIT_REGISTER_INS`, `TRG_AUDIT_REGISTER_DEL` | Writes the old and new row image of every insert and delete on `REGISTER` into `AUDITTRAIL`, with the user and the timestamp. |
| 6 | Course performance | `scripts/06_feature06_course_performance.sql` | procedure `REPORT_COURSE_PERFORMANCE` | Prints a per-course report: each student with score, grade and status, then the pass, fail and no-result counts and the pass rate. |
| 7 | Exam schedule | `scripts/07_feature07_exam_schedule.sql` | procedure `PRINT_EXAM_SCHEDULE` | Prints every exam of a course in date order, and says so when a course has no exams. |
| 8 | Multi-row grade update | `scripts/08_feature08_multi_exam_update.sql` | anonymous block with `SAVEPOINT` | Updates and recalculates several results in one transaction. If any row fails, the whole set rolls back to the savepoint, so a batch is never half-applied. |
| 9 | Suspension | `scripts/09_feature09_suspension.sql` | procedure `SUSPEND_WARNED_STUDENTS` | Sets `ACADEMIC_STATUS` to `Suspended` for students with three or more warnings, writes the change to `AUDITTRAIL`, and skips students already suspended. |
| 10 | GPA and grade integrity | `scripts/10_feature10_gpa_and_integrity.sql` | functions `GET_STUDENT_GPA`, `IS_GRADE_AUTHORIZED`, trigger `TRG_GRADE_AUTH` | Computes a credit-weighted GPA on the 4.0 scale, and blocks any direct `UPDATE` of `EXAMRESULTS.GRADE` from a user that is not listed in `AUTHORIZED_USERS`. |
| 11 | Bonus: waiting on a lock | `scripts/11_feature11_blocker_waiting.sql` | two SQL Developer sessions | Sets up the classic blocking case: session 1 takes an exclusive lock on `STUDENTS` and updates it, session 2 inserts into `REGISTER` and waits. |
| 12 | Bonus: session diagnostics | `scripts/12_feature12_blocker_sessions.sql` | queries on `V$SESSION` and `V$LOCK` | Finds the waiting sessions, joins each to its blocking session, walks the blocking tree with `CONNECT BY`, and reads the `TM` and `TX` locks. |

Features 11 and 12 are the bonus part. Everything else is required.

## How to run

You need Oracle Database 19c or later, and SQL Developer (or SQL\*Plus) connected as the schema owner `manager`.

1. **Grant the privileges the schema needs.** Run this once as `SYSTEM` on your local connection:

   ```sql
   GRANT CREATE SEQUENCE, CREATE VIEW, CREATE PROCEDURE,
         CREATE TRIGGER, CREATE TABLE TO manager;
   GRANT SELECT_CATALOG_ROLE TO manager;
   ```

   `SELECT_CATALOG_ROLE` is what lets feature 1 read `DBA_USERS`, `DBA_ROLES` and `DBA_TABLESPACES` when it creates the demo accounts.

2. **Authorize the schema owner.** Feature 10 blocks grade changes from anyone not in `AUTHORIZED_USERS`, and the owner of the schema must be in it:

   ```sql
   INSERT INTO AUTHORIZED_USERS (USERNAME, ROLE_DESC)
   VALUES ('MANAGER', 'Project schema owner');
   COMMIT;
   ```

   Run it after step 3, since `01_schema_setup.sql` creates the table.

3. **Run the scripts, in this order.** Open each file in SQL Developer, press `Ctrl+A` then `F5` (Run Script, not Run Statement).

   | Order | File |
   |---|---|
   | 1 | `scripts/01_schema_setup.sql` |
   | 2 | `scripts/00_feature01_users_and_privileges.sql` |
   | 3 | `scripts/02_feature02_eligibility.sql` |
   | 4 | `scripts/03_feature03_grade_calculation.sql` |
   | 5 | `scripts/04_feature04_automated_warnings.sql` |
   | 6 | `scripts/05_feature05_audit_trail.sql` |
   | 7 | `scripts/06_feature06_course_performance.sql` |
   | 8 | `scripts/07_feature07_exam_schedule.sql` |
   | 9 | `scripts/08_feature08_multi_exam_update.sql` |
   | 10 | `scripts/09_feature09_suspension.sql` |
   | 11 | `scripts/10_feature10_gpa_and_integrity.sql` |
   | 12 | `scripts/11_feature11_blocker_waiting.sql` (bonus) |
   | 13 | `scripts/12_feature12_blocker_sessions.sql` (bonus) |

   Each file starts with `SET SERVEROUTPUT ON`, so the `DBMS_OUTPUT` output appears in the Script Output pane. Every file ends with its own tests, which print `PASS` or `FAIL` lines.

4. **Feature 11 needs two sessions.** Open two SQL Developer connections, one as `USER1` and one as `USER2`, and follow the two steps the script prints:

   ```sql
   -- session 1 (USER1)
   LOCK TABLE manager.STUDENTS IN EXCLUSIVE MODE;
   UPDATE manager.STUDENTS SET ACADEMIC_STATUS = 'Suspended' WHERE ID = 5;

   -- session 2 (USER2): this waits on session 1
   INSERT INTO manager.REGISTER (ID, STUDENT_ID, COURSE_ID) VALUES (9001, 5, 102);
   COMMIT;
   ```

   While session 2 waits, run `12_feature12_blocker_sessions.sql` in a third session to see the block. Committing in session 1 releases session 2.

5. **To run it again from scratch**, start at `00_feature01_users_and_privileges.sql`: its first block drops the triggers, tables, functions, procedures and sequences it knows about, so a second run does not collide with the first.

### Passwords

The account passwords in `00_feature01_users_and_privileges.sql` are written as `<change-me>`. Replace them with your own before running, and keep them out of the repository.

## Test evidence

Every feature script ends with the checks for that feature, and prints `PASS` when the check behaves as designed. `docs/report.md` has the table of what each check does and what it expects, feature by feature.

## Team

| # | Member | Student ID |
|---|---|---|
| 1 | محمد عصام صادق | 931260080 |
| 2 | محمد حسين جمعه | 931260079 |
| 3 | عبدالله حماده ثابت | 931240206 |
| 4 | عبدالعزيز احمد عزيز | 931240204 |
| 5 | بسنت صالح عبدالسيد | 931240084 |
| 6 | مريم محمد محمود | 931260051 |
| 7 | عمر خالد احمد | 931240228 |

## Notes

- The schema is named `manager` throughout this repository, because that is the schema the scripts were run and tested on.
- Some scripts still refer to `EXAM_MANAGER` internally: feature 1 creates that database user, and features 11 and 12 filter `V$SESSION` on it. It is a demo account created by feature 1, not the schema name.
- The two bonus features are the lock-waiting demo (11) and the session diagnostics (12).

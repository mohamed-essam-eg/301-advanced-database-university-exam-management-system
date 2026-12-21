# University Exam Management System — Project Report

**Course:** 301 Advanced Databases
**Task:** Task 3 — Oracle database and PL/SQL implementation
**Schema:** `manager`
**DBMS:** Oracle Database 19c or later (tested on Oracle Database Express Edition)

---

## 1. What the system is

The project is the database layer of a university exam management system. It stores the academic structure of a faculty (professors, courses, course prerequisites), the students and their enrolments, the exams held for each course, and the result of every enrolment. On top of that it applies the rules a faculty actually needs: a student cannot take a course before passing its prerequisite, a score becomes a letter grade, a student who keeps failing gets a warning and eventually loses their enrolment status, and nobody outside an authorized list may change a grade.

The work is one Oracle schema and twelve features implemented in SQL and PL/SQL. Ten of them are the required features; the last two are the bonus features on locking and on session diagnostics.

The whole implementation is a set of SQL scripts, one file per feature, so each feature can be read, run and marked on its own. Every script creates its objects and then runs its own tests, printing `PASS` or `FAIL` for each check.

## 2. Scope and assumptions

- One schema owns everything: the tables, the PL/SQL objects and the sample data. It is named **`manager`**, which is the schema the scripts were run on.
- Feature 1 creates three extra database users (`EXAM_MANAGER`, `USER1`, `USER2`) and a role (`GRADE_ADMIN`) to demonstrate privileges and, later, locking between two sessions. These are demo accounts created by the script; they are not the schema itself. Some scripts still name `EXAM_MANAGER` internally, which is why the name appears in the code even though the schema is `manager`.
- The data is a fixed sample set loaded by the schema script: 3 professors, 5 courses, 6 students, 12 enrolments, 12 results, 6 exams and 3 warnings. The tests refer to those rows by their IDs (student 3, course 201, result 5001 and so on), so the tests expect the sample data exactly as loaded.
- Everything runs from SQL Developer (or SQL\*Plus) as the schema owner. No application layer is part of this task.

## 3. Database design

### 3.1 Tables

| Table | Purpose | Columns of note |
|---|---|---|
| `PROFESSORS` | the teaching staff | `ID`, `NAME` (not null), `DEPARTMENT` |
| `COURSES` | the courses and who teaches them | `ID`, `NAME` (not null), `PROFESSOR_ID`, `CREDIT_HOURS`, `PREREQUISITE_COURSE_ID` |
| `STUDENTS` | students and their standing | `ID`, `NAME` (not null), `ACADEMIC_STATUS` (default `Active`), `TOTAL_CREDITS` |
| `REGISTER` | one row per student-course enrolment | `ID`, `STUDENT_ID`, `COURSE_ID` |
| `EXAMS` | the exams of a course | `ID`, `COURSE_ID`, `EXAM_DATE`, `EXAM_TYPE` |
| `EXAMRESULTS` | the result of an enrolment | `ID`, `REGISTRATION_ID`, `EXAM_SCORE`, `GRADE`, `STATUS` |
| `WARNINGS` | warnings issued to a student | `ID`, `STUDENT_ID`, `WARNING_REASON`, `WARNING_DATE` |
| `AUDITTRAIL` | the log the triggers write | `ID`, `TABLE_NAME`, `OPERATION`, `OLD_DATA`, `NEW_DATA`, `"TIMESTAMP"` |
| `AUTHORIZED_USERS` | database users allowed to change a grade | `USERNAME`, `ROLE_DESC` |

### 3.2 Relationships

```
PROFESSORS 1 ──── N COURSES
COURSES    1 ──── N COURSES        (PREREQUISITE_COURSE_ID, self-reference)
COURSES    1 ──── N REGISTER
STUDENTS   1 ──── N REGISTER
COURSES    1 ──── N EXAMS
REGISTER   1 ──── 1 EXAMRESULTS
STUDENTS   1 ──── N WARNINGS
```

`AUDITTRAIL`, `AUTHORIZED_USERS` and `DBUSERCREATIONLOG` stand apart: no foreign key points at them and they point at nothing. They are written by triggers and read by triggers, so they hold free text rather than references. That is deliberate — an audit log must survive the row it describes, so a foreign key to `REGISTER` would either block a delete or delete the evidence of it.

`REGISTER` is the centre of the model. It is the many-to-many table between `STUDENTS` and `COURSES`, and the result of an enrolment hangs off it rather than off the student or the course. That choice is what makes the prerequisite rule expressible: "has this student passed the prerequisite course" is a join from `REGISTER` to `EXAMRESULTS` filtered on the same `STUDENT_ID` and the prerequisite `COURSE_ID`.

### 3.3 Constraints

The schema pushes as many rules as possible into declarative constraints, so the data cannot go wrong even when it is changed by a path that no procedure controls:

| Constraint | On | Rule |
|---|---|---|
| `PK_*` | every table | primary keys |
| `FK_COURSES_PROFESSOR` | `COURSES.PROFESSOR_ID` | the professor must exist |
| `FK_COURSES_PREREQ` | `COURSES.PREREQUISITE_COURSE_ID` | the prerequisite course must exist |
| `CK_COURSES_CREDITS` | `COURSES.CREDIT_HOURS` | between 1 and 6 |
| `CK_STUDENTS_STATUS` | `STUDENTS.ACADEMIC_STATUS` | `Active` or `Suspended` |
| `UQ_REGISTER` | `REGISTER` | a student cannot enrol twice in the same course |
| `FK_REGISTER_STUDENT`, `FK_REGISTER_COURSE` | `REGISTER` | both sides of an enrolment must exist |
| `CK_EXAMS_TYPE` | `EXAMS.EXAM_TYPE` | `Midterm`, `Final` or `Quiz` |
| `UQ_RESULTS_REGISTER` | `EXAMRESULTS.REGISTRATION_ID` | one result per enrolment |
| `CK_RESULTS_SCORE` | `EXAMRESULTS.EXAM_SCORE` | between 0 and 100 |
| `CK_RESULTS_STATUS` | `EXAMRESULTS.STATUS` | `Pass` or `Fail` |

The rules that need to look at other rows, or that need to act at a moment in time, cannot be declared, and those are exactly what the PL/SQL features implement: prerequisite checking, grade calculation, warning generation, suspension and grade-change authorization.

### 3.4 Surrogate keys

Four sequences supply the surrogate keys of the tables that grow at run time: `SEQ_REGISTER` from 1000, `SEQ_EXAMRESULTS` from 6000, `SEQ_AUDITTRAIL` from 1 and `SEQ_WARNINGS` from 100. The other tables are seeded with explicit IDs because the tests refer to those IDs.

---

## 4. The features

Each feature below is described the same way: the idea, what the implementation does, the tool used and why that tool, and the tests that come with it.

### Feature 1 — Users and privileges

**Idea.** A database schema is only as safe as the accounts around it. The feature sets up the accounts the rest of the project needs, gives each one only the privileges it requires, and records every account creation in a log.

**What it does.** The script starts with a clean-up block that drops the objects of the whole project — five triggers, ten tables, three functions, four procedures and four sequences — so the project can be re-run on the same schema without collisions. It then creates `DBUSERCREATIONLOG` and the trigger `TRG_LOG_NEW_USER`, an `AFTER CREATE ON DATABASE` trigger that writes a row for every new database user. It creates the user `EXAM_MANAGER`, grants it the object-creation privileges, a quota on the `USERS` tablespace, and read access to `V_$SESSION` and `V_$LOCK`, which features 11 and 12 need. It creates the role `GRADE_ADMIN`, the two demo users `USER1` and `USER2`, and a temporary user that is created and dropped again to prove the log trigger fires.

**Tool used and why.** An anonymous PL/SQL block with dynamic SQL (`EXECUTE IMMEDIATE`), because `CREATE USER` and `GRANT` are DDL and cannot be issued directly from PL/SQL. The block checks `DBA_USERS`, `DBA_ROLES` and `DBA_TABLESPACES` first, so it creates an object only when it is missing and alters it otherwise; that is what makes the script re-runnable. A local procedure `TRY_DDL` wraps each `DROP` and ignores the "does not exist" errors (ORA-00942, ORA-04080, ORA-04043, ORA-02289, ORA-02275, ORA-01031) while still reporting anything unexpected. A system trigger (`AFTER CREATE ON DATABASE`) is the only mechanism that can see the creation of a user, because a user is not a row in a table of the schema.

**Tests.**

| Check | Expected |
|---|---|
| The clean-up block runs on a schema that already has the objects | no error; the count of dropped objects is printed |
| `DEMO_TEMP_USER` is created | a row for it appears in `DBUSERCREATIONLOG` with `CREATED_BY` = the current user and the timestamp |
| `DEMO_TEMP_USER` is dropped | the row stays in the log; the user is gone |
| `USER_TAB_PRIVS_MADE` for `USER1` and `USER2` | the object grants made in the schema setup |

### Feature 2 — Registration eligibility

**Idea.** A course may declare a prerequisite. A student must not be able to enrol in that course until they have passed the prerequisite. The rule has to hold for every insert, including inserts that add several rows at once.

**What it does.** The trigger `TRG_VALIDATE_PREREQUISITE` fires on insert into `REGISTER`. For each new row it reads the course's `PREREQUISITE_COURSE_ID`; when it is null the enrolment is accepted. When it is not null, the trigger counts the student's passed results in the prerequisite course, and raises `ORA-20001` when that count is zero. The message names the student, the prerequisite course and the course being taken.

**Tool used and why.** A **compound trigger**, not a row-level trigger. A row-level trigger would check one row at a time and would also read `REGISTER` while `REGISTER` is being inserted into. A compound trigger splits the work: an `AFTER EACH ROW` section collects the new rows into a collection, and an `AFTER STATEMENT` section validates the collected set once, after the insert has finished. That makes multi-row inserts correct as a set, avoids the mutating-table problem, and keeps the error message tied to the row that broke the rule. `RAISE_APPLICATION_ERROR` with a number in the `-20000` range is used so the caller can catch the rule violation specifically.

**Tests.** The three cases are run inside savepoints and rolled back, so the sample data is left as it was.

| # | Case | Expected |
|---|---|---|
| 1 | Student 3 enrols in course 201, whose prerequisite is 101. Student 3 failed 101 (score 45). | `ORA-20001`, the insert is refused, `PASS` printed |
| 2 | Student 2 enrols in course 201. Student 2 passed 101 (score 92). | the insert succeeds, `PASS` printed, then rolled back |
| 3 | Student 5 enrols in course 102, which has no prerequisite. | the insert succeeds, `PASS` printed, then rolled back |

### Feature 3 — Grade calculation

**Idea.** The letter grade must follow from the score by one rule, applied in one place, so a grade can never disagree with its score.

**What it does.** The function `CALCULATE_GRADE` takes an `EXAMRESULTS.ID`, reads the score, maps it to a letter (90 and above `A`, 80 `B`, 70 `C`, 60 `D`, below 60 `F`), derives `Pass` or `Fail` from the letter, writes both back to the row, and returns the letter. It raises `ORA-20010` when the score is null, `ORA-20011` when it is outside 0–100, and `ORA-20012` when the result ID does not exist.

**Tool used and why.** A **stored function** rather than a trigger or a procedure, because the rule has to be callable from several places: the grade update of feature 8 calls it per row, and the integrity test of feature 10 calls it after a score change. A function can be called from a `SELECT` or from PL/SQL and can return the grade, which a procedure cannot. The parameters and variables are declared with `%TYPE`, so a later change to a column's type does not break the code.

**Tests.** Run against result 5001, whose original score is 88 (`B`), and the original row is restored at the end.

| Check | Expected |
|---|---|
| score set to 95, then recalculated | grade `A`, status `Pass` |
| score set to 58, then recalculated | grade `F`, status `Fail` |
| score set to 70, then recalculated | grade `C`, status `Pass` |
| original score restored | grade `B` again |
| score set to 120 | refused by the `CK_RESULTS_SCORE` check constraint |
| `CALCULATE_GRADE(999999)` | `ORA-20012`, no such result |

### Feature 4 — Automated warnings

**Idea.** A student failing two or more courses should be warned automatically, and running the process twice must not warn them twice.

**What it does.** The procedure `ISSUE_FAILURE_WARNINGS` finds every student with at least two distinct failed courses, and for each one writes a row into `WARNINGS` whose reason starts with `FAIL_IN_TWO_OR_MORE_COURSES` and carries the number of failed courses and the list of course IDs. Before inserting, it counts the warnings of that student with the same prefix; if one exists, the student is reported as already warned instead of being warned again. It commits at the end.

**Tool used and why.** A **stored procedure with an explicit cursor**, because this is a batch job with a decision per row. The aggregation is done in SQL (`GROUP BY ... HAVING COUNT(DISTINCT COURSE_ID) >= 2`) so the database filters and groups instead of the PL/SQL looping over every result, and `LISTAGG` builds the course list in one pass. The idempotency check is a prefix match on `WARNING_REASON` rather than a second table, which keeps the schema small; the prefix acts as the warning's type. The procedure is called twice in the script precisely to show that the second call adds nothing.

**Tests.** On the sample data, students 3 and 6 each fail two courses, and no other student fails more than one.

| Check | Expected |
|---|---|
| first call | two warnings added, one for student 3 and one for student 6, both printed as added |
| second call | both students reported as already warned; nothing added |
| `WARNINGS` join `STUDENTS` | the three seeded warnings for student 4 plus the two new rows |

### Feature 5 — Audit trail

**Idea.** Every enrolment and every removal of an enrolment must leave a record of what changed, who changed it and when, without the application having to remember to write it.

**What it does.** Two row-level triggers on `REGISTER` write into `AUDITTRAIL`. `TRG_AUDIT_REGISTER_INS` fires before each insert and stores the new row image as text (`ID=... | STUDENT_ID=... | COURSE_ID=...`) with operation `INSERT`. `TRG_AUDIT_REGISTER_DEL` fires before each delete and stores the old row image with operation `DELETE`. Both use `SYSTIMESTAMP`.

**Tool used and why.** **Row-level triggers**, because an audit record must correspond to a single row and must be written whichever statement or application caused the change. `BEFORE` rather than `AFTER` so the log is written even if a later constraint on the same row fails, and so the operation cannot be skipped. The old and new images are stored as delimited text rather than as copies of the row, because `AUDITTRAIL` serves more than one table and must not depend on their column lists.

**Tests.**

| Check | Expected |
|---|---|
| insert an enrolment for student 5 in course 103, commit | one `INSERT` row in `AUDITTRAIL` with the new image |
| delete that enrolment, commit | one `DELETE` row in `AUDITTRAIL` with the old image |
| `SELECT` from `AUDITTRAIL` | the two rows, in ID order, with their timestamps |

### Feature 6 — Course performance report

**Idea.** A course coordinator needs one view of how a course is doing: every student with their score, grade and status, and the pass rate at the bottom.

**What it does.** The procedure `REPORT_COURSE_PERFORMANCE` takes a course ID and prints a formatted report: a header with the course name and ID, one line per enrolled student with the student ID, name, score, grade and status, then a footer with the number of students, the pass, fail and no-result counts, and the pass rate as a percentage. A course with no enrolments is reported as such, and an unknown course ID is caught and reported instead of raising an unhandled error.

**Tool used and why.** A **stored procedure with a cursor `FOR` loop and a `LEFT JOIN`**, because the report must include students who are enrolled but have no result yet; an inner join would silently drop them, and the "no result" count would always be zero. `RPAD` is used to keep the columns aligned in the Script Output pane, and the aggregation is done in PL/SQL counters as the cursor is read, so the report is produced in one pass over the rows.

**Tests.** Run for course 101, course 103 and course 999.

| Check | Expected |
|---|---|
| course 101 | 6 students: 4 pass, 2 fail, 0 without a result, pass rate 66.7% |
| course 103 | 3 students: 2 pass, 1 fail, pass rate 66.7% |
| course 999 | a message that the course does not exist, no unhandled exception |

### Feature 7 — Exam schedule

**Idea.** For any course, list its exams in date order, and say clearly when a course has no exams scheduled.

**What it does.** The procedure `PRINT_EXAM_SCHEDULE` prints the course name and ID, then one line per exam with the date in `YYYY-MM-DD` form and the exam type. It prints a message when the course exists but has no exams, and a different message when the course itself does not exist. The script then calls it for courses 101, 102, 103 and for 999, which does not exist.

**Tool used and why.** A **stored procedure with an explicit `ORDER BY` in the cursor and a boolean flag**, because the two "nothing to show" cases — a course with no exams and a course that does not exist — need different messages, and `NO_DATA_FOUND` only catches the second one. The flag distinguishes them without a second query.

**Tests.**

| Check | Expected |
|---|---|
| course 101 | two exams: 2026-11-10 Midterm, 2026-12-28 Final |
| course 102 | one exam: 2026-12-30 Final |
| course 103 | the course exists, the message says it has no exams |
| course 999 | the message says the course does not exist |

### Feature 8 — Multi-row grade update

**Idea.** When several results are corrected at once, either all of the corrections take effect or none of them does. A half-applied batch would leave the students' records inconsistent.

**What it does.** The script has two anonymous blocks. The first updates two results (registrations 2 and 7) to new scores, recalculates each grade through `CALCULATE_GRADE`, and commits. The second block updates registrations 1 and 999: registration 1 succeeds, registration 999 does not exist, the `SELECT ... INTO` raises `NO_DATA_FOUND`, and the exception handler rolls back to the savepoint, so the change to registration 1 is undone. The final query shows registration 1 unchanged at its original score and registrations 2 and 7 carrying their new grades.

**Tool used and why.** An **anonymous block with an explicit `SAVEPOINT` and a `ROLLBACK TO SAVEPOINT` handler**, because this is a transaction-control demonstration rather than a reusable routine. A savepoint lets the block undo its own work without undoing anything the session did before it, which a full `ROLLBACK` would. The two IDs are held in associative arrays (`TYPE t_num IS TABLE OF NUMBER`) so the loop reads as a batch of pairs, and each row is recalculated through the feature 3 function instead of duplicating the grade rule.

**Tests.**

| Check | Expected |
|---|---|
| first block | registrations 2 and 7 updated to 85 and 95, grades `B` and `A`, committed |
| second block | the block fails on registration 999 and rolls back to the savepoint |
| final query | registration 1 keeps score 88 and grade `B`; registration 2 has 85 `B`; registration 7 has 95 `A` |

### Feature 9 — Suspension

**Idea.** A student who has collected three warnings loses their active standing. The change must be recorded, and running the process again must not repeat it.

**What it does.** The procedure `SUSPEND_WARNED_STUDENTS` finds every student with three or more warnings, and for each one: if the student is already `Suspended` it reports that and does nothing, otherwise it sets `ACADEMIC_STATUS` to `Suspended`, writes an `UPDATE` row into `AUDITTRAIL` with the old and new status, and counts the change. It prints the number of students suspended and commits.

**Tool used and why.** A **stored procedure with an aggregate cursor** (`GROUP BY ... HAVING COUNT(W.ID) >= 3`), because the condition is about a count of related rows, which is a `HAVING` clause rather than a loop. The `UPDATE` is written as a status change, not a delete, so the student's history stays intact, and the audit row is inserted by the procedure itself because no trigger covers `STUDENTS`; keeping it in the procedure makes the write explicit next to the change it records.

**Tests.** Student 4 carries the three seeded warnings; students 3 and 6 have one warning each at this point.

| Check | Expected |
|---|---|
| first call | student 4 becomes `Suspended`, one `UPDATE` row is written to `AUDITTRAIL`, one student reported as suspended |
| second call | student 4 is reported as already suspended, nothing changed |
| `STUDENTS` and `AUDITTRAIL` | student 4 `Suspended`, the other students still `Active`, one `Students` `UPDATE` row in the trail |

### Feature 10 — GPA and grade integrity

**Idea.** Two requirements in one feature. A student's GPA must be computed from their grades weighted by credit hours. And a grade must not be changeable by anyone outside an authorized list, because a grade is the one value in the system that people have a reason to falsify.

**What it does.** The function `GET_STUDENT_GPA` maps each letter grade to its 4.0-scale value (`A` 4, `B` 3, `C` 2, `D` 1, `F` 0), multiplies by the course credit hours, sums, divides by the sum of credit hours, and rounds to two decimals; it returns 0 when the student has no graded enrolment. The function `IS_GRADE_AUTHORIZED` answers whether a database user name appears in `AUTHORIZED_USERS`. The trigger `TRG_GRADE_AUTH` fires `BEFORE UPDATE OF GRADE ON EXAMRESULTS` and raises `ORA-20050` when `IS_GRADE_AUTHORIZED(USER)` is false.

**Tool used and why.** The GPA is a **stored function** because it is a value, not an action: it has to be callable from a `SELECT` over all students, which the script does. The weighting is done in SQL with `SUM(CASE ... END * CREDIT_HOURS)` so the database computes it in one pass rather than the client. The authorization is split into a **function** and a **trigger** on purpose: the function is the policy, the trigger is where the policy is enforced, and keeping them apart means the policy can be tested on its own and reused. The trigger is declared `UPDATE OF GRADE` rather than `UPDATE`, so a correction that touches only `EXAM_SCORE` is not affected, while anything that writes `GRADE` — including `CALCULATE_GRADE` — is checked.

**Tests.** The schema owner must be listed in `AUTHORIZED_USERS` for the first check to pass; the setup inserts `MANAGER` for that reason.

| Check | Expected |
|---|---|
| GPA of every student | student 1 = 1.20, student 2 = 3.57, student 3 = 0.00, student 4 = 3.00, student 5 = 1.00, student 6 = 0.00 |
| update `GRADE` as the schema owner, who is authorized | the update succeeds, `PASS` printed, then rolled back |
| delete every row of `AUTHORIZED_USERS`, then update `GRADE` | `ORA-20050`, refused, `PASS` printed, rolled back |
| `AUTHORIZED_USERS` after the rollback | the rows are back |
| score-only update recalculated through `CALCULATE_GRADE` | grades follow the score: 77 gives `C`, 72 gives `C` |

### Feature 11 — Bonus: a session waiting on a lock

**Idea.** Show the classic blocking situation in Oracle: one session holds a lock on a table, a second session needs the same table and waits until the first commits or rolls back.

**What it does.** The script prints the two steps of the demonstration rather than running them, because a single session cannot block itself. Session 1, connected as `USER1`, takes `LOCK TABLE manager.STUDENTS IN EXCLUSIVE MODE` and updates a student row. Session 2, connected as `USER2`, inserts into `manager.REGISTER`; that insert also fires the feature 5 audit trigger, which writes to `AUDITTRAIL`, and it waits. Committing in session 1 releases session 2. While session 2 waits, feature 12 can be run in a third session to see the block.

**Tool used and why.** **Two real sessions and an explicit `LOCK TABLE ... IN EXCLUSIVE MODE`**, because the point of the feature is the behaviour of the database under concurrency, which no single session can demonstrate. `EXCLUSIVE` is the strongest table lock, so the second session is guaranteed to wait rather than to be allowed through. The two demo users come from feature 1, which is why the feature needs them: the wait is between two different users, not between two transactions of the same user.

### Feature 12 — Bonus: session diagnostics

**Idea.** When a session is waiting, the database already knows why. This feature reads that knowledge out of the data dictionary instead of guessing.

**What it does.** Four queries and one PL/SQL block against the dynamic performance views:

1. `V$SESSION` filtered to `USER1`, `USER2` and `EXAM_MANAGER`: SID, serial number, user, status, current event, seconds in wait, blocking session.
2. `V$SESSION` joined to itself on `BLOCKING_SESSION`: each waiting session next to its blocker, with both SIDs and serial numbers.
3. `V$SESSION` walked with `CONNECT BY PRIOR S.SID = S.BLOCKING_SESSION` and `START WITH S.BLOCKING_SESSION IS NULL`, which prints the blocking chain as an indented tree.
4. `V$LOCK` joined to `V$SESSION` filtered to `TM` and `TX` locks, with the lock mode, the requested mode and whether the lock is blocking someone.
5. A PL/SQL block that counts waiting sessions and distinct blockers and reports the result.

**Tool used and why.** **The `V$` dynamic performance views**, because they are the only place the live state of sessions and locks exists; nothing in the application schema records it. The self-join answers "who blocks whom" for one level, and the hierarchical `CONNECT BY` answers it for a chain of any length, which is what a real blocking queue looks like. `V$LOCK` is read as well because a session can wait on a lock that `V$SESSION.BLOCKING_SESSION` does not name, and because `LMODE` and `REQUEST` distinguish a holder from a waiter. The session list is filtered by user name so the output stays readable on a shared database.

**Tests.** Run while feature 11's session 2 is waiting.

| Check | Expected |
|---|---|
| first query | `USER2` appears in the list with `SECONDS_IN_WAIT` above zero |
| second query | one row: `USER2` waiting on `USER1`, with both SIDs and serial numbers |
| third query | the tree shows `USER1` at level 1 and `USER2` at level 2 under it |
| fourth query | a `TM` lock held by `USER1` with `BLOCK` = 1, and the request from `USER2` |
| PL/SQL block | the waiter and blocker counts are reported, and the block tells you to commit session 1 if nothing is waiting |

---

## 5. Test evidence

Each feature script ends with its own tests and prints one line per check, `PASS` or `FAIL`. The table below is the map of those checks: what each one exercises and what has to happen for it to pass.

| Feature | What the tests exercise | Passing looks like |
|---|---|---|
| 1 | re-runnable clean-up, system trigger on user creation, conditional create-or-alter, object grants | the log holds a row for the temporary user after it is dropped; `USER_TAB_PRIVS_MADE` lists the grants |
| 2 | the prerequisite rule for a student who failed the prerequisite, a student who passed it, and a course with no prerequisite | one `ORA-20001` refusal and two accepted inserts, each printed `PASS` |
| 3 | grade boundaries 95, 58 and 70, the restore, an out-of-range score, an unknown result ID | `A`/`Pass`, `F`/`Fail`, `C`/`Pass`, `B`, a check-constraint error, `ORA-20012` |
| 4 | a first run that adds warnings and a second run that adds none | two added, then two reported as already warned |
| 5 | an insert and a delete on `REGISTER`, each committed | one `INSERT` and one `DELETE` row in `AUDITTRAIL` |
| 6 | a course with results, a course with results, and a course that does not exist | two reports with 66.7% pass rate, then a "no such course" message |
| 7 | a course with two exams, one exam, no exams, and a missing course | three different outputs, no unhandled exception |
| 8 | a batch that commits, and a batch that fails halfway | the first is applied, the second is fully rolled back |
| 9 | a first run that suspends, a second run that does nothing | one suspension and one audit row, then "already suspended" |
| 10 | the GPA of all six students, an authorized grade change, an unauthorized one | the six GPA values, then one accepted and one `ORA-20050` |
| 11 | two sessions contending for the same table | session 2 waits until session 1 commits |
| 12 | the live session and lock state during that wait | the waiter and its blocker are both named, and the blocking tree is printed |

The scripts were run on Oracle against the schema `manager`, in the order given in the next section, with the sample data exactly as loaded.

## 6. How to run it

1. Connect as `SYSTEM` and grant the object-creation privileges and `SELECT_CATALOG_ROLE` to the schema `manager`.
2. Run the scripts in this order: `01_schema_setup.sql`, then `00_feature01_users_and_privileges.sql`, then `02` through `12` in numeric order.
3. Insert `MANAGER` into `AUTHORIZED_USERS` before feature 10, so the schema owner is allowed to change a grade.
4. In SQL Developer, open each file and press `Ctrl+A` then `F5` — Run Script, not Run Statement, so the whole file runs as one script.
5. Replace the `<change-me>` placeholders in feature 1 with your own account passwords before running it.

Two details are worth knowing before the first run:

- The schema script grants privileges to `USER1` and `USER2`, but those users are created by feature 1. On a brand-new schema those `GRANT` statements raise `ORA-01917` (user does not exist) while the rest of the script succeeds. Run `01_schema_setup.sql` again after feature 1, or simply ignore the two errors on the first pass; the grants are what let `USER1` and `USER2` take part in the locking demo of feature 11.
- Feature 10's trigger blocks a grade change from any user not listed in `AUTHORIZED_USERS`. If the first check of feature 10 reports `FAIL`, it means the schema owner has not been inserted into that table yet.

## 7. Limitations and notes

- The tests depend on the sample data. Rows are referenced by fixed IDs (student 3, course 201, result 5001), so the tests must run on the seeded data, not on a database that has been used for something else.
- Feature 4's idempotency depends on the `FAIL_IN_TWO_OR_MORE_COURSES` prefix in `WARNING_REASON`. That is a convention, not a constraint; a hand-written warning with the same prefix would be treated as an automatic one.
- Feature 5 audits `REGISTER` only. `EXAMRESULTS` changes are covered by the authorization trigger of feature 10 but are not written to `AUDITTRAIL`; auditing the grade table as well would be the next step for a production version.
- Feature 10 reads the authorizing list from a table in the schema, which is convenient for a course project but is not a security boundary by itself: anyone who can write to `AUTHORIZED_USERS` can authorize themselves. In a real deployment the check would use database roles and `SYS_CONTEXT`, and the table would be protected by a separate privilege.
- Feature 11 is a demonstration to be run by hand in two sessions; it is not automated, because the block it shows only exists while a transaction is open.
- Feature 12 needs `SELECT` on `V_$SESSION` and `V_$LOCK`, which feature 1 grants. On a locked-down database that grant may have to be made by the DBA.

## 8. Team

| # | Member | Student ID |
|---|---|---|
| 1 | محمد عصام صادق | 931260080 |
| 2 | محمد حسين جمعه | 931260079 |
| 3 | عبدالله حماده ثابت | 931240206 |
| 4 | عبدالعزيز احمد عزيز | 931240204 |
| 5 | بسنت صالح عبدالسيد | 931240084 |
| 6 | مريم محمد محمود | 931260051 |
| 7 | عمر خالد احمد | 931240228 |

# Ուսում

Приложение только для Windows. На компьютере нужен Flutter:
https://docs.flutter.dev/get-started/install

Первый запуск скачивает пакеты, поэтому нужен интернет.

Запуск: дважды щёлкните `run.bat`. Откроется окно программы.

Visual Studio не нужна. `run.bat` сам собирает окно.

## Admin panel (editing learning materials)

The admin panel opens **only** when the login page receives the built-in admin credentials:

| Field    | Value               |
| -------- | ------------------- |
| Username | `Admin_Panel_Access` |
| Password | `Admin_Panel_123`    |

(Both are case-sensitive.) Logging in with them opens the **«Ադմինի վահանակ»** directly.
Every other account, including the first one registered, is an ordinary student account with
no access to the panel. The username `Admin_Panel_Access` is reserved and can't be registered.
The admin session is never remembered, so the credentials are required on every launch.

To change the credentials edit `adminUsername` / `adminPassword` at the top of
`lib/learn/learn_controller.dart`. They are compiled into the app, so treat them as a
convenience gate for a local app, not as protection against someone who can read the binary.

In the panel you can:

- add / edit / delete **subjects** (name, group, colour) and **topics** (title, explanation),
- reorder topics (they unlock top to bottom),
- add / edit / delete **questions** of every type (choice, true/false, fill-in, numeric,
  ordering, matching, code, open),
- create student accounts and close student login (**Users** icon in the panel),
- open a student's page (tap the student in the list): GPA, subjects, progress, done and
  unfinished homework, profile picture, reset the password (passwords are stored only as
  salted hashes and are never shown) and block / unblock that one account,
- restore the built-in content (menu in the panel),
- log out (door icon).

Edits are stored in the SQL database (see below). The built-in catalog from
`lib/learn/learn_catalog.dart` and `lib/learn/question_bank.dart` is loaded into the same
tables on first start; until the first admin edit it is refreshed from the built-in catalog
on every launch, after the first edit the database is the source of truth.

## Data storage (SQL database)

Everything the app knows is stored on each PC in one SQLite database:

    %LOCALAPPDATA%\Usoum\usoum.db

| Area | Tables |
| --- | --- |
| Study planner | `study_subjects`, `study_lessons`, `study_notes`, `study_resources`, `study_homework`, `study_exams`, `study_grades` |
| Accounts | `accounts` (+ current user / admin-only flag in `meta`) |
| Learning content | `learn_subjects`, `learn_topics`, `learn_questions` |
| Student progress | `profiles`, `profile_subjects`, `profile_topic_stats`, `profile_mistakes`, `profile_sessions`, `profile_achievements`, `profile_activity_days` |

- The schema is plain SQL in `assets/sql/001_schema.sql`. A schema change is a new numbered
  file in that folder added to `AssetSqlScripts.migrationPaths`; `AppDatabase` runs the files
  in order until `PRAGMA user_version` matches and makes a `usoum.db.bak-v<n>` copy first.
  `002_students.sql` adds profile pictures, per-account blocking and gives every study
  planner subject an owner, so each student has their own planner (planner data from older
  versions is assigned to the remembered account, otherwise to the oldest one).
- Profile pictures (JPG / PNG / WebP, up to 5 MB, checked by content and downscaled to
  512 px) are stored as files in `%LOCALAPPDATA%\Usoum\avatars`; the database keeps only the
  file name.
- Every change in the UI is written immediately with its own parameterised statement inside a
  transaction (`lib/data/db/*_dao.dart`). Foreign keys with `ON DELETE CASCADE`, `STRICT`
  tables and `CHECK` constraints keep the data consistent; WAL mode with `synchronous=FULL`
  keeps the file safe across crashes and power loss.
- On open the file is checked with `PRAGMA quick_check`; a damaged file is moved aside as
  `usoum.db.corrupt-<time>` (never deleted) and a fresh database is created.
- The SQLite engine is bundled by the `sqlite3` package (`sqlite3.dll` next to the exe),
  nothing has to be installed on the PC.
- First launch imports the old JSON files (`studymate.v3.json`, `learn.accounts.json`,
  `learn.content.json`, `learn.profile.*.json`) from the same folder once; they are left in
  place and no longer used.

### Closing student login

The **«Սովորողների մուտքը փակ է»** switch on the Users page blocks student login and
self-registration (only the admin credentials work then). It is off by default. On an
existing install the saved value is kept, so if it was on before, turn it off there to let
students log in again.

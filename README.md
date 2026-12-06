# Bash DBMS

A small database management system written entirely in **Bash** and standard Linux commands. Databases are folders, tables are plain text files, and everything is driven by interactive menus. You can use it from the terminal (CLI) or through a window-based interface built with **Zenity** (GUI).

It was built as a course project: a menu-driven DBMS that stores data on disk, checks data types and primary keys, and follows MySQL-style naming rules.

## Features

- **Databases:** create, list, connect to, and drop.
- **Tables:** create (with column types and an optional primary key), list, drop, and truncate.
- **Records:** insert (all columns or specific columns), select (all or chosen columns, with an optional `WHERE` filter), update, and delete.
- **Validation everywhere:** names, data types, and primary keys are checked before anything is written to disk.
- **Two interfaces:** a terminal menu and a Zenity GUI, both on the same storage format.
- **Safe by default:** destructive actions (drop, truncate, delete) ask for confirmation, and `Ctrl+D` cancels any prompt.

## Requirements

| Requirement | Needed for |
|---|---|
| Linux with Bash 4 or newer | everything |
| `zenity` | the GUI only (the CLI works without it) |

Install Zenity on Debian or Ubuntu with:

```bash
sudo apt install zenity
```

## Getting started

```bash
git clone https://github.com/shima-g-m-m/bash-dbms-project.git
cd bash-dbms-project
chmod +x dbms.sh
./dbms.sh
```

The program first asks for a mode:

```
===== Choose Mode =====
1. CLI
2. GUI
```

If Zenity is not installed, choosing the GUI prints an error and lets you pick the CLI instead. Data is stored in a `DBs/` folder that is created next to `dbms.sh` the first time you run it.

## Using the CLI

**Main menu**

```
1) Create Database
2) List Databases
3) Connect To Database
4) Drop Database
5) Exit
```

**Database menu** (after connecting to a database)

```
1) Create Table
2) List Tables
3) Drop Table
4) Insert Into Table
5) Select From Table
6) Update Table
7) Delete From Table
8) Truncate Table
0) Back to Main Menu
```

### Creating a table

You are asked for the table name, the number of columns, and a name and type for each column. The supported types are:

| Type | Accepts |
|---|---|
| `int` | whole numbers from -2147483648 to 2147483647, with no leading zeros |
| `varchar(N)` | text of up to `N` characters, where `N` is from 1 to 255 |

Finally you can choose one column as the **primary key**, or press Enter to skip it.

### Inserting rows

Choose **Insert All** to enter a value for every column, or **Insert Specific** to fill only the columns you pick. The primary key cannot be `NULL`, and a duplicate primary key is rejected.

**`NULL` versus the text "null".** Typing `NULL` (in any letter case) means "no value": it is stored as `\N` in a column that is not the primary key. To store the actual word null in a `varchar` column, put it in double quotes:

| You type | What is stored |
|---|---|
| `NULL` or `null` | `\N` (no value) |
| `"null"` (with the quotes) | the word `null` |

The surrounding double quotes are removed before the value is saved, so `"null"` ends up as the text `null`, which is different from "no value".

### Selecting rows

1. Choose the table.
2. Choose **all columns** or pick specific ones.
3. Optionally add a `WHERE` condition: choose a column, then an operator, then a value. The operators offered depend on the column type:

| Column type | Operators |
|---|---|
| `int` | `=`, `!=`, `<>`, `>`, `>=`, `<`, `<=`, `IS NULL`, `IS NOT NULL` |
| `varchar(N)` | `=`, `!=`, `<>`, `IS NULL`, `IS NOT NULL` |

`varchar` columns have no `<`, `>`, `<=`, or `>=` operators.

The result is printed as an aligned table with the number of rows returned.

### Updating and deleting

- **Update** finds the rows that match a column value, lets you choose which column to change, validates the new value against the column type and primary key, and offers to repeat.
- **Delete** removes all rows or only the rows matching a column value. It shows the rows first and asks for confirmation.
- **Truncate** removes every row but keeps the table structure.

## Using the GUI

Choose `2` at the first prompt. The GUI offers the same operations in Zenity dialogs: list, create, connect, and drop databases from the main window, and then manage tables and records for the connected database. Closing a dialog or pressing **Cancel** goes back one step.

## Naming and data rules

**Names** (databases, tables, and columns) must:

- start with a letter,
- contain only letters, digits, and underscores,
- be at most 30 characters long,
- not be a MySQL reserved word, in any letter case (the list is in `validators/reserved_words.sh`).

A database, table, or column cannot be created with a reserved name such as `select`, `table`, or `order`. The program prints `Error: '<name>' is a reserved word.` and asks for another name.

Other rules:

- Database names are compared **without regard to letter case**, so `Shop` and `shop` cannot both exist.
- Table and column names are stored in **lowercase**, and duplicate column names are rejected in any letter case.
- Values cannot contain the `|` character (it separates fields in the data files), or tabs and line breaks.
- A table has at most one primary key, which cannot be `NULL` or duplicated.
- An empty input is rejected; type `NULL` to store no value, or `"null"` (in double quotes) to store the word null in a `varchar` column.

## How data is stored

```
DBs/
└── <database>/
    ├── <table>.meta
    └── <table>.data
```

`<table>.meta` has one line per column: the column name, its type, and whether it is the primary key.

```
id:int:pk=true
name:varchar(30):pk=false
age:int:pk=false
```

`<table>.data` has one row per line, with fields separated by `|`. A missing value (`NULL`) is stored as `\N`.

```
1|Ahmed|21
2|Mona|\N
```

The `DBs/` folder is listed in `.gitignore`, so your data is never committed.

## Project structure

```
bash-dbms-project/
├── dbms.sh                 # entry point: loads every file, mode and main menu
├── lib/
│   ├── db.sh               # create, list, connect to, drop databases
│   ├── table.sh            # table menu and shared table helpers
│   ├── table_manage.sh     # create, list, drop, truncate tables
│   ├── insert.sh           # insert records
│   ├── select.sh           # select records
│   ├── update.sh           # update records
│   └── delete.sh           # delete records
├── validators/
│   ├── validate.sh         # name, int, varchar and datatype checks
│   └── reserved_words.sh   # MySQL reserved words
├── gui/
│   ├── gui.sh              # GUI main window
│   ├── common.sh           # shared Zenity helpers (dialogs, inputs, tables)
│   ├── database_gui.sh     # database dialogs
│   ├── table_gui.sh        # table dialogs
│   └── record_gui.sh       # insert, select, update and delete dialogs
└── tests/
    ├── test_names.sh       # automatic tests for name validation
    └── TESTCASES.md        # manual test cases for the menus
```

## Testing

Run the automatic name-validation tests:

```bash
bash tests/test_names.sh
```

It prints a `FAIL` line for every name that behaves differently from what is expected. The manual test cases for databases and tables (what to type and what should happen) are listed in [`tests/TESTCASES.md`](tests/TESTCASES.md).

## Working on the project

The repository is developed by a team, using these rules:

- `main` always holds working code. Nobody commits to it directly.
- Each feature is built on its own branch (`feature/name`) and merged through a pull request.
- The author of a pull request never merges it. Another team member reviews and merges it.
- Before starting new work, run `git switch main` and `git pull`.

To see who contributed what, open the **Contributors** page of the repository on GitHub.

## Current limitations

- Only two column types are supported: `int` and `varchar(N)`.
- A table has at most one primary key column, and it must be a single column.
- `SELECT` works on one table at a time and supports one `WHERE` condition. There is no `JOIN`, `GROUP BY`, or `ORDER BY` yet.
- There is no SQL input; every operation goes through menus.

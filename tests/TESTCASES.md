# Test Cases

## Name Validation (`valid_name`)
| Input | Expected Result | Notes |
| --- | --- | --- |
| `users`, `user_1`, `_priv` | Valid (pass) | Letters, numbers, underscores |
| `""` | Invalid (fail) | Empty string |
| `123`, `0` | Invalid (fail) | Starts with a digit |
| `bad name`, `bad-name` | Invalid (fail) | Spaces or hyphens |
| `select`, `SELECT`, `table` | Invalid (fail) | Reserved keywords |

## Database Operations (`lib/db.sh`)
| Function | Input / Action | Expected Result |
| --- | --- | --- |
| `create_database` | Invalid name or existing name | Prints error/message and asks again instead of exiting |
| `create_database` | Valid unused name | Creates database folder and prints confirmation |
| `create_database` | `Ctrl+D` (EOF) | Cancels cleanly without hanging |
| `connect_database` | No databases exist | Tells user no databases exist and returns to menu |
| `connect_database` | Existing database name | Opens the table menu for that database |
| `drop_database` | `y` or `yes` | Deletes the database folder |
| `drop_database` | `n` or anything else | Cancels deletion and keeps the database |

## Table Menu (`lib/table.sh`)
| Input / Action | Expected Result |
| --- | --- |
| Missing/invalid database name | Shows error and does not open menu |
| Option `1`–`7` when feature isn't ready yet | Prints `[TODO] ... not implemented yet.` without crashing |
| Invalid choice (like `99` or `abc`) | Prints `Invalid choice.` and shows the menu again |
| Option `0` | Exits the table menu back to the main menu |

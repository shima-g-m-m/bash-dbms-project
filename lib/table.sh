#!/bin/bash

table_menu() {
    local db_name="$1"
    local db_path="$DB_ROOT/$db_name"

    if [[ -z "$db_name" || ! -d "$db_path" ]]; then
        echo "Error: invalid or missing database ."
        return 1
    fi

    CURRENT_DB="$db_name"
    CURRENT_DB_PATH="$db_path"

    while true; do
        echo
        echo "------ Database: $CURRENT_DB ------"
        echo "1) Create Table"
        echo "2) List Tables"
        echo "3) Drop Table"
        echo "4) Insert Into Table"
        echo "5) Select From Table"
        echo "6) Update Table"
        echo "7) Delete From Table"
        echo "0) Back to Main Menu"
        IFS= read -r -p "Choose: " choice || { echo; break; }

        case "$choice" in
            1)
                if declare -F create_table >/dev/null 2>&1; then
                    create_table "$CURRENT_DB_PATH"
                else
                    echo "[TODO] create_table not implemented yet."
                fi
                ;;
            2)
                if declare -F list_tables >/dev/null 2>&1; then
                    list_tables "$CURRENT_DB_PATH"
                else
                    echo "[TODO] list_tables not implemented yet."
                fi
                ;;
            3)
                if declare -F drop_table >/dev/null 2>&1; then
                    drop_table "$CURRENT_DB_PATH"
                else
                    echo "[TODO] drop_table not implemented yet."
                fi
                ;;
            4)
                if declare -F insert_into_table >/dev/null 2>&1; then
                    insert_into_table "$CURRENT_DB_PATH"
                else
                    echo "[TODO] insert_into_table not implemented yet."
                fi
                ;;
            5)
                if declare -F select_from_table >/dev/null 2>&1; then
                    select_from_table "$CURRENT_DB_PATH"
                else
                    echo "[TODO] select_from_table not implemented yet."
                fi
                ;;
            6)
                if declare -F update_table >/dev/null 2>&1; then
                    update_table "$CURRENT_DB_PATH"
                else
                    echo "[TODO] update_table not implemented yet."
                fi
                ;;
            7)
                if declare -F delete_from_table >/dev/null 2>&1; then
                    delete_from_table "$CURRENT_DB_PATH"
                else
                    echo "[TODO] delete_from_table not implemented yet."
                fi
                ;;
            0)
                break
                ;;
            *)
                echo "Invalid choice."
                ;;
        esac
    done

    unset CURRENT_DB CURRENT_DB_PATH
}

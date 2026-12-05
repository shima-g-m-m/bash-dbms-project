#!/bin/bash

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DB_ROOT="$SCRIPT_DIR/DBs"

mkdir -p "$DB_ROOT"

source "$SCRIPT_DIR/validators/validate.sh"
source "$SCRIPT_DIR/lib/db.sh"
source "$SCRIPT_DIR/lib/table_manage.sh"
source "$SCRIPT_DIR/lib/table.sh"
source "$SCRIPT_DIR/lib/insert.sh"
if [[ -f "$SCRIPT_DIR/lib/update.sh" ]]; then
    source "$SCRIPT_DIR/lib/update.sh"
fi
if [[ -f "$SCRIPT_DIR/lib/delete.sh" ]]; then
    source "$SCRIPT_DIR/lib/delete.sh"
fi
if [[ -f "$SCRIPT_DIR/lib/select.sh" ]]; then
    source "$SCRIPT_DIR/lib/select.sh"
fi
if [[ -f "$SCRIPT_DIR/gui/gui.sh" ]]; then
    source "$SCRIPT_DIR/gui/gui.sh"
fi

run_cli(){
while true; do
    echo
    echo "------ Main Menu ------"
    echo "1) Create Database"
    echo "2) List Databases"
    echo "3) Connect To Database"
    echo "4) Drop Database"
    echo "5) Exit"
    read -p "Choose: " choice || { echo; echo "Bye"; exit 0; }

    case "$choice" in
        1) create_database ;;
        2) list_databases ;;
        3) connect_database ;;
        4) drop_database ;;
        5) echo "Bye"; exit 0 ;;
        *) echo "Invalid choice, enter a number from 1 to 5." ;;
    esac
done
}

# choose between CLI and GUI
while true; do
    echo
    echo "===== Welcome to our BASH Databae Managment system !! ====="
    echo
    echo "===== Choose Mode ====="
    echo "1. CLI"
    echo "2. GUI"
    echo
    read -r -p "Enter your choice: " mode_choice || { echo; echo "Bye"; exit 0; }

    case "$mode_choice" in
        1)
            run_cli
            break
            ;;
        2)
            if ! command -v zenity > /dev/null 2>&1; then
                echo "Error: Zenity is not installed. Install it or choose CLI mode."
                continue
            fi
            if ! declare -F run_gui > /dev/null 2>&1; then
                echo "Error: GUI files not found (gui/gui.sh). Choose CLI mode."
                continue
            fi
            run_gui
            break
            ;;
        *)
            echo "Error: invalid choice, enter 1 or 2."
            ;;
    esac
done

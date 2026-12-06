#!/bin/bash

#-------gui.sh----------
#
# Zenity GUI for the Bash DBMS.
# Main Menu with persistent connected database state.

GUI_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if [ -f "$GUI_DIR/common.sh" ]; then
    source "$GUI_DIR/common.sh"
fi

if [ -f "$GUI_DIR/database_gui.sh" ]; then
    source "$GUI_DIR/database_gui.sh"
fi

if [ -f "$GUI_DIR/table_gui.sh" ]; then
    source "$GUI_DIR/table_gui.sh"
fi
if [ -f "$GUI_DIR/record_gui.sh" ]; then
    source "$GUI_DIR/record_gui.sh"
fi

run_gui() {
    local choice=""
    local status=0
    local connected_db=""
    local menu_text=""

    while true; do
        connected_db="${CURRENT_DB:-None}"
        menu_text=$'<span size="x-large" weight="bold">Database Management System</span>\n<small>MAIN MENU</small>\n\n<small>CONNECTED DATABASE: '"${connected_db}"$'</small>'

        choice=$(zenity --list \
            --title="Bash DBMS" \
            --width=380 \
            --height=350 \
            --text="$menu_text" \
            --column="No." \
            --column="Operation" \
            --print-column=1 \
            1 "List Databases" \
            2 "Create Database" \
            3 "Connect Database" \
            4 "Drop Database" \
            5 "Exit")

        status=$?

        if [ "$status" -eq 1 ]; then
            echo "GUI closed."
            return 0
        elif [ "$status" -ne 0 ]; then
            echo "Error: GUI stopped unexpectedly (Zenity status: $status)."
            return 1
        fi

        case "$choice" in
            1)
                gui_list_databases
                ;;
            2)
                gui_create_database
                ;;
            3)
                gui_connect_database
                ;;
            4)
                gui_drop_database
                ;;
            5)
                echo "Bye"
                return 0
                ;;
            *)
                gui_warning "Please select an operation."
                ;;
        esac
    done
}

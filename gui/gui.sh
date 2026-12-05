
#!/bin/bash

#-------gui.sh----------
#
# Zenity GUI for the Bash DBMS.
# For now only the main menu exists. The database operations show a
# temporary message and will be implemented in separate tasks.

# Shows the main menu until the user chooses Exit or closes the window.
run_gui() {
    local choice=""
    local status=0
    local menu_text=""

    menu_text=$'<span size="x-large" weight="bold">Database Management System</span>\n<small>MAIN MENU</small>\n\n<small>CONNECTED DATABASE: None</small>'

    while true; do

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
            3 "Drop Database" \
            4 "Connect Database" \
            5 "Exit")

        status=$?

        if [ "$status" -eq 1 ]; then
            echo "GUI closed."
            return 0
        elif [ "$status" -ne 0 ]; then
            echo "GUI error (Zenity status: $status)."
            return 1
        fi

        case "$choice" in
            1)
                zenity --info \
                    --title="Bash DBMS" \
                    --text="List Databases is not implemented yet."
                ;;
            2)
                zenity --info \
                    --title="Bash DBMS" \
                    --text="Create Database is not implemented yet."
                ;;
            3)
                zenity --info \
                    --title="Bash DBMS" \
                    --text="Drop Database is not implemented yet."
                ;;
            4)
                zenity --info \
                    --title="Bash DBMS" \
                    --text="Connect Database is not implemented yet."
                ;;
            5)
                echo "Bye"
                return 0
                ;;
            *)
                zenity --warning \
                    --title="Bash DBMS" \
                    --text="Please select an operation."
                ;;
        esac

    done
}


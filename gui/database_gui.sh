#!/bin/bash

#-------database_gui.sh----------
#
# Zenity GUI operations for databases:
# List, Create, Connect, and Drop.

gui_list_databases() {
    local db_list=""
    local entry=""

    if [ ! -d "$DB_ROOT" ] || [ -z "$(ls -A "$DB_ROOT")" ]; then
        gui_info "No databases found." "List Databases"
        return 0
    fi

    for entry in "$DB_ROOT"/*; do
        if [ -d "$entry" ]; then
            db_list="${db_list}$(basename "$entry")\n"
        fi
    done

    if [ -z "$db_list" ]; then
        gui_info "No databases found." "List Databases"
        return 0
    fi

    gui_info "Databases:\n\n${db_list}" "List Databases"
}

gui_create_database() {
    local db_name=""

    if [ ! -d "$DB_ROOT" ]; then
        mkdir -p "$DB_ROOT"
    fi

    while true; do
        if ! db_name=$(gui_input "Enter database name:" "Create Database"); then
            gui_info "Database creation cancelled." "Create Database"
            return 1
        fi

        if ! valid_name "$db_name" >/dev/null 2>&1; then
            gui_error "Invalid database name '$db_name'." "Create Database"
            continue
        fi

        db_name=$(to_lower "$db_name")

        if [ -d "$DB_ROOT/$db_name" ]; then
            gui_error "Database '$db_name' already exists." "Create Database"
            continue
        fi

        if mkdir "$DB_ROOT/$db_name"; then
            gui_info "Database '$db_name' created." "Create Database"
            return 0
        else
            gui_error "Failed to create database '$db_name'." "Create Database"
            return 1
        fi
    done
}

gui_connect_database() {
    local selected_db=""
    local real_db_name=""
    local entry=""
    local -a db_items=()

    if [ ! -d "$DB_ROOT" ] || [ -z "$(ls -A "$DB_ROOT")" ]; then
        gui_info "No databases found. Create one first." "Connect Database"
        return 1
    fi

    for entry in "$DB_ROOT"/*; do
        if [ -d "$entry" ]; then
            db_items+=("$(basename "$entry")")
        fi
    done

    if [ "${#db_items[@]}" -eq 0 ]; then
        gui_info "No databases found. Create one first." "Connect Database"
        return 1
    fi

    selected_db=$(zenity --list \
        --title="Connect Database" \
        --width=380 \
        --height=320 \
        --text="Select a database to connect:" \
        --column="Database Name" \
        "${db_items[@]}")

    if [ "$?" -ne 0 ] || [ -z "$selected_db" ]; then
        return 1
    fi

    real_db_name=$(_find_database_dir "$selected_db")
    if [ "$?" -ne 0 ] || [ -z "$real_db_name" ]; then
        gui_error "Database '$selected_db' does not exist." "Connect Database"
        return 1
    fi

    CURRENT_DB="$real_db_name"
    CURRENT_DB_PATH="$DB_ROOT/$real_db_name"
    gui_info "Connected to '$CURRENT_DB'." "Connect Database"
    gui_table_menu
    return 0
}

gui_drop_database() {
    local selected_db=""
    local real_db_name=""
    local entry=""
    local -a db_items=()

    if [ ! -d "$DB_ROOT" ] || [ -z "$(ls -A "$DB_ROOT")" ]; then
        gui_info "No databases found." "Drop Database"
        return 1
    fi

    for entry in "$DB_ROOT"/*; do
        if [ -d "$entry" ]; then
            db_items+=("$(basename "$entry")")
        fi
    done

    if [ "${#db_items[@]}" -eq 0 ]; then
        gui_info "No databases found." "Drop Database"
        return 1
    fi

    selected_db=$(zenity --list \
        --title="Drop Database" \
        --width=380 \
        --height=320 \
        --text="Select a database to drop:" \
        --column="Database Name" \
        "${db_items[@]}")

    if [ "$?" -ne 0 ] || [ -z "$selected_db" ]; then
        return 1
    fi

    real_db_name=$(_find_database_dir "$selected_db")
    if [ "$?" -ne 0 ] || [ -z "$real_db_name" ]; then
        gui_error "Database '$selected_db' does not exist." "Drop Database"
        return 1
    fi

    if ! gui_confirm "Drop '$real_db_name' and ALL its tables?" "Drop Database"; then
        gui_info "Drop cancelled." "Drop Database"
        return 1
    fi

    if rm -rf "$DB_ROOT/$real_db_name"; then
        if [ "$CURRENT_DB" = "$real_db_name" ]; then
            CURRENT_DB=""
            CURRENT_DB_PATH=""
        fi
        gui_info "Database '$real_db_name' dropped." "Drop Database"
        return 0
    else
        gui_error "Failed to drop database '$real_db_name'." "Drop Database"
        return 1
    fi
}

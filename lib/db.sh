#!/bin/bash

create_database() {
    local db_name

    while true; do
        IFS= read -r -p "Enter database name: " db_name || {
            echo
            echo "Database creation cancelled."
            return 1
        }

        if ! valid_name "$db_name"; then
            continue
        fi

        if [[ -d "$DB_ROOT/$db_name" ]]; then
            echo "Error: database '$db_name' already exists."
            continue
        fi

        break
    done

    mkdir "$DB_ROOT/$db_name"
    echo "Database '$db_name' created."
}

list_databases() {
    if [[ -z "$(ls -A "$DB_ROOT")" ]]; then
        echo "No databases found."
        return
    fi

    echo "Databases:"
    ls -1 "$DB_ROOT"
}

connect_database() {
    if [[ -z "$(ls -A "$DB_ROOT")" ]]; then
        echo "No databases found. Create one first."
        return
    fi

    list_databases

    local db_name wanted_lower dir_entry dir_name found_dir
    while true; do
        IFS= read -r -p "Enter database name to connect to: " db_name

        if ! valid_name "$db_name"; then
            echo "Please retype the database name."
            continue
        fi

        wanted_lower=$(to_lower "$db_name")
        found_dir=""

        for dir_entry in "$DB_ROOT"/*; do
            [[ -d "$dir_entry" ]] || continue
            dir_name="${dir_entry##*/}"
            if [[ "$(to_lower "$dir_name")" == "$wanted_lower" ]]; then
                found_dir="$dir_name"
                break
            fi
        done

        if [[ -n "$found_dir" ]]; then
            db_name="$found_dir"
            break
        fi

        echo "Error: database '$db_name' does not exist. Please retype it."
    done

    echo "Connected to '$db_name'."
    table_menu "$db_name"
}

drop_database() {
    if [[ -z "$(ls -A "$DB_ROOT")" ]]; then
        echo "No databases found."
        return
    fi

    list_databases
    IFS= read -r -p "Enter database name to drop: " db_name

    if ! valid_name "$db_name"; then
        return
    fi

    if [[ ! -d "$DB_ROOT/$db_name" ]]; then
        echo "Error: database '$db_name' does not exist."
        return
    fi

    read -p "Drop '$db_name' and ALL its tables? (y/n): " answer

    case "$answer" in
        y|Y|yes|YES) rm -r "$DB_ROOT/$db_name"
                     echo "Database '$db_name' dropped." ;;
        *)           echo "Drop cancelled." ;;
    esac
}

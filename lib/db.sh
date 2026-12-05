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

        db_name=$(to_lower "$db_name")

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

_find_database_dir() {
    local target_name="$1"
    local target_lower entry entry_name entry_lower

    target_lower=$(to_lower "$target_name")

    for entry in "$DB_ROOT"/* "$DB_ROOT"/.[!.]* "$DB_ROOT"/..?*; do
        if [[ -d "$entry" ]]; then
            entry_name=$(basename "$entry")
            entry_lower=$(to_lower "$entry_name")
            if [[ "$entry_lower" == "$target_lower" ]]; then
                printf '%s
' "$entry_name"
                return 0
            fi
        fi
    done

    return 1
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
    local real_db_name=""
    real_db_name=$(_find_database_dir "$db_name")
    if [[ $? -ne 0 || -z "$real_db_name" ]]; then
        echo "Error: database '$db_name' does not exist."
        return
    fi

    echo "Connected to '$real_db_name'."
    table_menu "$real_db_name"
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

    local real_db_name=""
    real_db_name=$(_find_database_dir "$db_name")
    if [[ $? -ne 0 || -z "$real_db_name" ]]; then
        echo "Error: database '$db_name' does not exist."
        return
    fi

    read -p "Drop '$real_db_name' and ALL its tables? (y/n): " answer

    case "$answer" in
        y|Y|yes|YES) rm -r "$DB_ROOT/$real_db_name"
                     echo "Database '$real_db_name' dropped." ;;
        *)           echo "Drop cancelled." ;;
    esac
}

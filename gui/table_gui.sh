#!/bin/bash

#-------table_gui.sh----------
#
# Zenity GUI operations for tables management.
gui_create_table() {
    local title="Create Table"
    local db_path="${CURRENT_DB_PATH:-}"
    local table_name="" col_count="" col_name="" col_type=""
    local pk_col="" pk_choice="" summary="" message="" table_error=""
    local def="" existing=""
    local i=1 code=0 status=0 duplicate=0
    local -a col_defs=()

    if [ -z "$db_path" ] || [ ! -d "$db_path" ]; then
        gui_warning "No active database connection found." "$title"
        return 1
    fi

    # ----- Table name -----
    while true; do
        if ! table_name=$(gui_input "Enter table name:" "$title"); then
            return 1
        fi

        if ! message=$(valid_name "$table_name"); then
            gui_error "$message" "$title"
            continue
        fi
        table_name=$(to_lower "$table_name")

        if find_table "$db_path" "$table_name" > /dev/null; then
            gui_error "Table '$table_name' already exists." "$title"
            continue
        fi
        break
    done

    # ----- Number of columns -----
    while true; do
        if ! col_count=$(gui_input "Number of columns:" "$title"); then
            return 1
        fi

        if [[ "$col_count" =~ ^[1-9][0-9]*$ ]]; then
            break
        fi
        gui_error "Enter a positive integer for column count." "$title"
    done

    # ----- Columns -----
    while [ "$i" -le "$col_count" ]; do
        while true; do
            if ! col_name=$(gui_input "Column $i name:" "$title"); then
                return 1
            fi

            if ! message=$(valid_name "$col_name"); then
                gui_error "$message" "$title"
                continue
            fi
            col_name=$(to_lower "$col_name")

            duplicate=0
            for def in "${col_defs[@]}"; do
                if [[ "${def%%:*}" == "$col_name" ]]; then
                    duplicate=1
                    break
                fi
            done
            if [ "$duplicate" -eq 1 ]; then
                gui_error "Duplicate column name '$col_name'." "$title"
                continue
            fi
            break
        done

        while true; do
            if ! col_type=$(gui_input "Column $i type (int, varchar(N)):" "$title"); then
                return 1
            fi

            validate_datatype "$col_type"
            code=$?
            if [ "$code" -ne 0 ]; then
                gui_error "$(display_validation_error "datatype" "$code")" "$title"
                continue
            fi

            col_type=$(to_lower "$col_type")
            break
        done

        col_defs+=("$col_name:$col_type")
        i=$((i + 1))
    done

    # ----- Optional primary key -----
    local -a pk_rows=("(no primary key)")
    for def in "${col_defs[@]}"; do
        pk_rows+=("${def%%:*}")
    done

    while true; do
        pk_choice=$(zenity --list \
            --title="$title" \
            --width=380 \
            --height=320 \
            --text="Select the primary key (optional):" \
            --column="Column" \
            "${pk_rows[@]}")
        status=$?

        if [ "$status" -ne 0 ]; then
            return 1
        fi

        if [ -z "$pk_choice" ]; then
            gui_error "Select a column, or '(no primary key)' to skip." "$title"
            continue
        fi
        break
    done

    if [[ "$pk_choice" != "(no primary key)" ]]; then
        pk_col="$pk_choice"
    fi

    # ----- Confirmation -----
    summary="Table: $table_name"$'\n\n'"Columns:"
    for def in "${col_defs[@]}"; do
        summary+=$'\n'"  ${def%%:*}  (${def#*:})"
    done
    if [ -n "$pk_col" ]; then
        summary+=$'\n\n'"Primary key: $pk_col"
    else
        summary+=$'\n\n'"Primary key: none"
    fi

    if ! gui_confirm "$summary" "$title"; then
        gui_info "Table creation cancelled." "$title"
        return 0
    fi

    # ----- Shared validation and saving -----
    if ! validate_table_data "$db_path" "$table_name" "$pk_col" "${col_defs[@]}"; then
        gui_error "$table_error" "$title"
        return 1
    fi

    if ! message=$(save_table "$db_path" "$table_name" "$pk_col" "${col_defs[@]}"); then
        gui_error "${message:-Failed to create table '$table_name'.}" "$title"
        return 1
    fi

    gui_info "Table '$table_name' created successfully." "$title"
    return 0
}
gui_list_tables() {
    local title="Available Tables"
    local db_path="${CURRENT_DB_PATH:-}"
    local -a tables=()

    if [[ -z "$db_path" || ! -d "$db_path" ]]; then
        gui_warning "No active database connection found." "$title"
        return 1
    fi

    list_tables "$db_path" tables

    if [[ "${#tables[@]}" -eq 0 ]]; then
        gui_info "No tables found in '$CURRENT_DB'." "$title"
        return 0
    fi

    zenity --list \
        --title="$title" \
        --width=400 \
        --height=350 \
        --text="Tables in database '$CURRENT_DB':" \
        --column="Table Name" \
        "${tables[@]}" >/dev/null

    return 0
}


_gui_join_row_fields() {
    local col_cnt="$1"
    shift
    local -a fields=("$@")

    if declare -F _update_join_fields >/dev/null 2>&1; then
        _update_join_fields "$col_cnt" "${fields[@]}"
        return 0
    fi

    local out=""
    local i=0
    for (( i = 0; i < col_cnt; i++ )); do
        if [ "$i" -gt 0 ]; then
            out+="|"
        fi
        out+="${fields[$i]:-}"
    done
    printf '%s\n' "$out"
}

_gui_validation_msg() {
    local code="$1"
    if declare -F display_validation_error >/dev/null 2>&1; then
        display_validation_error "value" "$code" 2>&1
    else
        printf 'Invalid value for column type (error code %s).\n' "$code"
    fi
}

gui_drop_table() {
    local title="Drop Table"
    local db_path="${CURRENT_DB_PATH:-}"
    local table_name=""
    local -a tables=()

    if [ -z "$db_path" ] || [ ! -d "$db_path" ]; then
        gui_warning "No active database connection found." "$title"
        return 1
    fi

    list_tables "$db_path" tables

    if [ "${#tables[@]}" -eq 0 ]; then
        gui_info "No tables found in '$CURRENT_DB'." "$title"
        return 0
    fi

    table_name=$(zenity --list \
        --title="$title" \
        --width=380 \
        --height=320 \
        --text="Select a table to drop:" \
        --column="Table Name" \
        "${tables[@]}")

    if [ "$?" -ne 0 ] || [ -z "$table_name" ]; then
        return 1
    fi

    if ! gui_confirm "Are you sure you want to drop '$table_name' and ALL its records?" "$title"; then
        gui_info "Drop cancelled." "$title"
        return 0
    fi

    if ! declare -F drop_table >/dev/null 2>&1; then
        gui_error "Core drop_table function is unavailable." "$title"
        return 1
    fi

    if drop_table "$db_path" "$table_name" >/dev/null 2>&1; then
        gui_info "Table '$table_name' dropped successfully." "$title"
        return 0
    else
        gui_error "Failed to drop table '$table_name'." "$title"
        return 1
    fi
}

gui_truncate_table() {
    local title="Truncate Table"
    local db_path="${CURRENT_DB_PATH:-}"
    local table_name=""
    local -a tables=()

    if [ -z "$db_path" ] || [ ! -d "$db_path" ]; then
        gui_warning "No active database connection found." "$title"
        return 1
    fi

    list_tables "$db_path" tables

    if [ "${#tables[@]}" -eq 0 ]; then
        gui_info "No tables found in '$CURRENT_DB'." "$title"
        return 0
    fi

    table_name=$(zenity --list \
        --title="$title" \
        --width=380 \
        --height=320 \
        --text="Select a table to truncate:" \
        --column="Table Name" \
        "${tables[@]}")

    if [ "$?" -ne 0 ] || [ -z "$table_name" ]; then
        return 1
    fi

    if ! gui_confirm "Are you sure you want to truncate '$table_name'? All rows will be removed." "$title"; then
        gui_info "Truncate cancelled." "$title"
        return 0
    fi

    local data_file="$db_path/$table_name.data"
    if [ ! -s "$data_file" ]; then
        gui_info "Note: '$table_name' has no rows, truncating empty table." "$title"
    fi

    : > "$data_file"
    if [ "$?" -eq 0 ]; then
        gui_info "Table '$table_name' truncated successfully." "$title"
        return 0
    else
        gui_error "Failed to truncate table '$table_name'." "$title"
        return 1
    fi
}


gui_view_table() {
    local title="View Table"
    local db_path="${CURRENT_DB_PATH:-}"
    local table_name="" meta_file="" data_file="" line=""
    local column_count=0 pk_index=-1
    local -a tables=() rows=()
    local -a col_names=() col_types=() col_pk=()

    if [[ -z "$db_path" || ! -d "$db_path" ]]; then
        gui_warning "No active database connection found." "$title"
        return 1
    fi

    list_tables "$db_path" tables

    if [[ ${#tables[@]} -eq 0 ]]; then
        gui_info "No tables found in '$CURRENT_DB'." "$title"
        return 0
    fi

    table_name=$(zenity --list \
        --title="$title" \
        --column="Table Name" "${tables[@]}") || return 0

    [[ -z "$table_name" ]] && return 0

    meta_file="$db_path/$table_name.meta"
    data_file="$db_path/$table_name.data"

    if [[ ! -f "$meta_file" ]]; then
        gui_error "Metadata file is missing." "$title"
        return 1
    fi

    if ! read_table_metadata; then
        gui_error "Failed to read table metadata." "$title"
        return 1
    fi

    if [[ -f "$data_file" ]]; then
        while IFS= read -r line || [[ -n "$line" ]]; do
            [[ -z "$line" ]] && continue
            rows+=("$line")
        done < "$data_file"
    fi

    _gui_display_table "$table_name" "$column_count" "${col_names[@]}" "${rows[@]}"
}


gui_table_menu() {
    local choice=""
    local status=0

    while true; do
        choice=$(zenity --list \
            --title="Database: $CURRENT_DB" \
            --width=420 \
            --height=380 \
            --text="Select a table operation:" \
            --column="No." \
            --column="Operation" \
            --print-column=1 \
            1 "Create Table" \
            2 "List Tables" \
            3 "Drop Table" \
            4 "Insert Records" \
            5 "Select From Table" \
            6 "Update Table" \
            7 "Delete Records" \
            8 "Truncate Table" \
            0 "Back to Main Menu")


        status=$?

        if [ "$status" -ne 0 ] || [ -z "$choice" ]; then
            return 0
        fi

        case "$choice" in
            1)
                gui_create_table
                ;;
            2)
                gui_list_tables
                ;;
            3)
                gui_drop_table
                ;;
            4)
                gui_insert_record
                ;;
            5)
                gui_select_from_table
                ;;
            6)
                gui_update_records
                ;;
            7)
                gui_delete_records
                ;;
            8)
                gui_truncate_table
                ;;
            0)
                return 0
                ;;
        esac
    done
}

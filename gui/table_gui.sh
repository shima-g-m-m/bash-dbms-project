#!/bin/bash

#-------table_gui.sh----------
#
# Zenity GUI operations for tables management.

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

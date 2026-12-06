#!/bin/bash

#-------table_gui.sh----------
#
# Zenity GUI operations for tables and records management.

_gui_table_list_names() {
    local db_path="$1"
    local meta_file=""

    for meta_file in "$db_path"/*.meta; do
        [ -e "$meta_file" ] || continue
        basename "$meta_file" .meta
    done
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

    mapfile -t tables < <(_gui_table_list_names "$db_path")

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

    mapfile -t tables < <(_gui_table_list_names "$db_path")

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

    mapfile -t tables < <(_gui_table_list_names "$db_path")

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

gui_delete_records() {
    local title="Delete Records"
    local db_path="${CURRENT_DB_PATH:-}"
    local table_name=""
    local -a tables=()
    local -a rows=()
    local line=""

    meta_file=""
    data_file=""
    col_names=()
    col_types=()
    col_pk=()
    column_count=0
    pk_index=-1

    if [ -z "$db_path" ] || [ ! -d "$db_path" ]; then
        gui_warning "No active database connection found." "$title"
        return 1
    fi

    mapfile -t tables < <(_gui_table_list_names "$db_path")

    if [ "${#tables[@]}" -eq 0 ]; then
        gui_info "No tables found in '$CURRENT_DB'." "$title"
        return 0
    fi

    table_name=$(zenity --list \
        --title="$title" \
        --width=380 \
        --height=320 \
        --text="Select a table to delete records from:" \
        --column="Table Name" \
        "${tables[@]}")

    if [ "$?" -ne 0 ] || [ -z "$table_name" ]; then
        return 1
    fi

    meta_file="$db_path/$table_name.meta"
    data_file="$db_path/$table_name.data"
    col_names=()
    col_types=()
    col_pk=()
    column_count=0
    pk_index=-1

    if [ ! -f "$meta_file" ]; then
        gui_error "Metadata file for table '$table_name' is missing." "$title"
        return 1
    fi

    if ! declare -F read_table_metadata >/dev/null 2>&1; then
        gui_error "Core metadata reader is unavailable." "$title"
        return 1
    fi

    if ! read_table_metadata; then
        gui_error "Failed to read metadata for table '$table_name'." "$title"
        return 1
    fi

    if [ ! -f "$data_file" ] || [ ! -s "$data_file" ]; then
        gui_info "Table '$table_name' has no records to delete." "$title"
        return 0
    fi

    while IFS= read -r line || [ -n "$line" ]; do
        [ -z "$line" ] && continue
        rows+=("$line")
    done < "$data_file"

    if [ "${#rows[@]}" -eq 0 ]; then
        gui_info "Table '$table_name' has no records to delete." "$title"
        return 0
    fi

    if ! _gui_display_table "$table_name" "$column_count" "${col_names[@]}" "${rows[@]}"; then
        gui_info "Operation cancelled." "$title"
        return 0
    fi

    local has_pk=0
    if [ "$pk_index" -ge 0 ] && [ "${col_pk[$pk_index]:-false}" = "true" ]; then
        has_pk=1
    fi

    local mode=""
    if [ "$has_pk" -eq 1 ]; then
        mode=$(zenity --list \
            --title="$title" \
            --width=430 \
            --height=320 \
            --text="Choose delete option for '$table_name':" \
            --column="Option" \
            --column="Description" \
            --print-column=1 \
            "pk" "Delete by Primary Key (${col_names[$pk_index]})" \
            "col" "Delete by Column = Value" \
            "all" "Delete All Rows")
    else
        mode=$(zenity --list \
            --title="$title" \
            --width=430 \
            --height=300 \
            --text="Choose delete option for '$table_name':" \
            --column="Option" \
            --column="Description" \
            --print-column=1 \
            "col" "Delete by Column = Value" \
            "all" "Delete All Rows")
    fi

    if [ "$?" -ne 0 ] || [ -z "$mode" ]; then
        return 1
    fi

    local -a remaining_rows=()
    local -a deleted_rows=()
    local row=""

    case "$mode" in
        pk)
            local pk_col_name="${col_names[$pk_index]}"
            local target_pk=""
            local target_pk_lower=""
            local pk_lower=""

            while true; do
                if ! target_pk=$(gui_input "Enter $pk_col_name of row to delete:" "$title"); then
                    return 1
                fi

                if [ -z "$target_pk" ]; then
                    gui_error "$pk_col_name cannot be empty." "$title"
                    continue
                fi

                pk_lower=$(to_lower "$target_pk")
                if [ "$pk_lower" = '\n' ] || [ "$pk_lower" = "null" ]; then
                    gui_error "Primary Key cannot be NULL." "$title"
                    continue
                fi

                break
            done

            target_pk_lower=$(to_lower "$target_pk")
            for row in "${rows[@]}"; do
                local -a fields=()
                IFS='|' read -r -a fields <<< "$row|"
                local cell_val="${fields[$pk_index]:-}"
                if [ "$cell_val" != '\N' ] && [ "$(to_lower "$cell_val")" = "$target_pk_lower" ]; then
                    deleted_rows+=("$row")
                else
                    remaining_rows+=("$row")
                fi
            done
            ;;

        col)
            local -a col_rows=()
            local idx=0
            for (( idx = 0; idx < column_count; idx++ )); do
                col_rows+=("$idx" "${col_names[$idx]} (${col_types[$idx]})")
            done

            local target_col_idx=""
            target_col_idx=$(zenity --list \
                --title="$title" \
                --width=400 \
                --height=320 \
                --text="Select column for '$table_name':" \
                --column="Index" \
                --column="Column" \
                --print-column=1 \
                "${col_rows[@]}")

            if [ "$?" -ne 0 ] || [ -z "$target_col_idx" ]; then
                return 1
            fi

            local target_col_name="${col_names[$target_col_idx]}"
            local raw_val=""
            local match_null=0
            local raw_lower=""

            while true; do
                match_null=0
                if ! raw_val=$(gui_input "Enter value for '$target_col_name' (or NULL / \\\\N):" "$title"); then
                    return 1
                fi

                raw_lower=$(to_lower "$raw_val")
                if [ "$raw_lower" = '\n' ] || [ "$raw_lower" = "null" ]; then
                    if [ "${col_pk[$target_col_idx]:-false}" = "true" ]; then
                        gui_error "Primary Key cannot be NULL." "$title"
                        continue
                    fi
                    match_null=1
                fi
                break
            done
            for row in "${rows[@]}"; do
                local -a fields=()
                IFS='|' read -r -a fields <<< "$row|"
                local cell_val="${fields[$target_col_idx]:-}"
                if [ "$match_null" -eq 1 ]; then
                    if [ -z "$cell_val" ] || [ "$cell_val" = '\N' ]; then
                        deleted_rows+=("$row")
                    else
                        remaining_rows+=("$row")
                    fi
                else
                    if [ "$cell_val" != '\N' ] && [ "$(to_lower "$cell_val")" = "$raw_lower" ]; then
                        deleted_rows+=("$row")
                    else
                        remaining_rows+=("$row")
                    fi
                fi
            done
            ;;

        all)
            deleted_rows=("${rows[@]}")
            remaining_rows=()
            ;;

        *)
            gui_warning "Invalid delete option." "$title"
            return 1
            ;;
    esac

    if [ "${#deleted_rows[@]}" -eq 0 ]; then
        gui_info "No matching records found to delete in '$table_name'." "$title"
        return 0
    fi

    if ! gui_confirm "Delete ${#deleted_rows[@]} row(s) from '$table_name'?" "$title"; then
        gui_info "Delete cancelled." "$title"
        return 0
    fi

    if ! declare -F write_table_rows >/dev/null 2>&1; then
        gui_error "Core row writer is unavailable." "$title"
        return 1
    fi

    if write_table_rows "$db_path" "$table_name" "$data_file" "${remaining_rows[@]}"; then
        gui_info "Deleted ${#deleted_rows[@]} row(s) from '$table_name'." "$title"
        return 0
    else
        gui_error "Failed to update records in '$table_name'." "$title"
        return 1
    fi
}

_gui_trim_ws() {
    local s="$1"
    s="${s#"${s%%[![:space:]]*}"}"
    s="${s%"${s##*[![:space:]]}"}"
    printf '%s' "$s"
}

gui_update_records() {
    local title="Update Records"
    local db_path="${CURRENT_DB_PATH:-}"
    local table_name=""
    local -a tables=()
    local -a rows=()
    local line=""

    meta_file=""
    data_file=""
    col_names=()
    col_types=()
    col_pk=()
    column_count=0
    pk_index=-1

    if [ -z "$db_path" ] || [ ! -d "$db_path" ]; then
        gui_warning "No active database connection found." "$title"
        return 1
    fi

    mapfile -t tables < <(_gui_table_list_names "$db_path")

    if [ "${#tables[@]}" -eq 0 ]; then
        gui_info "No tables found in '$CURRENT_DB'." "$title"
        return 0
    fi

    table_name=$(zenity --list \
        --title="$title" \
        --width=380 \
        --height=320 \
        --text="Select a table to update records in:" \
        --column="Table Name" \
        "${tables[@]}")

    if [ "$?" -ne 0 ] || [ -z "$table_name" ]; then
        return 1
    fi

    meta_file="$db_path/$table_name.meta"
    data_file="$db_path/$table_name.data"
    col_names=()
    col_types=()
    col_pk=()
    column_count=0
    pk_index=-1

    if [ ! -f "$meta_file" ]; then
        gui_error "Metadata file for table '$table_name' is missing." "$title"
        return 1
    fi

    if ! declare -F read_table_metadata >/dev/null 2>&1; then
        gui_error "Core metadata reader is unavailable." "$title"
        return 1
    fi

    if ! read_table_metadata; then
        gui_error "Failed to read metadata for table '$table_name'." "$title"
        return 1
    fi

    if [ ! -f "$data_file" ] || [ ! -s "$data_file" ]; then
        gui_info "Table '$table_name' has no records to update." "$title"
        return 0
    fi

    while IFS= read -r line || [ -n "$line" ]; do
        [ -z "$line" ] && continue
        rows+=("$line")
    done < "$data_file"

    if [ "${#rows[@]}" -eq 0 ]; then
        gui_info "Table '$table_name' has no records to update." "$title"
        return 0
    fi

    while true; do
        if ! _gui_display_table "$table_name" "$column_count" "${col_names[@]}" "${rows[@]}"; then
            gui_info "Operation cancelled." "$title"
            return 0
        fi

        local -a matched_indices=()
        while true; do
            local -a cond_choices=()
            local c_i=0
            for (( c_i = 0; c_i < column_count; c_i++ )); do
                cond_choices+=("$c_i" "${col_names[$c_i]} (${col_types[$c_i]})")
            done

            local cond_idx=""
            cond_idx=$(zenity --list \
                --title="$title" \
                --width=460 \
                --height=320 \
                --text="Select column for condition in '$table_name':" \
                --column="Index" \
                --column="Column" \
                --print-column=1 \
                "${cond_choices[@]}")

            if [ "$?" -ne 0 ] || [ -z "$cond_idx" ]; then
                return 1
            fi

            local cond_col_name="${col_names[$cond_idx]}"
            local cond_val=""
            if ! cond_val=$(gui_input "Enter value for $cond_col_name:" "$title"); then
                return 1
            fi

            local target_norm=""
            target_norm=$(to_lower "$(_gui_trim_ws "$cond_val")")
            matched_indices=()

            local idx=0
            for idx in "${!rows[@]}"; do
                local -a fields=()
                IFS='|' read -r -a fields <<< "${rows[$idx]}|"
                local cell_norm=""
                cell_norm=$(to_lower "$(_gui_trim_ws "${fields[$cond_idx]:-}")")
                if [ "$cell_norm" = "$target_norm" ]; then
                    matched_indices+=("$idx")
                fi
            done

            if [ "${#matched_indices[@]}" -eq 0 ]; then
                gui_error "No record found where $cond_col_name = '$cond_val'." "$title"
                continue
            fi

            break
        done

        local matched_count="${#matched_indices[@]}"
        local first_idx="${matched_indices[0]}"
        local -a current_fields=()
        IFS='|' read -r -a current_fields <<< "${rows[$first_idx]}|"
        local -a updated_fields=("${current_fields[@]:0:$column_count}")
        local -a pending_col_indices=()
        local -a pending_col_values=()
        local any_changed=0

        while true; do
            local -a col_choices=()
            local c_idx=0
            for (( c_idx = 0; c_idx < column_count; c_idx++ )); do
                local pk_tag=""
                if [ "${col_pk[$c_idx]:-false}" = "true" ]; then
                    pk_tag=" [PK]"
                fi
                if [ "$matched_count" -eq 1 ]; then
                    col_choices+=("$c_idx" "${col_names[$c_idx]} (${col_types[$c_idx]})$pk_tag = ${updated_fields[$c_idx]:-}")
                else
                    col_choices+=("$c_idx" "${col_names[$c_idx]} (${col_types[$c_idx]})$pk_tag ($matched_count rows)")
                fi
            done

            local chosen_idx=""
            chosen_idx=$(zenity --list \
                --title="$title" \
                --width=520 \
                --height=360 \
                --text="Matched $matched_count row(s). Choose column to update in '$table_name':" \
                --column="Index" \
                --column="Column (Current Value)" \
                --print-column=1 \
                "${col_choices[@]}")

            if [ "$?" -ne 0 ] || [ -z "$chosen_idx" ]; then
                if [ "$any_changed" -eq 0 ]; then
                    return 1
                fi
                break
            fi

            local col_name="${col_names[$chosen_idx]}"
            local col_type="${col_types[$chosen_idx]}"
            local is_pk="${col_pk[$chosen_idx]:-false}"
            local old_val="${updated_fields[$chosen_idx]:-}"
            local base_type=""
            base_type=$(to_lower "${col_type%%(*}")

            while true; do
                local raw_input=""
                local prompt_text=""
                if [ "$matched_count" -eq 1 ]; then
                    prompt_text="New value for $col_name ($col_type) [current: $old_val]:"
                else
                    prompt_text="New value for $col_name ($col_type) [across $matched_count matching rows]:"
                fi

                if ! raw_input=$(gui_input "$prompt_text" "$title"); then
                    if [ "$any_changed" -eq 0 ]; then
                        return 1
                    fi
                    break 2
                fi

                if [ -z "$raw_input" ]; then
                    gui_error "Value cannot be empty (type NULL for no value)." "$title"
                    continue
                fi

                if [[ "$raw_input" == *"|"* ]]; then
                    gui_error "'|' is not allowed." "$title"
                    continue
                fi

                local escaped_value=""
                if [ "$(to_lower "$raw_input")" = "null" ]; then
                    if [ "$is_pk" = "true" ]; then
                        gui_error "Primary key cannot be NULL." "$title"
                        continue
                    fi
                    escaped_value='\N'
                else
                    local value="$raw_input"
                    if [ "$base_type" = "varchar" ]; then
                        local len=${#raw_input}
                        if [ "$len" -ge 2 ] && [[ "$raw_input" == \"*\" ]]; then
                            value="${raw_input:1:$((len - 2))}"
                        fi
                    fi

                    if [ "$is_pk" = "true" ] && [ -z "$value" ]; then
                        gui_error "Primary key value cannot be empty." "$title"
                        continue
                    fi

                    if declare -F validate_value_by_type >/dev/null 2>&1; then
                        local code=0
                        validate_value_by_type "$col_type" "$value"
                        code=$?
                        if [ "$code" -ne 0 ]; then
                            gui_error "$(_gui_validation_msg "$code")" "$title"
                            continue
                        fi
                    fi

                    escaped_value="${value//\\/\\\\}"

                    if [ "$is_pk" = "true" ] && [ "$matched_count" -gt 1 ]; then
                        gui_error "Cannot assign a single primary key value to multiple matched rows." "$title"
                        continue
                    fi

                    if [ "$is_pk" = "true" ] && [ "$(to_lower "$escaped_value")" != "$(to_lower "$old_val")" ]; then
                        local other_idx=0
                        local duplicate_found=0
                        for other_idx in "${!rows[@]}"; do
                            [ "$other_idx" -eq "$first_idx" ] && continue
                            local -a other_fields=()
                            IFS='|' read -r -a other_fields <<< "${rows[$other_idx]}|"
                            if [ "$(to_lower "${other_fields[$chosen_idx]:-}")" = "$(to_lower "$escaped_value")" ]; then
                                duplicate_found=1
                                break
                            fi
                        done
                        if [ "$duplicate_found" -eq 1 ]; then
                            gui_error "Primary key value '$value' already exists." "$title"
                            continue
                        fi
                    fi
                fi

                updated_fields[$chosen_idx]="$escaped_value"
                pending_col_indices+=("$chosen_idx")
                pending_col_values+=("$escaped_value")
                any_changed=1
                break
            done

            if ! gui_confirm "Update another column in these matching record(s)?" "$title"; then
                break
            fi
        done

        if [ "$any_changed" -eq 0 ]; then
            gui_info "No changes were made." "$title"
            return 0
        fi

        if ! gui_confirm "Save updates to $matched_count matching row(s) in '$table_name'?" "$title"; then
            gui_info "Update cancelled." "$title"
            return 0
        fi

        if ! declare -F write_table_rows >/dev/null 2>&1; then
            gui_error "Core row writer is unavailable." "$title"
            return 1
        fi

        local m_pos=0
        for m_pos in "${!matched_indices[@]}"; do
            local r_idx="${matched_indices[$m_pos]}"
            local -a row_fields=()
            IFS='|' read -r -a row_fields <<< "${rows[$r_idx]}|"
            local -a final_fields=("${row_fields[@]:0:$column_count}")

            local p_i=0
            for p_i in "${!pending_col_indices[@]}"; do
                local target_c="${pending_col_indices[$p_i]}"
                final_fields[$target_c]="${pending_col_values[$p_i]}"
            done

            rows[$r_idx]="$(_gui_join_row_fields "$column_count" "${final_fields[@]}")"
        done

        if ! write_table_rows "$db_path" "$table_name" "$data_file" "${rows[@]}"; then
            gui_error "Failed to update records in '$table_name'." "$title"
            return 1
        fi

        gui_info "Updated $matched_count record(s) successfully." "$title"

        if ! gui_confirm "Update another record/condition in '$table_name'?" "$title"; then
            return 0
        fi
    done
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
            1 "View Table" \
            2 "Drop Table" \
            3 "Delete Records" \
            4 "Update Records" \
            5 "Truncate Table" \
            6 "Back to Main Menu")

        status=$?

        if [ "$status" -ne 0 ] || [ -z "$choice" ]; then
            return 0
        fi

        case "$choice" in
            1)
                gui_view_table
                ;;
            2)
                gui_drop_table
                ;;
            3)
                gui_delete_records
                ;;
            4)
                gui_update_records
                ;;
            5)
                gui_truncate_table
                ;;
            6)
                return 0
                ;;
        esac
    done
}

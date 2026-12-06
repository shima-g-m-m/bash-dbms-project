#!/usr/bin/env bash

_update_write_rows() {
    local db_path="$1"
    local table_name="$2"
    local data_file="$3"
    shift 3
    local -a out_rows=("$@")

    local tmp_file=""
    tmp_file=$(mktemp "$db_path/.${table_name}.data.XXXXXX") || {
        echo "Error: failed to create temporary file."
        return 1
    }

    local r_line=""
    for r_line in "${out_rows[@]}"; do
        printf '%s\n' "$r_line" >> "$tmp_file" || {
            rm -f "$tmp_file"
            echo "Error: failed writing updated data."
            return 1
        }
    done

    chmod --reference="$data_file" "$tmp_file" 2>/dev/null || chmod 664 "$tmp_file"

    mv "$tmp_file" "$data_file" || {
        rm -f "$tmp_file"
        echo "Error: failed to replace data file."
        return 1
    }

    return 0
}

_select_table_from_db() {
    local db_path="$1"
    local -n out_table_ref="$2"

    local -a meta_files=()
    shopt -s nullglob
    meta_files=("$db_path"/*.meta)
    shopt -u nullglob

    if [[ "${#meta_files[@]}" -eq 0 ]]; then
        echo "Info: no tables found in this database."
        return 1
    fi

    echo
    echo "Available tables:"
    local m_file="" base_name="" idx=1
    for m_file in "${meta_files[@]}"; do
        base_name="${m_file##*/}"
        base_name="${base_name%.meta}"
        printf "  %d) %s\n" "$idx" "$base_name"
        ((idx++))
    done
    echo

    while true; do
        local input_name=""
        IFS= read -r -p "Table name: " input_name || {
            echo
            echo "Cancelled."
            return 1
        }

        if ! valid_name "$input_name"; then
            echo "Please re-enter a valid table name."
            continue
        fi

        local real_name=""
        real_name=$(find_table "$db_path" "$input_name")
        if [[ $? -ne 0 ]]; then
            echo "Error: table '$input_name' does not exist. Please try again."
            continue
        fi

        out_table_ref="$real_name"
        return 0
    done
}

_display_table_for_update() {
    local table_name="$1"
    local column_count="$2"
    shift 2
    local -a headers=("${@:1:$column_count}")
    local -a table_rows=("${@:$((column_count + 1))}")

    echo
    echo "========== TABLE: $table_name =========="

    local header_line=""
    local h_idx=0
    for (( h_idx = 0; h_idx < column_count; h_idx++ )); do
        if [[ "$h_idx" -eq 0 ]]; then
            header_line="${headers[$h_idx]}"
        else
            header_line+="|${headers[$h_idx]}"
        fi
    done

    if command -v column >/dev/null 2>&1; then
        {
            printf '%s\n' "$header_line"
            printf '%s\n' "${table_rows[@]}"
        } | column -t -s '|'
    else
        printf '%s\n' "$header_line"
        echo "----------------------------------------"
        printf '%s\n' "${table_rows[@]}"
    fi
    echo "========================================"
    echo
}

update_record() {
    local db_path="${1:-${CURRENT_DB_PATH:-}}"
    if [[ -z "$db_path" || ! -d "$db_path" ]]; then
        echo "Error: valid database path is required."
        return 1
    fi

    local table_name=""
    local meta_file="" data_file=""
    local column_count=0 pk_index=-1
    local -a col_names=()
    local -a col_types=()
    local -a col_pk=()

    _select_table_from_db "$db_path" table_name || return 1

    meta_file="$db_path/$table_name.meta"
    data_file="$db_path/$table_name.data"

    read_table_metadata || return 1

    if [[ ! -f "$data_file" || ! -s "$data_file" ]]; then
        echo "Info: table '$table_name' has no records to update."
        return 0
    fi

    local -a rows=()
    local line=""
    while IFS= read -r line || [[ -n "$line" ]]; do
        [[ -z "$line" ]] && continue
        rows+=("$line")
    done < "$data_file"

    if [[ "${#rows[@]}" -eq 0 ]]; then
        echo "Info: table '$table_name' has no records to update."
        return 0
    fi

    _display_table_for_update "$table_name" "$column_count" "${col_names[@]}" "${rows[@]}"

    local target_row_idx=-1

    if [[ "$pk_index" -ge 0 ]]; then
        local pk_col_name="${col_names[$pk_index]}"
        while true; do
            local target_key=""
            IFS= read -r -p "Enter $pk_col_name of row to update: " target_key || {
                echo; echo "Cancelled."; return 1
            }

            if [[ -z "$target_key" ]]; then
                echo "Error: $pk_col_name cannot be empty. Please try again."
                continue
            fi

            local idx=0
            for idx in "${!rows[@]}"; do
                local -a fields=()
                IFS='|' read -r -a fields <<< "${rows[$idx]}|"
                if [[ "$(to_lower "${fields[$pk_index]:-}")" == "$(to_lower "$target_key")" ]]; then
                    target_row_idx="$idx"
                    break
                fi
            done

            if [[ "$target_row_idx" -lt 0 ]]; then
                echo "Error: no record found with $pk_col_name '$target_key'. Please try again."
                continue
            fi

            break
        done
    else
        while true; do
            local row_num=""
            IFS= read -r -p "Enter row number to update (1-${#rows[@]}): " row_num || {
                echo; echo "Cancelled."; return 1
            }

            if [[ ! "$row_num" =~ ^[0-9]+$ ]] || [[ "$row_num" -lt 1 || "$row_num" -gt "${#rows[@]}" ]]; then
                echo "Error: invalid row number. Please enter a number between 1 and ${#rows[@]}."
                continue
            fi

            target_row_idx=$((row_num - 1))
            break
        done
    fi

    local -a current_fields=()
    IFS='|' read -r -a current_fields <<< "${rows[$target_row_idx]}|"
    local -a updated_fields=("${current_fields[@]:0:$column_count}")
    local any_changed=0

    while true; do
        echo
        echo "========== SELECTED ROW ($table_name) =========="
        local c_idx=0
        for (( c_idx = 0; c_idx < column_count; c_idx++ )); do
            local pk_tag=""
            [[ "${col_pk[$c_idx]}" == "true" ]] && pk_tag=" [PK]"
            printf "%d) %s (%s)%s = %s\n" \
                "$((c_idx + 1))" \
                "${col_names[$c_idx]}" \
                "${col_types[$c_idx]}" \
                "$pk_tag" \
                "${updated_fields[$c_idx]:-}"
        done
        local done_opt=$((column_count + 1))
        local cancel_opt=$((column_count + 2))
        printf "%d) Save and finish\n" "$done_opt"
        printf "%d) Cancel without saving\n" "$cancel_opt"
        echo

        local col_choice=""
        IFS= read -r -p "Choose column number to update: " col_choice || {
            echo; echo "Cancelled."; return 1
        }

        if [[ ! "$col_choice" =~ ^[0-9]+$ ]]; then
            echo "Error: please enter a valid number."
            continue
        fi

        if [[ "$col_choice" -eq "$done_opt" ]]; then
            break
        fi

        if [[ "$col_choice" -eq "$cancel_opt" ]]; then
            echo "Update cancelled. No changes were saved."
            return 0
        fi

        if [[ "$col_choice" -lt 1 || "$col_choice" -gt "$column_count" ]]; then
            echo "Error: invalid column selection."
            continue
        fi

        local chosen_idx=$((col_choice - 1))
        local col_name="${col_names[$chosen_idx]}"
        local col_type="${col_types[$chosen_idx]}"
        local is_pk="${col_pk[$chosen_idx]}"
        local old_val="${updated_fields[$chosen_idx]:-}"
        local base_type=""
        base_type=$(to_lower "${col_type%%(*}")

        while true; do
            local raw_input=""
            echo
            printf "New value for %s (%s) [current: %s]:\n" "$col_name" "$col_type" "$old_val"
            IFS= read -r -p "> " raw_input || {
                echo; echo "Cancelled."; return 1
            }

            if [[ -z "$raw_input" ]]; then
                echo "Error: value cannot be empty (type NULL for no value)."
                continue
            fi

            if [[ "$raw_input" == *"|"* ]]; then
                echo "Error: '|' is not allowed."
                continue
            fi

            local escaped_value=""
            if [[ "$(to_lower "$raw_input")" == "null" ]]; then
                if [[ "$is_pk" == "true" ]]; then
                    echo "Error: primary key cannot be NULL."
                    continue
                fi
                escaped_value='\N'
            else
                local value="$raw_input"
                if [[ "$base_type" == "varchar" ]]; then
                    local len=${#raw_input}
                    if [[ "$len" -ge 2 && "$raw_input" == \"*\" ]]; then
                        value="${raw_input:1:$((len - 2))}"
                    fi
                fi

                if [[ "$is_pk" == "true" && -z "$value" ]]; then
                    echo "Error: primary key value cannot be empty."
                    continue
                fi

                local code=0
                validate_value_by_type "$col_type" "$value"
                code=$?
                if [[ "$code" -ne 0 ]]; then
                    display_validation_error "value" "$code"
                    continue
                fi

                escaped_value="${value//\\/\\\\}"

                if [[ "$is_pk" == "true" && "$(to_lower "$escaped_value")" != "$(to_lower "$old_val")" ]]; then
                    local other_idx=0
                    local duplicate_found=0
                    for other_idx in "${!rows[@]}"; do
                        [[ "$other_idx" -eq "$target_row_idx" ]] && continue
                        local -a other_fields=()
                        IFS='|' read -r -a other_fields <<< "${rows[$other_idx]}|"
                        if [[ "$(to_lower "${other_fields[$chosen_idx]:-}")" == "$(to_lower "$escaped_value")" ]]; then
                            duplicate_found=1
                            break
                        fi
                    done
                    if [[ "$duplicate_found" -eq 1 ]]; then
                        echo "Error: Primary key value '$value' already exists."
                        continue
                    fi
                fi
            fi

            updated_fields[$chosen_idx]="$escaped_value"
            any_changed=1
            echo
            echo "Column '$col_name' updated successfully."
            echo
            break
        done

        local again=""
        while true; do
            echo
            IFS= read -r -p "Do you want to update another column in this record? (y/n): " again || {
                echo; echo "Cancelled."; return 1
            }
            case "$(to_lower "$again")" in
                y|yes)
                    break
                    ;;
                n|no)
                    break 2
                    ;;
                *)
                    echo "Please enter 'y' or 'n'."
                    ;;
            esac
        done
    done

    if [[ "$any_changed" -eq 0 ]]; then
        echo "No changes were made."
        return 0
    fi

    local new_line=""
    local f_idx=0
    for (( f_idx = 0; f_idx < column_count; f_idx++ )); do
        if [[ "$f_idx" -eq 0 ]]; then
            new_line="${updated_fields[$f_idx]:-}"
        else
            new_line+="|${updated_fields[$f_idx]:-}"
        fi
    done
    rows[$target_row_idx]="$new_line"

    _update_write_rows "$db_path" "$table_name" "$data_file" "${rows[@]}" || return 1

    echo "Record updated successfully."
    return 0
}

update_table() {
    update_record "$@"
}

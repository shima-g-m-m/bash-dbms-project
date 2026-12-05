#!/usr/bin/env bash



_update_join_fields() {
    local count="$1"
    shift
    local -a fields=("$@")
    local line=""
    local idx=0
    for (( idx = 0; idx < count; idx++ )); do
        if [[ "$idx" -eq 0 ]]; then
            line="${fields[$idx]:-}"
        else
            line+="|${fields[$idx]:-}"
        fi
    done
    printf '%s' "$line"
}

_update_pick_row() {
    local out_var="$1"
    local -n rows_ref="$2"
    local -n names_ref="$3"
    local pk_idx="$4"
    local picked=-1

    if [[ "$pk_idx" -ge 0 ]]; then
        local pk_col_name="${names_ref[$pk_idx]}"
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
            for idx in "${!rows_ref[@]}"; do
                local -a fields=()
                IFS='|' read -r -a fields <<< "${rows_ref[$idx]}|"
                if [[ "$(to_lower "${fields[$pk_idx]:-}")" == "$(to_lower "$target_key")" ]]; then
                    picked="$idx"
                    break
                fi
            done

            if [[ "$picked" -lt 0 ]]; then
                echo "Error: no record found with $pk_col_name '$target_key'. Please try again."
                continue
            fi

            break
        done
    else
        while true; do
            local row_num=""
            IFS= read -r -p "Enter row number to update (1-${#rows_ref[@]}): " row_num || {
                echo; echo "Cancelled."; return 1
            }

            if [[ ! "$row_num" =~ ^[0-9]+$ ]] || [[ "$row_num" -lt 1 || "$row_num" -gt "${#rows_ref[@]}" ]]; then
                echo "Error: invalid row number. Please enter a number between 1 and ${#rows_ref[@]}."
                continue
            fi

            picked=$((row_num - 1))
            break
        done
    fi

    printf -v "$out_var" '%s' "$picked"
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

    select_table_from_db "$db_path" table_name || return 1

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

    local any_changed=0
    local done_opt=$((column_count + 1))
    local cancel_opt=$((column_count + 2))

    while true; do
        echo
        display_table "$table_name" "$column_count" "${col_names[@]}" "${rows[@]}"

        local target_row_idx=-1
        _update_pick_row target_row_idx rows col_names "$pk_index" || return 1

        local -a current_fields=()
        IFS='|' read -r -a current_fields <<< "${rows[$target_row_idx]}|"
        local -a updated_fields=("${current_fields[@]:0:$column_count}")

        local col_choice=""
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
            printf "%d) Save and finish\n" "$done_opt"
            printf "%d) Cancel without saving\n" "$cancel_opt"
            echo

            col_choice=""
            IFS= read -r -p "Choose column number to update: " col_choice || {
                echo; echo "Cancelled."; return 1
            }

            if [[ ! "$col_choice" =~ ^[0-9]+$ ]]; then
                echo "Error: please enter a valid number."
                continue
            fi

            if [[ "$col_choice" -eq "$done_opt" ]]; then
                break 2
            fi

            if [[ "$col_choice" -eq "$cancel_opt" ]]; then
                echo "Update cancelled. No changes were saved."
                return 0
            fi

            if [[ "$col_choice" -lt 1 || "$col_choice" -gt "$column_count" ]]; then
                echo "Error: invalid column selection."
                continue
            fi

            break
        done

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
            rows[$target_row_idx]="$(_update_join_fields "$column_count" "${updated_fields[@]}")"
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

    write_table_rows "$db_path" "$table_name" "$data_file" "${rows[@]}" || return 1

    echo "Record updated successfully."
    return 0
}

update_table() {
    update_record "$@"
}

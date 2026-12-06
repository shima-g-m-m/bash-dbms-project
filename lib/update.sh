#!/usr/bin/env bash
set -u

PROJECT_DIR="${PWD}"

[[ -f "$PROJECT_DIR/lib/validate.sh" ]] && source "$PROJECT_DIR/lib/validate.sh"
for _lib in "$PROJECT_DIR"/lib/*.sh; do
    [[ -f "$_lib" && "$_lib" != "$PROJECT_DIR/lib/table.sh" && "$_lib" != "$PROJECT_DIR/lib/update.sh" ]] && source "$_lib"
done
if ! declare -F list_tables >/dev/null 2>&1; then
    list_tables() {
        local db_dir="${1:-}"
        local f=""
        for f in "$db_dir"/*.meta; do
            [[ -e "$f" ]] || continue
            local base="${f##*/}"
            printf "%s\n" "${base%.meta}"
        done
    }
fi
[[ -f "$PROJECT_DIR/lib/table.sh" ]] && source "$PROJECT_DIR/lib/table.sh"

if ! declare -F to_lower >/dev/null 2>&1; then
    to_lower() { printf '%s' "${1,,}"; }
fi

if ! declare -F select_table_from_db >/dev/null 2>&1; then
    select_table_from_db() {
        local db_dir="$1"
        local -n out_name="$2"
        local -a tables=()
        mapfile -t tables < <(list_tables "$db_dir")
        if [[ "${#tables[@]}" -eq 0 ]]; then
            echo "Error: no tables found in '$db_dir'."
            return 1
        fi
        local i=0
        for i in "${!tables[@]}"; do
            printf "%d) %s\n" "$((i + 1))" "${tables[$i]}"
        done
        local p=""
        IFS= read -r -p "Choose table: " p || return 1
        if [[ ! "$p" =~ ^[0-9]+$ ]] || [[ "$p" -lt 1 || "$p" -gt "${#tables[@]}" ]]; then
            return 1
        fi
        out_name="${tables[$((p - 1))]}"
    }
fi

if ! declare -F read_table_metadata >/dev/null 2>&1; then
    read_table_metadata() {
        col_names=()
        col_types=()
        col_pk=()
        column_count=0
        pk_index=-1
        local line=""
        while IFS= read -r line || [[ -n "$line" ]]; do
            [[ -z "$line" ]] && continue
            local n="" t="" pk="false"
            IFS=':' read -r n t pk <<< "$line"
            col_names+=("$n")
            col_types+=("$t")
            if [[ "${pk:-false}" == "pk=true" || "$(to_lower "${pk:-false}")" == "true" ]]; then
                col_pk+=("true")
                [[ "$pk_index" -lt 0 ]] && pk_index="$column_count"
            else
                col_pk+=("false")
            fi
            ((column_count++))
        done < "$meta_file"
    }
fi

if ! declare -F display_table >/dev/null 2>&1; then
    display_table() {
        local t="$1" c="$2"
        shift 2
        local -a h=("${@:1:$c}") r=("${@:$((c + 1))}")
        printf '%s | ' "${h[@]}"; echo
        printf '%s\n' "${r[@]}"
    }
fi

if ! declare -F validate_value_by_type >/dev/null 2>&1; then
    validate_value_by_type() { return 0; }
fi

if ! declare -F display_validation_error >/dev/null 2>&1; then
    display_validation_error() { echo "Validation error: $1 ($2)"; }
fi

if ! declare -F write_table_rows >/dev/null 2>&1; then
    write_table_rows() {
        local _d="$1" _t="$2" out="$3"
        shift 3
        printf '%s\n' "$@" > "$out"
    }
fi

_trim_ws() {
    local s="$1"
    s="${s#"${s%%[![:space:]]*}"}"
    s="${s%"${s##*[![:space:]]}"}"
    printf '%s' "$s"
}

_select_matching_rows_by_col_value() {
    local -n out_matched_indices="$1"
    shift
    local -a rows=("$@")
    out_matched_indices=()

    while true; do
        echo "Select column for condition:"
        local c_i=0
        for (( c_i = 0; c_i < column_count; c_i++ )); do
            printf "  %d) %s (%s)\n" "$((c_i + 1))" "${col_names[$c_i]}" "${col_types[$c_i]}"
        done

        local col_pick=""
        IFS= read -r -p "Choose column number: " col_pick || {
            echo; echo "Cancelled."; return 1
        }

        if [[ ! "$col_pick" =~ ^[0-9]+$ ]] || [[ "$col_pick" -lt 1 || "$col_pick" -gt "$column_count" ]]; then
            echo "Error: invalid column selection."
            continue
        fi

        local cond_idx=$((col_pick - 1))
        local cond_col_name="${col_names[$cond_idx]}"
        local cond_val=""
        IFS= read -r -p "Enter value for $cond_col_name: " cond_val || {
            echo; echo "Cancelled."; return 1
        }

        local -a matched=()
        local idx=0
        for idx in "${!rows[@]}"; do
            local -a fields=()
            IFS='|' read -r -a fields <<< "${rows[$idx]}|"
            local cell_val=""
            cell_val=$(_trim_ws "${fields[$cond_idx]:-}")
            local target_val=""
            target_val=$(_trim_ws "$cond_val")
            if [[ "$(to_lower "$cell_val")" == "$(to_lower "$target_val")" ]]; then
                matched+=("$idx")
            fi
        done

        if [[ "${#matched[@]}" -eq 0 ]]; then
            echo "Error: no record found where $cond_col_name = '$cond_val'. Please try again."
            continue
        fi

        out_matched_indices=("${matched[@]}")
        return 0
    done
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

    while true; do
        display_table "$table_name" "$column_count" "${col_names[@]}" "${rows[@]}"

        local -a matched_indices=()
        _select_matching_rows_by_col_value matched_indices "${rows[@]}" || return 1

        local matched_count="${#matched_indices[@]}"
        printf "Matched %d row(s).\n" "$matched_count"

        local first_idx="${matched_indices[0]}"
        local -a current_fields=()
        IFS='|' read -r -a current_fields <<< "${rows[$first_idx]}|"
        local -a updated_fields=("${current_fields[@]:0:$column_count}")
        local -a pending_col_indices=()
        local -a pending_col_values=()
        local any_changed=0

        while true; do
            echo
            echo "========== MATCHING ROW(S) ($table_name) =========="
            local m_show=0
            for m_show in "${!matched_indices[@]}"; do
                printf "  [Match %d] %s\n" "$((m_show + 1))" "${rows[${matched_indices[$m_show]}]}"
            done
            echo "----------------------------------------"
            local c_idx=0
            for (( c_idx = 0; c_idx < column_count; c_idx++ )); do
                local pk_tag=""
                [[ "${col_pk[$c_idx]}" == "true" ]] && pk_tag=" [PK]"
                if [[ "$matched_count" -eq 1 ]]; then
                    printf "%d) %s (%s)%s = %s\n" \
                        "$((c_idx + 1))" \
                        "${col_names[$c_idx]}" \
                        "${col_types[$c_idx]}" \
                        "$pk_tag" \
                        "${updated_fields[$c_idx]:-}"
                else
                    printf "%d) %s (%s)%s\n" \
                        "$((c_idx + 1))" \
                        "${col_names[$c_idx]}" \
                        "${col_types[$c_idx]}" \
                        "$pk_tag"
                fi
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
                if [[ "$matched_count" -eq 1 ]]; then
                    printf "New value for %s (%s) [current: %s]:\n" "$col_name" "$col_type" "$old_val"
                else
                    printf "New value for %s (%s) [across %d matching rows]:\n" "$col_name" "$col_type" "$matched_count"
                fi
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

                    if [[ "$is_pk" == "true" && "$matched_count" -gt 1 ]]; then
                        echo "Error: cannot assign a single primary key value to multiple matched rows."
                        continue
                    fi

                    if [[ "$is_pk" == "true" && "$(to_lower "$escaped_value")" != "$(to_lower "$old_val")" ]]; then
                        local other_idx=0
                        local duplicate_found=0
                        for other_idx in "${!rows[@]}"; do
                            [[ "$other_idx" -eq "$first_idx" ]] && continue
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
                pending_col_indices+=("$chosen_idx")
                pending_col_values+=("$escaped_value")
                any_changed=1
                echo
                echo "Column '$col_name' queued for all $matched_count matching row(s)."
                echo
                break
            done

            local again=""
            while true; do
                echo
                IFS= read -r -p "Do you want to update another column in these matching record(s)? (y/n): " again || {
                    echo; echo "Cancelled."; return 1
                }
                case "$(to_lower "$again")" in
                    y|yes)
                        if [[ "$any_changed" -eq 1 ]]; then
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
                                local new_line=""
                                local f_idx=0
                                for (( f_idx = 0; f_idx < column_count; f_idx++ )); do
                                    if [[ "$f_idx" -eq 0 ]]; then
                                        new_line="${final_fields[$f_idx]:-}"
                                    else
                                        new_line+="|${final_fields[$f_idx]:-}"
                                    fi
                                done
                                rows[$r_idx]="$new_line"
                            done
                            write_table_rows "$db_path" "$table_name" "$data_file" "${rows[@]}" || return 1
                        fi
                        continue 3
                        ;;
                    n|no) break 2 ;;
                    *) echo "Please enter 'y' or 'n'." ;;
                esac
            done
        done

        if [[ "$any_changed" -eq 0 ]]; then
            echo "No changes were made."
            return 0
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

            local new_line=""
            local f_idx=0
            for (( f_idx = 0; f_idx < column_count; f_idx++ )); do
                if [[ "$f_idx" -eq 0 ]]; then
                    new_line="${final_fields[$f_idx]:-}"
                else
                    new_line+="|${final_fields[$f_idx]:-}"
                fi
            done
            rows[$r_idx]="$new_line"
        done

        write_table_rows "$db_path" "$table_name" "$data_file" "${rows[@]}" || return 1

        printf "Updated %d record(s) successfully.\n" "$matched_count"

        local next_round=""
        while true; do
            echo
            IFS= read -r -p "Do you want to update another record/condition in '$table_name'? (y/n): " next_round || {
                echo; return 0
            }
            case "$(to_lower "$next_round")" in
                y|yes) break ;;
                n|no) return 0 ;;
                *) echo "Please enter 'y' or 'n'." ;;
            esac
        done
    done
}

update_table() {
    update_record "$@"
}

update_record "${1:-${CURRENT_DB_PATH:-$PWD}}"

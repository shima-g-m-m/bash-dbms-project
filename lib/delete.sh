#!/usr/bin/env bash

_delete_format_val() {
    local val="${1:-}"
    if [[ "$val" == '\N' || -z "$val" ]]; then
        printf 'NULL'
    else
        printf '%s' "$val"
    fi
}

_delete_preview_rows() {
    local table_name="$1"
    local column_count="$2"
    shift 2
    local -a headers=("${@:1:$column_count}")
    local -a matched_rows=("${@:$((column_count + 1))}")

    echo
    echo "Matching rows in '$table_name' (${#matched_rows[@]}):"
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
            printf '%s\n' "${matched_rows[@]}"
        } | column -t -s '|'
    else
        printf '%s\n' "$header_line"
        echo "----------------------------------------"
        printf '%s\n' "${matched_rows[@]}"
    fi
    echo
}

delete_from_table() {
    local db_path="${1:-${CURRENT_DB_PATH:-}}"
    if [[ -z "$db_path" || ! -d "$db_path" ]]; then
        echo "Error: valid database path is required."
        return 1
    fi

    while true; do
        local table_name=""
        local meta_file="" data_file=""
        local column_count=0 pk_index=-1
        local -a col_names=()
        local -a col_types=()
        local -a col_pk=()

        if declare -F _select_table_from_db >/dev/null 2>&1; then
            _select_table_from_db "$db_path" table_name || return 1
        else
            echo "Error: table selection helper is unavailable."
            return 1
        fi

        meta_file="$db_path/$table_name.meta"
        data_file="$db_path/$table_name.data"

        if declare -F read_table_metadata >/dev/null 2>&1; then
            read_table_metadata || return 1
        else
            echo "Error: metadata reader is unavailable."
            return 1
        fi

        if [[ ! -f "$data_file" || ! -s "$data_file" ]]; then
            echo "Info: table '$table_name' has no records to delete."
            return 0
        fi

        local -a rows=()
        local line=""
        while IFS= read -r line || [[ -n "$line" ]]; do
            [[ -z "$line" ]] && continue
            rows+=("$line")
        done < "$data_file"

        if [[ "${#rows[@]}" -eq 0 ]]; then
            echo "Info: table '$table_name' has no records to delete."
            return 0
        fi

        if declare -F _display_table_for_update >/dev/null 2>&1; then
            _display_table_for_update "$table_name" "$column_count" "${col_names[@]}" "${rows[@]}"
        fi

        echo "Delete options:"
        local opt_pk=0
        if [[ "$pk_index" -ge 0 ]]; then
            opt_pk=1
            echo "  1) Delete by Primary Key (${col_names[$pk_index]})"
            echo "  2) Delete by Column = Value"
            echo "  3) Delete All Rows"
        else
            echo "  1) Delete by Column = Value"
            echo "  2) Delete All Rows"
        fi
        echo "  0) Cancel"

        local mode=""
        while true; do
            IFS= read -r -p "Choose delete option: " mode || {
                echo; echo "Cancelled."; return 1
            }
            if [[ "$opt_pk" -eq 1 ]]; then
                case "$mode" in
                    0) echo "Cancelled."; return 0 ;;
                    1|2|3) break ;;
                    *) echo "Error: enter 0, 1, 2, or 3." ;;
                esac
            else
                case "$mode" in
                    0) echo "Cancelled."; return 0 ;;
                    1|2) break ;;
                    *) echo "Error: enter 0, 1, or 2." ;;
                esac
            fi
        done

        local -a remaining_rows=()
        local -a deleted_rows=()
        local deleted_all=0

        if [[ "$opt_pk" -eq 1 && "$mode" -eq 1 ]]; then
            local pk_col_name="${col_names[$pk_index]}"
            local target_pk=""
            while true; do
                IFS= read -r -p "Enter $pk_col_name of row to delete: " target_pk || {
                    echo; echo "Cancelled."; return 1
                }
                if [[ -z "$target_pk" ]]; then
                    echo "Error: $pk_col_name cannot be empty."
                    continue
                fi
                local pk_lower
                pk_lower=$(to_lower "$target_pk")
                if [[ "$pk_lower" == '\n' || "$pk_lower" == "null" ]]; then
                    echo "Error: Primary Key cannot be NULL."
                    continue
                fi
                break
            done

            local target_pk_lower
            target_pk_lower=$(to_lower "$target_pk")
            local r=""
            for r in "${rows[@]}"; do
                local -a fields=()
                IFS='|' read -r -a fields <<< "$r|"
                local cell_val="${fields[$pk_index]:-}"
                if [[ "$cell_val" != '\N' && "$(to_lower "$cell_val")" == "$target_pk_lower" ]]; then
                    deleted_rows+=("$r")
                else
                    remaining_rows+=("$r")
                fi
            done

        elif [[ ("$opt_pk" -eq 1 && "$mode" -eq 2) || ("$opt_pk" -eq 0 && "$mode" -eq 1) ]]; then
            echo
            echo "Columns:"
            local i=0
            for (( i = 0; i < column_count; i++ )); do
                printf "  %d) %s (%s)\n" "$((i + 1))" "${col_names[$i]}" "${col_types[$i]}"
            done

            local col_choice=""
            while true; do
                IFS= read -r -p "Select column number (1-$column_count): " col_choice || {
                    echo; echo "Cancelled."; return 1
                }
                if [[ "$col_choice" =~ ^[0-9]+$ ]] && [[ "$col_choice" -ge 1 && "$col_choice" -le "$column_count" ]]; then
                    break
                fi
                echo "Error: invalid column number."
            done

            local target_col_idx=$((col_choice - 1))
            local target_col_name="${col_names[$target_col_idx]}"

            local raw_val=""
            IFS= read -r -p "Enter value for $target_col_name to match (or NULL / \\N): " raw_val || {
                echo; echo "Cancelled."; return 1
            }

            local match_null=0
            local raw_lower
            raw_lower=$(to_lower "$raw_val")
            if [[ "$raw_lower" == '
' || "$raw_lower" == "null" ]]; then
                match_null=1
            fi

            local r=""
            for r in "${rows[@]}"; do
                local -a fields=()
                IFS='|' read -r -a fields <<< "$r|"
                local cell_val="${fields[$target_col_idx]:-}"
                if [[ "$match_null" -eq 1 ]]; then
                    if [[ -z "$cell_val" || "$cell_val" == '\N' ]]; then
                        deleted_rows+=("$r")
                    else
                        remaining_rows+=("$r")
                    fi
                else
                    if [[ "$cell_val" != '\N' && "$(to_lower "$cell_val")" == "$raw_lower" ]]; then
                        deleted_rows+=("$r")
                    else
                        remaining_rows+=("$r")
                    fi
                fi
            done

        else
            deleted_rows=("${rows[@]}")
            remaining_rows=()
            deleted_all=1
        fi

        if [[ "${#deleted_rows[@]}" -eq 0 ]]; then
            echo "Info: no matching records found to delete."
            return 0
        fi

        _delete_preview_rows "$table_name" "$column_count" "${col_names[@]}" "${deleted_rows[@]}"

        local confirm=""
        IFS= read -r -p "Delete ${#deleted_rows[@]} row(s) from '$table_name'? (y/n): " confirm || {
            echo; echo "Cancelled."; return 1
        }

        case "$confirm" in
            y|Y|yes|YES) ;;
            *)
                echo "Delete cancelled."
                return 0
                ;;
        esac

        if declare -F _update_write_rows >/dev/null 2>&1; then
            _update_write_rows "$db_path" "$table_name" "$data_file" "${remaining_rows[@]}" || return 1
        else
            local tmp_file=""
            tmp_file=$(mktemp "$db_path/.${table_name}.data.XXXXXX") || {
                echo "Error: failed to create temporary file."
                return 1
            }
            local out_r=""
            for out_r in "${remaining_rows[@]}"; do
                printf '%s\n' "$out_r" >> "$tmp_file" || {
                    rm -f "$tmp_file"
                    echo "Error: failed writing data."
                    return 1
                }
            done
            chmod --reference="$data_file" "$tmp_file" 2>/dev/null || chmod 664 "$tmp_file"
            mv "$tmp_file" "$data_file" || {
                rm -f "$tmp_file"
                echo "Error: failed to update data file."
                return 1
            }
        fi

    echo "Deleted ${#deleted_rows[@]} row(s) from '$table_name'."

        local again=""
        if [[ "$deleted_all" -eq 1 || "${#remaining_rows[@]}" -eq 0 ]]; then
            return 0
        fi

        IFS= read -r -p "Delete another row? (y/n): " again || {
            echo
            return 0
        }
        case "$again" in
            y|Y|yes|YES) ;;
            *) return 0 ;;
        esac
    done
}

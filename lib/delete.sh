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

    local table_name=""
    local meta_file="" data_file=""
    local column_count=0 pk_index=-1
    local -a col_names=()
    local -a col_types=()
    local -a col_pk=()

    select_table_from_db "$db_path" table_name || return 1

    meta_file="$db_path/$table_name.meta"
    data_file="$db_path/$table_name.data"

    if ! read_table_metadata; then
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

    display_table "$table_name" "$column_count" "${col_names[@]}" "${rows[@]}"

    echo
    echo "Delete options:"
    echo "  1) Delete by Column = Value"
    echo "  2) Delete All Rows"
    echo "  0) Cancel"

    local mode=""

    while true; do
        IFS= read -r -p "Choose delete option: " mode || {
            echo
            echo "Cancelled."
            return 1
        }

        case "$mode" in
            0)
                echo "Cancelled."
                return 0
                ;;
            1|2)
                break
                ;;
            *)
                echo "Error: enter 0, 1, or 2."
                ;;
        esac
    done

    # ----- Delete All Rows -----
    if [[ "$mode" -eq 2 ]]; then
        echo
        echo "All $table_name records will be deleted."

        local confirm=""
        IFS= read -r -p "Are you sure? (y/n): " confirm || {
            echo
            return 1
        }

        case "$(to_lower "$confirm")" in
            y|yes)
                write_table_rows "$db_path" "$table_name" "$data_file" || return 1
                echo "All records deleted successfully."
                return 0
                ;;
            *)
                echo "Delete cancelled."
                return 0
                ;;
        esac
    fi

    # ----- Select column -----
    echo
    echo "Columns:"

    local i=0
    for (( i = 0; i < column_count; i++ )); do
        printf "  %d) %s (%s)\n" \
            "$((i + 1))" "${col_names[$i]}" "${col_types[$i]}"
    done

    local col_choice=""

    while true; do
        IFS= read -r -p "Select column number (1-$column_count): " col_choice || {
            echo
            return 1
        }

        if [[ "$col_choice" =~ ^[0-9]+$ ]] &&
           [[ "$col_choice" -ge 1 && "$col_choice" -le "$column_count" ]]; then
            break
        fi

        echo "Error: invalid column number."
    done

    local target_col_idx=$((col_choice - 1))
    local target_col_name="${col_names[$target_col_idx]}"

    # ----- Delete matching records -----
    while true; do

        local raw_val=""
        IFS= read -r -p "Enter value for $target_col_name (or NULL / \N): " raw_val || {
            echo
            return 1
        }

        if [[ -z "$raw_val" ]]; then
            echo "Error: value cannot be empty."
            continue
        fi

        local raw_lower=""
        raw_lower=$(to_lower "$raw_val")

        local match_null=0
        local target_value="$raw_val"

        if [[ "$raw_lower" == "null" || "$raw_lower" == '\n' ]]; then
            match_null=1
        else
            # Match the stored representation of backslashes.
            target_value="${raw_val//\\/\\\\}"
            target_value=$(to_lower "$target_value")
        fi

        local -a remaining_rows=()
        local -a deleted_rows=()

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
                if [[ "$cell_val" != '\N' ]] &&
                   [[ "$(to_lower "$cell_val")" == "$target_value" ]]; then
                    deleted_rows+=("$r")
                else
                    remaining_rows+=("$r")
                fi
            fi
        done

        if [[ "${#deleted_rows[@]}" -eq 0 ]]; then
            echo "Info: no matching records found."
            continue
        fi

        # ----- Preview matching records -----
        _delete_preview_rows "$table_name" "$column_count" \
            "${col_names[@]}" "${deleted_rows[@]}"

        # ----- Confirmation -----
        local confirm=""
        IFS= read -r -p "Delete ${#deleted_rows[@]} row(s)? (y/n): " confirm || {
            echo
            return 1
        }

        case "$(to_lower "$confirm")" in
            y|yes)
                write_table_rows "$db_path" "$table_name" \
                    "$data_file" "${remaining_rows[@]}" || return 1

                echo "Deleted ${#deleted_rows[@]} row(s) successfully."

                rows=("${remaining_rows[@]}")
                ;;
            *)
                echo "Delete cancelled."
                return 0
                ;;
        esac

        if [[ "${#rows[@]}" -eq 0 ]]; then
            echo "No records left in '$table_name'."
            return 0
        fi

        local again=""
        while true; do
            echo
            IFS= read -r -p "Delete another record using '$target_col_name'? (y/n): " again || {
                echo
                return 0
            }

            case "$(to_lower "$again")" in
                y|yes) break ;;
                n|no) return 0 ;;
                *) echo "Please enter 'y' or 'n'." ;;
            esac
        done
    done
}

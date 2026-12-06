#!/bin/bash

#-------table.sh----------

# Managing table shared functions

read_table_metadata() {
    local name type pk_flag

    col_names=()
    col_types=()
    col_pk=()
    column_count=0
    pk_index=-1

    if [[ ! -r "$meta_file" ]]; then
        echo "Error: cannot read table metadata."
        return 1
    fi

    while IFS=: read -r name type pk_flag || [[ -n "$name" ]]; do
        if [[ -z "$name" ]]; then
            continue
        fi
        col_names+=("$name")
        col_types+=("$type")
        if [[ "$pk_flag" == "pk=true" ]]; then
            col_pk+=("true")
            pk_index=$column_count
        else
            col_pk+=("false")
        fi
        column_count=$((column_count + 1))
    done < "$meta_file"

    if [ "$column_count" -eq 0 ]; then
        echo "Error: table has no columns."
        return 1
    fi
    return 0
}

# Prints the column list with datatypes. Marks the primary key.
show_columns() {
    local i=0
    local base_type

    echo
    echo "========== AVAILABLE COLUMNS =========="
    echo
    while [ "$i" -lt "$column_count" ]; do
        base_type=$(printf '%s' "${col_types[$i]%%(*}" | tr 'a-z' 'A-Z')
        if [[ "${col_pk[$i]}" == "true" ]]; then
            printf "%d. %-12s %-12s %s\n" $((i + 1)) "${col_names[$i]}" "($base_type)" "[PRIMARY KEY]"
        else
            printf "%d. %-12s %s\n" $((i + 1)) "${col_names[$i]}" "($base_type)"
        fi
        i=$((i + 1))
    done
    echo
}


# select the table from database

# Allows the user to select a table by number or by name.
# Returns the selected table name through the caller's variable.
select_table_from_db() {
    local db_path="$1"
    local -n out_table_ref="$2"
    local preset_table="${3:-}"

    local selection=""
    local choice=""
    local selected_table=""
    local real_name=""
    local table_count=0

    local -a table_list=()

    if [[ -z "$db_path" || ! -d "$db_path" ]]; then
        echo "Error: valid database path is required."
        return 1
    fi

    echo
    list_tables "$db_path" table_list || return 1

    if [[ "${#table_list[@]}" -eq 0 ]]; then
        return 1
    fi
    
    if [[ -z "$preset_table" ]]; then
        echo
        echo "========== AVAILABLE TABLES =========="
        echo

        local i=0
        local table=""

        for table in "${table_list[@]}"; do
            i=$((i + 1))
            printf "%d. %s\n" "$i" "$table"
        done

        echo
    fi
    echo "======================================="
    
    if [[ -n "$preset_table" ]]; then
        if ! real_name=$(find_table "$db_path" "$preset_table"); then
            echo "Error: table '$preset_table' does not exist."
            return 1
        fi
        out_table_ref="$real_name"
        return 0
    fi

    table_count="${#table_list[@]}"

    echo "Choose table selection method:"
    echo "1. Select by number"
    echo "2. Enter table name"
    echo

    while true; do
        IFS= read -r -p "Choose: " selection || {
            echo
            echo "Cancelled."
            return 1
        }

        case "$selection" in
            1)
                while true; do
                    IFS= read -r -p "Choose table number: " choice || {
                        echo
                        echo "Cancelled."
                        return 1
                    }

                    if [[ ! "$choice" =~ ^[1-9][0-9]*$ ]] ||
                       [[ "${#choice}" -gt "${#table_count}" ]] ||
                       [[ "$choice" -gt "$table_count" ]]; then
                        echo "Error: enter a number between 1 and $table_count."
                        continue
                    fi

                    selected_table="${table_list[$((choice - 1))]}"
                    break
                done
                break
                ;;

            2)
                while true; do
                    IFS= read -r -p "Enter table name: " selected_table || {
                        echo
                        echo "Cancelled."
                        return 1
                    }

                    if [[ -z "$selected_table" ]]; then
                        echo "Error: table name cannot be empty."
                        continue
                    fi

                    if ! real_name=$(find_table "$db_path" "$selected_table"); then
                        echo "Error: table '$selected_table' does not exist."
                        continue
                    fi

                    selected_table="$real_name"
                    break
                done
                break
                ;;

            *)
                echo "Error: choose 1 or 2."
                ;;
        esac
    done

    out_table_ref="$selected_table"
    return 0
}

validate_table_data() {
    local db_path="$1"
    local table_name="$2"
    local pk_col="$3"
    shift 3

    local -a col_defs=("$@")
    local -a seen_cols=()
    local def="" col_name="" col_type="" earlier="" message=""
    local position=0 code=0 found_pk=0

    table_error=""

    if [[ -z "$db_path" || ! -d "$db_path" ]]; then
        table_error="Error: valid database path is required."
        return 1
    fi

    if ! message=$(valid_name "$table_name"); then
        table_error="$message"
        return 2
    fi

    if find_table "$db_path" "$table_name" > /dev/null; then
        table_error="Error: table '$table_name' already exists."
        return 3
    fi

    if [ "${#col_defs[@]}" -eq 0 ]; then
        table_error="Error: a table needs at least one column."
        return 4
    fi

    for def in "${col_defs[@]}"; do
        position=$((position + 1))
        col_name="${def%%:*}"
        col_type="${def#*:}"

        if ! message=$(valid_name "$col_name"); then
            table_error="$message (column $position)"
            return 5
        fi

        for earlier in "${seen_cols[@]}"; do
            if [[ "$(to_lower "$earlier")" == "$(to_lower "$col_name")" ]]; then
                table_error="Error: duplicate column name '$col_name'."
                return 6
            fi
        done

        validate_datatype "$col_type"
        code=$?
        if [ "$code" -ne 0 ]; then
            message=$(display_validation_error "datatype" "$code")
            table_error="$message (column '$col_name')"
            return 7
        fi

        seen_cols+=("$col_name")
    done

    if [[ -n "$pk_col" ]]; then
        for earlier in "${seen_cols[@]}"; do
            if [[ "$(to_lower "$earlier")" == "$(to_lower "$pk_col")" ]]; then
                found_pk=1
                break
            fi
        done
        if [ "$found_pk" -eq 0 ]; then
            table_error="Error: '$pk_col' is not one of the defined columns."
            return 8
        fi
    fi

    return 0
}

save_table() {
    local db_path="$1"
    local table_name
    local pk_col
    table_name=$(to_lower "$2")
    pk_col=$(to_lower "$3")
    shift 3

    local -a col_defs=("$@")
    local meta_file="$db_path/$table_name.meta"
    local data_file="$db_path/$table_name.data"
    local def="" col_name="" col_type="" is_pk=""
    
    if [[ -e "$meta_file" || -e "$data_file" ]]; then
    echo "Error: table files already exist."
    return 1
    fi

    : 2>/dev/null > "$meta_file" || {
        rm -f "$meta_file" "$data_file" 2>/dev/null
        echo "Error: cannot create the table metadata file."
        return 1
    }

    : 2>/dev/null > "$data_file" || {
        rm -f "$meta_file" "$data_file" 2>/dev/null
        echo "Error: cannot create the table data file."
        return 1
    }

    for def in "${col_defs[@]}"; do
        col_name=$(to_lower "${def%%:*}")
        col_type=$(to_lower "${def#*:}")
        is_pk="false"
        if [[ -n "$pk_col" && "$col_name" == "$pk_col" ]]; then
            is_pk="true"
        fi

        printf "%s:%s:pk=%s\n" "$col_name" "$col_type" "$is_pk" 2>/dev/null >> "$meta_file" || {
            rm -f "$meta_file" "$data_file" 2>/dev/null
            echo "Error: failed to write the table metadata."
            return 1
        }
    done

    return 0
}


# Displays the table with aligned columns before updating.
display_table() {
    local table_name="$1"
    local column_count="$2"
    shift 2

    local -a headers=("${@:1:column_count}")
    local -a table_rows=("${@:column_count + 1}")
    local -a widths=()
    local -a fields=()

    local i=0 j=0
    local row=""
    local line=""
    local piece=""
    local dashes=""
    local cell=""

    # Calculate initial widths from column headers.
    i=0
    while [ "$i" -lt "$column_count" ]; do
        widths[$i]=${#headers[$i]}
        i=$((i + 1))
    done

    # Calculate the maximum width for each column using table data.
    for row in "${table_rows[@]}"; do
        IFS='|' read -r -a fields <<< "$row|"

        i=0
        while [ "$i" -lt "$column_count" ]; do
            cell="${fields[$i]:-}"

            if [ "${#cell}" -gt "${widths[$i]}" ]; then
                widths[$i]=${#cell}
            fi

            i=$((i + 1))
        done
    done

    echo
    echo "========== TABLE: $table_name =========="
    echo

    # Header row.
    line="|"
    i=0
    while [ "$i" -lt "$column_count" ]; do
        printf -v piece ' %-*s |' "${widths[$i]}" "${headers[$i]}"
        line+="$piece"
        i=$((i + 1))
    done
    echo "$line"

    # Separator row.
    line="|"
    i=0
    while [ "$i" -lt "$column_count" ]; do
        printf -v dashes '%*s' "$((widths[$i] + 2))" ''
        line+="${dashes// /-}|"
        i=$((i + 1))
    done
    echo "$line"

    # Data rows.
    for row in "${table_rows[@]}"; do
        IFS='|' read -r -a fields <<< "$row|"

        line="|"
        i=0

        while [ "$i" -lt "$column_count" ]; do
            cell="${fields[$i]:-}"

            printf -v piece ' %-*s |' "${widths[$i]}" "$cell"
            line+="$piece"

            i=$((i + 1))
        done

        echo "$line"
    done

    echo
    echo "========================================"
    echo
}
# Writes all table rows to the data file.
write_table_rows() {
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

# table menu for options
table_menu() {
    local db_name="$1"
    local db_path="$DB_ROOT/$db_name"

    if [[ -z "$db_name" || ! -d "$db_path" ]]; then
        echo "Error: invalid or missing database ."
        return 1
    fi

    CURRENT_DB="$db_name"
    CURRENT_DB_PATH="$db_path"

    while true; do
        echo
        echo "------ Database: $CURRENT_DB ------"
        echo "1) Create Table"
        echo "2) List Tables"
        echo "3) Drop Table"
        echo "4) Insert Into Table"
        echo "5) Select From Table"
        echo "6) Update Table"
        echo "7) Delete From Table"
        echo "8) Truncate Table"
        echo "0) Back to Main Menu"
        IFS= read -r -p "Choose: " choice || { echo; break; }

        case "$choice" in
            1)
                if declare -F create_table >/dev/null 2>&1; then
                    create_table "$CURRENT_DB_PATH"
                else
                    echo "[TODO] create_table not implemented yet."
                fi
                ;;
            2)
                if declare -F list_tables >/dev/null 2>&1; then
                    list_tables "$CURRENT_DB_PATH"
                else
                    echo "[TODO] list_tables not implemented yet."
                fi
                ;;
            3)
                if declare -F drop_table >/dev/null 2>&1; then
                    drop_table "$CURRENT_DB_PATH"
                else
                    echo "[TODO] drop_table not implemented yet."
                fi
                ;;
            4)
                if declare -F insert_record  >/dev/null 2>&1; then
                    insert_record "$CURRENT_DB_PATH"
                else
                    echo "[TODO] insert_into_table not implemented yet."
                fi
                ;;
            5)
                if declare -F select_from_table >/dev/null 2>&1; then
                    select_from_table "$CURRENT_DB_PATH"
                else
                    echo "[TODO] select_from_table not implemented yet."
                fi
                ;;
            6)
                if declare -F update_table >/dev/null 2>&1; then
                    update_table "$CURRENT_DB_PATH"
                else
                    echo "[TODO] update_table not implemented yet."
                fi
                ;;
            7)
                if declare -F delete_from_table >/dev/null 2>&1; then
                    delete_from_table "$CURRENT_DB_PATH"
                else
                    echo "[TODO] delete_from_table not implemented yet."
                fi
                ;;
            8)
                if declare -F truncate_table >/dev/null 2>&1; then
                    truncate_table "$CURRENT_DB_PATH"
                else
                    echo "[TODO] truncate_table not implemented yet."
                fi
                ;;
            0)
                break
                ;;
            *)
                echo "Invalid choice."
                ;;
        esac
    done

    unset CURRENT_DB CURRENT_DB_PATH
}

#!/bin/bash

#-------select.sh----------

_select_row_matches() {
    local raw_cell="$1"
    local compare_value="$2"
    local pair='\\'
    local single='\'
    local cell="" cell_lower=""

    case "$where_operator" in
        "IS NULL")     [[ "$raw_cell" == '\N' ]]; return $? ;;
        "IS NOT NULL") [[ "$raw_cell" != '\N' ]]; return $? ;;
    esac

    # Ordinary comparisons never match an actual NULL.
    if [[ "$raw_cell" == '\N' ]]; then
        return 1
    fi

    # Decode doubled backslashes.
    cell="${raw_cell//"$pair"/"$single"}"

    if [[ "$where_base_type" == "int" ]]; then
        # Stored integers are at most 11 characters, so this arithmetic is safe.
        [[ "$cell" =~ ^-?[0-9]+$ ]] || return 1
        [ "${#cell}" -le 11 ] || return 1
        case "$where_operator" in
            "=")  [ "$cell" -eq "$compare_value" ] ;;
            "!=") [ "$cell" -ne "$compare_value" ] ;;
            ">")  [ "$cell" -gt "$compare_value" ] ;;
            ">=") [ "$cell" -ge "$compare_value" ] ;;
            "<")  [ "$cell" -lt "$compare_value" ] ;;
            "<=") [ "$cell" -le "$compare_value" ] ;;
            *)    return 1 ;;
        esac
        return $?
    fi

    if [[ "$where_base_type" == "varchar" ]]; then
        cell_lower=$(to_lower "$cell")
        case "$where_operator" in
            "=")  [[ "$cell_lower" == "$compare_value" ]] ;;
            "!=") [[ "$cell_lower" != "$compare_value" ]] ;;
            *)    return 1 ;;
        esac
        return $?
    fi

    return 1
}

# Reads the data file and fills result_cells (decoded, row after row, only the
# selected columns) and result_count.
_select_collect_rows() {
    local line="" raw_cell="" display_cell=""
    local pair='\\'
    local single='\'
    local compare_value="$where_value"
    local k=0 index=0
    local -a fields=()

    result_cells=()
    result_count=0  # save number of returned rows

    if [[ "$where_enabled" -eq 1 && "$where_base_type" == "varchar" ]]; then
        compare_value=$(to_lower "$where_value")
    fi


    while IFS= read -r line || [[ -n "$line" ]]; do
        [[ -z "$line" ]] && continue

        # The extra '|' keeps an empty last field from being lost.
        IFS='|' read -r -a fields <<< "$line|"

        if [[ "$where_enabled" -eq 1 ]]; then
            raw_cell="${fields[$where_index]:-}"
            _select_row_matches "$raw_cell" "$compare_value" || continue
        fi

        k=0
        while [ "$k" -lt "${#selected_indexes[@]}" ]; do
            index="${selected_indexes[$k]}"
            raw_cell="${fields[$index]:-}"
            if [[ "$raw_cell" == '\N' ]]; then
                display_cell="NULL"
            else
                display_cell="${raw_cell//"$pair"/"$single"}"  # {value // (found)old / (change)new} , if he didn't find // the value still same Ahmed -->Ahmed
            fi
            result_cells+=("$display_cell")
            k=$((k + 1))  # iterator on indexes
        done

        result_count=$((result_count + 1))
    done < "$data_file"
}

# Prints the result table with aligned columns.
_select_print_result() {
    local selected_total="${#selected_indexes[@]}"
    local -a widths=()
    local i=0 cell_index=0 column_position=0 piece="" line="" name="" dashes=""

    # Start with the header widths, then widen for the data.
    i=0
    while [ "$i" -lt "$selected_total" ]; do
        name="${col_names[${selected_indexes[$i]}]}"
        widths[$i]=${#name}
        i=$((i + 1))
    done

    cell_index=0
    while [ "$cell_index" -lt "${#result_cells[@]}" ]; do
        column_position=$((cell_index % selected_total))
        if [ "${#result_cells[$cell_index]}" -gt "${widths[$column_position]}" ]; then
            widths[$column_position]=${#result_cells[$cell_index]}
        fi
        cell_index=$((cell_index + 1))
    done

    echo
    echo "========== SELECT RESULT =========="
    echo

    # Header row
    line="|"
    i=0
    while [ "$i" -lt "$selected_total" ]; do
        name="${col_names[${selected_indexes[$i]}]}"
        printf -v piece ' %-*s |' "${widths[$i]}" "$name"
        line+="$piece"
        i=$((i + 1))
    done
    echo "$line"

    # Separator row
    line="|"
    i=0
    while [ "$i" -lt "$selected_total" ]; do
        printf -v dashes '%*s' $((widths[i] + 2)) ''
        line+="${dashes// /-}|"
        i=$((i + 1))
    done
    echo "$line"

    # Data rows
    cell_index=0
    while [ "$cell_index" -lt "${#result_cells[@]}" ]; do
        line="|"
        i=0
        while [ "$i" -lt "$selected_total" ]; do
            printf -v piece ' %-*s |' "${widths[$i]}" "${result_cells[$cell_index]}"
            line+="$piece"
            cell_index=$((cell_index + 1))
            i=$((i + 1))
        done
        echo "$line"
    done

    echo
    if [ "$result_count" -eq 1 ]; then
        echo "1 row returned."
    else
        echo "$result_count rows returned."
    fi
}

select_from_table() {
    local db_path="$CURRENT_DB_PATH"

    if [[ -z "$db_path" || ! -d "$db_path" ]]; then
        echo "Error: No database is currently connected."
        return 1
    fi

    local table_name=""
    local meta_file="" data_file=""
    local column_count=0 pk_index=-1
    local -a col_names=()
    local -a col_types=()
    local -a col_pk=()
    local -a selected_indexes=() #to keep the preserved selection of user to columns
    local -a result_cells=()
    local result_count=0  #to return no. of rows
    local where_enabled=0 where_index=-1  #flag of where and no. of column of condition
    local where_base_type="" where_operator="" where_value=""

    local -a table_list=()
    local -a operator_list=()
    local meta_path="" base_name="" choice="" col_type="" value=""
    local table_count=0 operator_count=0
    local pick_count=0 index=0 i=0 code=0
    local duplicate=0 selected_index=0

    # ----- Step 1: choose the table -----
    shopt -s nullglob
    for meta_path in "$db_path"/*.meta; do
        base_name="${meta_path##*/}"
        table_list+=("${base_name%.meta}")
    done
    shopt -u nullglob

    if [ "${#table_list[@]}" -eq 0 ]; then
        echo "Info: no tables found in this database."
        return 1
    fi

    echo
    echo "========== SELECT FROM TABLE =========="
    echo
    echo "Available Tables:"
    echo
    i=1
    for base_name in "${table_list[@]}"; do
        printf "%d. %s\n" "$i" "$base_name"
        i=$((i + 1))
    done
    echo

    table_count="${#table_list[@]}"
    while true; do
        IFS= read -r -p "Choose table number: " choice || { echo; echo "Cancelled."; return 1; }

        # Length is compared first, so a huge number never reaches arithmetic.
        if [[ ! "$choice" =~ ^[1-9][0-9]*$ ]] || [ "${#choice}" -gt "${#table_count}" ] || [ "$choice" -gt "$table_count" ]; then
            echo "Error: enter a number between 1 and $table_count."
            continue
        fi
        break
    done
    table_name="${table_list[$((choice - 1))]}"  # get the table from the list of tables to upload .meta .date files

    meta_file="$db_path/$table_name.meta"
    data_file="$db_path/$table_name.data"

    read_table_metadata || return 1

    if [[ ! -f "$data_file" || ! -r "$data_file" ]]; then
        echo "Error: cannot read table data file."
        return 1
    fi

    # ----- Step 2: choose the columns -----
    show_columns

    echo "Select columns:"
    echo
    echo "1. All columns (*)"
    echo "2. Specific columns"
    echo

    while true; do
        IFS= read -r -p "Choose: " choice || { echo; echo "Cancelled."; return 1; }

        case "$choice" in
            1)
                i=0
                while [ "$i" -lt "$column_count" ]; do
                    selected_indexes+=("$i")
                    i=$((i + 1))
                done
                break
                ;;
            2)
                while true; do
                    IFS= read -r -p "How many columns? (1-$column_count): " pick_count || { echo; echo "Cancelled."; return 1; }

                    if [[ ! "$pick_count" =~ ^[1-9][0-9]*$ ]] || [ "${#pick_count}" -gt "${#column_count}" ] || [ "$pick_count" -gt "$column_count" ]; then
                        echo "Error: enter a number between 1 and $column_count."
                        continue
                    fi
                    break
                done

                i=1
                while [ "$i" -le "$pick_count" ]; do
                    IFS= read -r -p "Choose column $i: " choice || { echo; echo "Cancelled."; return 1; }

                    if [[ ! "$choice" =~ ^[1-9][0-9]*$ ]] || [ "${#choice}" -gt "${#column_count}" ] || [ "$choice" -gt "$column_count" ]; then
                        echo "Error: enter a number between 1 and $column_count."
                        continue
                    fi

                    index=$((choice - 1))

                    # Padding with spaces makes this an exact match on whole numbers.
                    duplicate=0
                    for selected_index in "${selected_indexes[@]}"; do
                    	if [ "$selected_index" -eq "$index" ]; then
                    	     duplicate=1
                    	     break
                    	fi
                    done
                    
                    if [ "$duplicate" -eq 1 ]; then
                         echo "Error: column '${col_names[$index]}' is already selected."
                         continue
                    fi

                    selected_indexes+=("$index")
                    i=$((i + 1))
                done
                break
                ;;
            *)
                echo "Error: enter 1 or 2."
                ;;
        esac
    done

    # ----- Step 3: optional WHERE condition -----
    while true; do
        IFS= read -r -p "Apply WHERE condition? (y/n): " choice || { echo; echo "Cancelled."; return 1; }

        case "$(to_lower "$choice")" in
            y) where_enabled=1; break ;;
            n) break ;;
            *) echo "Error: please enter y or n." ;;
        esac
    done

    if [ "$where_enabled" -eq 1 ]; then
        show_columns
        while true; do
            IFS= read -r -p "Choose WHERE column number: " choice || { echo; echo "Cancelled."; return 1; }

            if [[ ! "$choice" =~ ^[1-9][0-9]*$ ]] || [ "${#choice}" -gt "${#column_count}" ] || [ "$choice" -gt "$column_count" ]; then
                echo "Error: enter a number between 1 and $column_count."
                continue
            fi
            break
        done

        where_index=$((choice - 1))
        col_type="${col_types[$where_index]}"
        where_base_type=$(to_lower "${col_type%%(*}")

        case "$where_base_type" in
            int)     
            	operator_list=("=" "!=" "<>" ">" ">=" "<" "<=" "IS NULL" "IS NOT NULL") 
            	;;
            varchar) 
            	operator_list=("=" "!=" "<>" "IS NULL" "IS NOT NULL") 
            	;;
            *)       
            	operator_list=("IS NULL" "IS NOT NULL") 
            	;;
        esac

        echo
        echo "Operators for '${col_names[$where_index]}':"
        echo
        i=0
        while [ "$i" -lt "${#operator_list[@]}" ]; do
            printf "%d. %s\n" $((i + 1)) "${operator_list[$i]}"
            i=$((i + 1))
        done
        echo

        operator_count="${#operator_list[@]}"
        while true; do
            IFS= read -r -p "Choose operator: " choice || { echo; echo "Cancelled."; return 1; }

            if [[ ! "$choice" =~ ^[1-9][0-9]*$ ]] || [ "${#choice}" -gt "${#operator_count}" ] || [ "$choice" -gt "$operator_count" ]; then
                echo "Error: enter a number between 1 and $operator_count."
                continue
            fi
            break
        done
        where_operator="${operator_list[$((choice - 1))]}"

        # <> means the same as !=
        if [[ "$where_operator" == "<>" ]]; then
            where_operator="!="
        fi

        # IS NULL / IS NOT NULL need no comparison value.
        if [[ "$where_operator" != "IS NULL" && "$where_operator" != "IS NOT NULL" ]]; then
            while true; do
                IFS= read -r -p "Enter value to compare: " value || { echo; echo "Cancelled."; return 1; }

                validate_value_by_type "$col_type" "$value"
                code=$?
                if [ "$code" -ne 0 ]; then
                    display_validation_error "value" "$code"
                    continue
                fi

                where_value="$value"
                break
            done
        fi
    fi

    # ----- Step 4: read the data and show the result -----
    _select_collect_rows

    if [ "$result_count" -eq 0 ]; then
        echo
        echo "No records found."
        return 0
    fi

    _select_print_result
    return 0
}

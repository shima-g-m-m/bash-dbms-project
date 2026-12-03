#!/bin/bash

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

# Returns 0 if the primary key value already exists in the data file,
# 1 if it does not. The value must be in stored (escaped) form.
check_primary_key() {
    local file_path="$1"
    local PK_index="$2"
    local new_PK_value="$3"
    local new_PK_lower line existing_PK
    local -a fields

    new_PK_lower=$(to_lower "$new_PK_value")

    if [[ ! -f "$file_path" || ! -r "$file_path" ]]; then
        return 2
    fi

    if [[ ! -s "$file_path" ]]
    then
        return 1
    fi

    while IFS= read -r line || [[ -n "$line" ]]; do
        # The extra '|' keeps an empty last field from being lost.
        IFS='|' read -r -a fields <<< "$line|"
        existing_PK="${fields[$PK_index]}"
        if [[ "$(to_lower "$existing_PK")" == "$new_PK_lower" ]]; then
            return 0
        fi
    done < "$file_path"

    return 1
}

# Asks for the value of one column until it is valid.
# Result is returned in the variable entered_value (stored form).
# Returns 1 only if input ends (Ctrl-D).
read_column_value() {
    local index="$1"
    local col_name="${col_names[$index]}"
    local col_type="${col_types[$index]}"
    local base_type=$(to_lower "${col_type%%(*}")
    local is_pk="${col_pk[$index]}"
    local input="" value="" escaped_value="" length=0 code=0

    while true; do
        IFS= read -r -p "Enter $col_name: " input || { echo; echo "Cancelled."; return 1; }

        if [[ -z "$input" ]]; then
            echo "Error: value cannot be empty (type NULL for no value)."
            continue
        fi

        if [[ "$input" == *"|"* ]]; then
            echo "Error: '|' is not allowed."
            continue
        fi


        if [[ "$(to_lower "$input")" == "null" ]]; then
            if [[ "$is_pk" == "true" ]]; then
                echo "Error: primary key cannot be NULL."
                continue
            fi
            entered_value='\N'
            return 0
        fi


        value="$input"
        if [[ "$base_type" == "varchar" ]]; then
            length=${#input}
            if [[ $length -ge 2 && "$input" == \"*\" ]]; then
                value="${input:1:$((length - 2))}"
            fi
        fi

        if [[ "$is_pk" == "true" && -z "$value" ]]; then
            echo "Error: primary key value cannot be empty."
            continue
        fi

        validate_value_by_type "$col_type" "$value"
        code=$?
        if [ "$code" -ne 0 ]; then
            display_validation_error "value" "$code"
            continue
        fi

        # Double every backslash (see the format notes at the top).
        escaped_value="${value//\\/\\\\}"

        if [[ "$is_pk" == "true" ]]; then
            if check_primary_key "$data_file" "$pk_index" "$escaped_value"; then
                echo "Error: Primary key value '$value' already exists."
                continue
            else
        	code=$?
        	if [[ $code -eq 2 ]]; then
            	    echo "Error: cannot read table data file."
            	    return 1
                fi
            fi
        fi

        entered_value="$escaped_value"
        return 0
    done
}

# Final check of the whole record before anything is written.

validate_record() {
    local pk_value="" code=0

    if [[ "${#record_values[@]}" -ne "$column_count" ]]; then
        echo "Error: invalid number of values."
        return 1
    fi

    if [ "$pk_index" -ge 0 ]; then
        pk_value="${record_values[$pk_index]}"
        if [[ "$pk_value" == '\N' ]]; then
            echo "Error: primary key cannot be NULL."
            return 1
        fi
        if check_primary_key "$data_file" "$pk_index" "$pk_value"; then
            echo "Error: Primary key value '$pk_value' already exists."
            return 1
        else
            code=$?
            if [[ $code -eq 2 ]]; then
                echo "Error: cannot read table data file."
                return 1
            fi
        fi
    fi


    return 0
}


# Appends the record as one line. The whole line is written by one printf.
save_record() {
    local line=""
    local i=0

    if [[ ! -w "$data_file" ]]; then
        echo "Error: cannot write to the table data file."
        return 1
    fi

    while [ "$i" -lt "$column_count" ]; do
        if [ "$i" -eq 0 ]; then
            line="${record_values[$i]}"
        else
            line="$line|${record_values[$i]}"
        fi
        i=$((i + 1))
    done

    printf '%s\n' "$line" >> "$data_file" || { echo "Error: failed to save the record."; return 1; }
    return 0
}

# Validates and saves the collected record.
complete_insert() {
    validate_record || return 1
    save_record || return 1
    echo
    echo "Record inserted successfully."
    return 0
}

insert_all() {
    local -a record_values=()
    local entered_value=""
    local i=0

    show_columns

    while [ "$i" -lt "$column_count" ]; do
        read_column_value "$i" || return 1
        record_values[$i]="$entered_value"
        i=$((i + 1))
    done

    complete_insert
}

insert_specific() {
    local -a record_values=()
    local -a selected_indexes=()
    local entered_value=""
    local selectable_count=0
    local choose_count=""
    local selection=""
    local index=0
    local i=0 j=1 k=0 duplicate=0

    show_columns

    selectable_count=$column_count
    if [[ $pk_index -ge 0 ]]; then
        ((selectable_count--))
    fi

    # Every column starts as actual NULL.
    while [ "$i" -lt "$column_count" ]; do
        record_values[$i]='\N'
        i=$((i + 1))
    done

    # Step 2: how many ordinary columns.
    if [ "$selectable_count" -eq 0 ]; then
        echo "This table has only a primary key. Only the primary key will be inserted."
        choose_count=0
    else
        while true; do
            if [ "$pk_index" -ge 0 ]; then
                IFS= read -r -p "Number of columns to insert (excluding Primary Key): " choose_count || { echo; echo "Cancelled."; return 1; }
            else
                IFS= read -r -p "Number of columns to insert: " choose_count || { echo; echo "Cancelled."; return 1; }
            fi

            if [[ ! "$choose_count" =~ ^[1-9][0-9]*$ ]]; then
                echo "Error: enter a positive integer."
                continue
            fi
            # Digit count is compared first so a huge number never reaches arithmetic.
            if [ "${#choose_count}" -gt "${#selectable_count}" ] || [ "$choose_count" -gt "$selectable_count" ]; then
                echo "Error: you can choose at most $selectable_count column(s)."
                continue
            fi
            break
        done
    fi

    # Step 3: choose each column by its displayed number.
    while [ "$j" -le "$choose_count" ]; do
        IFS= read -r -p "Choose column $j: " selection || { echo; echo "Cancelled."; return 1; }

        if [[ ! "$selection" =~ ^[1-9][0-9]*$ ]]; then
            echo "Error: enter a valid column number."
            continue
        fi
        if [ "${#selection}" -gt "${#column_count}" ] || [ "$selection" -gt "$column_count" ]; then
            echo "Error: column number must be between 1 and $column_count."
            continue
        fi

        index=$((selection - 1))

        if [ "$index" -eq "$pk_index" ]; then
            echo "Error: the primary key is added automatically and cannot be selected."
            continue
        fi

        duplicate=0
        k=0
        while [ "$k" -lt "${#selected_indexes[@]}" ]; do
            if [ "${selected_indexes[$k]}" -eq "$index" ]; then
                duplicate=1
                break
            fi
            k=$((k + 1))
        done
        if [ "$duplicate" -eq 1 ]; then
            echo "Error: column '${col_names[$index]}' is already selected."
            continue
        fi

        selected_indexes+=("$index")
        j=$((j + 1))
    done

    # Step 4: primary key first, then the selected columns in selection order.
    echo
    if [ "$pk_index" -ge 0 ]; then
        read_column_value "$pk_index" || return 1
        record_values[$pk_index]="$entered_value"
    fi

    k=0
    while [ "$k" -lt "${#selected_indexes[@]}" ]; do
        index="${selected_indexes[$k]}"
        read_column_value "$index" || return 1
        record_values[$index]="$entered_value"
        k=$((k + 1))
    done

    # Step 5: record_values is indexed by metadata position, so the order is correct.
    complete_insert
}

insert_record() {
    local db_path="${1:-${CURRENT_DB_PATH:-}}"
    if [[ -z "$db_path" || ! -d "$db_path" ]]; then
        echo "Error: valid database path is required."
        return 1
    fi

    local table_name="" real_name=""
    local meta_file="" data_file=""
    local column_count=0 pk_index=-1
    local -a col_names=()
    local -a col_types=()
    local -a col_pk=()

    if declare -F list_tables >/dev/null 2>&1; then
        list_tables "$db_path"
    else
        local -a _meta_files=()
        local _m="" _t=""
        shopt -s nullglob
        _meta_files=("$db_path"/*.meta)
        shopt -u nullglob
        if [[ "${#_meta_files[@]}" -eq 0 ]]; then
            echo "No tables found."
            return 1
        fi
        echo "Tables:"
        for _m in "${_meta_files[@]}"; do
            _t="${_m##*/}"
            _t="${_t%.meta}"
            printf '%s
' "$_t"
        done
    fi
    echo

    IFS= read -r -p "Table name: " table_name || { echo; echo "Cancelled."; return 1; }

    valid_name "$table_name" || return 1

    real_name=$(find_table "$db_path" "$table_name")
    if [[ $? -ne 0 ]]; then
        echo "Error: table '$table_name' does not exist."
        return 1
    fi
    table_name="$real_name"

    meta_file="$db_path/$table_name.meta"
    data_file="$db_path/$table_name.data"

    read_table_metadata || return 1

    local choice=""
    while true; do
        echo
        echo "========== INSERT =========="
        echo "1. Insert All"
        echo "2. Insert Specific"
        echo "3. Back"
        echo
        IFS= read -r -p "Choose an option: " choice || { echo; echo "Cancelled."; return 1; }

        case "$choice" in
            1) insert_all ;;
            2) insert_specific ;;
            3) return 0 ;;
            *) echo "Invalid choice, enter a number from 1 to 3." ;;
        esac
    done
}

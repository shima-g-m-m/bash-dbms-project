#!/bin/bash

create_table() {
    local db_path="${1:-${CURRENT_DB_PATH:-}}"
    if [[ -z "$db_path" || ! -d "$db_path" ]]; then
        echo "Error: valid database path is required."
        return 1
    fi

    local table_name=""
    while true; do
        IFS= read -r -p "Table name: " table_name || { echo; echo "Cancelled."; return 1; }
        table_name="${table_name#"${table_name%%[![:space:]]*}"}"
        table_name="${table_name%"${table_name##*[![:space:]]}"}"

        if declare -F valid_name >/dev/null 2>&1; then
            if ! valid_name "$table_name"; then
                continue
            fi
        elif [[ -z "$table_name" || ! "$table_name" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]]; then
            echo "Error: invalid table name."
            continue
        fi

        if [[ -e "$db_path/$table_name.meta" || -e "$db_path/$table_name.data" ]]; then
            echo "Error: table '$table_name' already exists."
            continue
        fi
        break
    done

    local col_count=""
    while true; do
        IFS= read -r -p "Number of columns: " col_count || { echo; echo "Cancelled."; return 1; }
        if [[ "$col_count" =~ ^[1-9][0-9]*$ ]]; then
            break
        fi
        echo "Error: enter a positive integer for column count."
    done

    local -a col_defs=()
    local -a seen_cols=()
    local i=1
    while [ "$i" -le "$col_count" ]; do
        local col_name=""
        while true; do
            IFS= read -r -p "Column $i name: " col_name || { echo; echo "Cancelled."; return 1; }
            if declare -F valid_name >/dev/null 2>&1; then
                valid_name "$col_name" || continue
            elif [[ -z "$col_name" || ! "$col_name" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]]; then
                echo "Error: invalid column name."
                continue
            fi

            local dup=0
            for existing in "${seen_cols[@]:-}"; do
                if [[ "$existing" == "$col_name" ]]; then
                    dup=1
                    break
                fi
            done
            if [ "$dup" -eq 1 ]; then
                echo "Error: duplicate column name '$col_name'."
                continue
            fi
            seen_cols+=("$col_name")
            break
        done

        local col_type=""
        while true; do
            IFS= read -r -p "Column $i type (int, boolean, varchar(N), decimal(P,S), text, date, datetime): " col_type || { echo; echo "Cancelled."; return 1; }
            col_type="${col_type#"${col_type%%[![:space:]]*}"}"
            col_type="${col_type%"${col_type##*[![:space:]]}"}"
            if [[ "$col_type" =~ ^(int|boolean|text|date|datetime)$ ]]; then
                break
            elif [[ "$col_type" =~ ^varchar\(([1-9][0-9]*)\)$ ]]; then
                break
            elif [[ "$col_type" =~ ^decimal\(([1-9][0-9]*),([0-9]+)\)$ ]]; then
                local dec_p="${BASH_REMATCH[1]}"
                local dec_s="${BASH_REMATCH[2]}"
                if [ "$dec_s" -le "$dec_p" ]; then
                    break
                fi
                echo "Error: decimal scale cannot exceed precision."
            else
                echo "Error: unsupported type '$col_type'."
            fi
            done
        col_defs+=("$col_name:$col_type")
        i=$((i + 1))
    done

    local pk_col=""
    while true; do
        IFS= read -r -p "Primary key column (optional, press Enter to skip): " pk_col || { echo; echo "Cancelled."; return 1; }
        if [[ -z "$pk_col" ]]; then
            break
        fi
        local found_pk=0
        for existing in "${seen_cols[@]}"; do
            if [[ "$existing" == "$pk_col" ]]; then
                found_pk=1
                break
            fi
        done
        if [ "$found_pk" -eq 1 ]; then
            break
        fi
        echo "Error: '$pk_col' is not one of the defined columns."
    done

    local meta_file="$db_path/$table_name.meta"
    local data_file="$db_path/$table_name.data"
    : > "$meta_file"
    : > "$data_file"

    for def in "${col_defs[@]}"; do
        local cname="${def%%:*}"
        local ctype="${def#*:}"
        local is_pk="false"
        if [[ -n "$pk_col" && "$cname" == "$pk_col" ]]; then
            is_pk="true"
        fi
        printf "%s:%s:pk=%s\n" "$cname" "$ctype" "$is_pk" >> "$meta_file"
    done

    echo "Table '$table_name' created successfully."
    return 0
}

list_tables() {
    local db_path="${1:-${CURRENT_DB_PATH:-}}"
    if [[ -z "$db_path" || ! -d "$db_path" ]]; then
        echo "Error: valid database path is required."
        return 1
    fi

    local -a tables=()
    local f base
    shopt -s nullglob
    for f in "$db_path"/*.meta "$db_path"/*.data; do
        base="${f##*/}"
        base="${base%.meta}"
        base="${base%.data}"
        local seen=0
        for t in "${tables[@]:-}"; do
            [[ "$t" == "$base" ]] && seen=1 && break
        done
        [[ "$seen" -eq 0 ]] && tables+=("$base")
    done
    shopt -u nullglob

    if [ "${#tables[@]}" -eq 0 ]; then
        echo "No tables found."
        return 0
    fi

    echo "Tables:"
    local t
    for t in "${tables[@]}"; do
        echo "  - $t"
    done
    return 0
}

drop_table() {
    local db_path="${1:-${CURRENT_DB_PATH:-}}"
    if [[ -z "$db_path" || ! -d "$db_path" ]]; then
        echo "Error: valid database path is required."
        return 1
    fi

    local table_name=""
    while true; do
        IFS= read -r -p "Table name to drop: " table_name || { echo; echo "Cancelled."; return 1; }
        table_name="${table_name#"${table_name%%[![:space:]]*}"}"
        table_name="${table_name%"${table_name##*[![:space:]]}"}"

        if [[ -z "$table_name" ]]; then
            echo "Error: table name cannot be empty."
            continue
        fi

        if [[ ! -e "$db_path/$table_name.meta" && ! -e "$db_path/$table_name.data" ]]; then
            echo "Error: table '$table_name' does not exist."
            continue
        fi
        break
    done

    local confirm=""
    IFS= read -r -p "Are you sure you want to drop '$table_name'? (y/N): " confirm || { echo; echo "Cancelled."; return 1; }
    case "${confirm,,}" in
        y|yes)
            rm -f "$db_path/$table_name.meta" "$db_path/$table_name.data"
            echo "Table '$table_name' dropped successfully."
            return 0
            ;;
        *)
            echo "Cancelled."
            return 1
            ;;
    esac
}

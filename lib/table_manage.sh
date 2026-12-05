#!/bin/bash

#-------table_manage.sh----------


# function to find table_name_exisitence
find_table() {
    local db_path table_query

    if [[ -d "${1:-}" ]]; then
        db_path="$1"
        table_query="${2:-}"
    else
        db_path="${CURRENT_DB_PATH:-}"
        table_query="${1:-}"
    fi

    [[ -n "$db_path" && -d "$db_path" && -n "$table_query" ]] || return 1

    local wanted file base base_lower
    wanted=$(to_lower "$table_query")

    for file in "$db_path"/*.meta "$db_path"/*.data; do
        [ -e "$file" ] || continue
        base="${file##*/}"
        base="${base%.meta}"
        base="${base%.data}"
        base_lower=$(to_lower "$base")

        if [ "$base_lower" = "$wanted" ]; then
            printf '%s\n' "$base"
            return 0
        fi
    done

    return 1
}

create_table() {
    local db_path="${1:-${CURRENT_DB_PATH:-}}"
    if [[ -z "$db_path" || ! -d "$db_path" ]]; then
        echo "Error: valid database path is required."
        return 1
    fi

    local table_name=""
    while true; do
        IFS= read -r -p "Table name: " table_name || { echo; echo "Cancelled."; return 1; }

        valid_name "$table_name" || continue
        table_name=$(to_lower "$table_name")

        if find_table "$db_path" "$table_name" > /dev/null; then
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
    local existing def
    while [ "$i" -le "$col_count" ]; do
        local col_name=""
        while true; do
            IFS= read -r -p "Column $i name: " col_name || { echo; echo "Cancelled."; return 1; }

            valid_name "$col_name" || continue
            col_name=$(to_lower "$col_name")

            local dup=0
            local col_lower
            col_lower=$(to_lower "$col_name")
            for existing in "${seen_cols[@]:-}"; do
                if [[ "$(to_lower "$existing")" == "$col_lower" ]]; then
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

        local col_type="" type_code=0
        while true; do
            IFS= read -r -p "Column $i type (int, varchar(N)): " col_type || { echo; echo "Cancelled."; return 1; }

            validate_datatype "$col_type"
            type_code=$?

            if [ "$type_code" -ne 0 ]; then
                display_validation_error "datatype" "$type_code"
                continue
            fi

            col_type=$(to_lower "$col_type")
            break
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
            if [[ "$(to_lower "$existing")" == "$(to_lower "$pk_col")" ]]; then
                found_pk=1
                pk_col="$existing"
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
    local array_name="${2:-}"

    if [[ -z "$db_path" || ! -d "$db_path" ]]; then
        echo "Error: valid database path is required."
        return 1
    fi

    local -a found_tables=()
    local f base t seen=0 i=0

    for f in "$db_path"/*.meta "$db_path"/*.data; do
        [[ -f "$f" ]] || continue

        base="${f##*/}"
        base="${base%.meta}"
        base="${base%.data}"

        seen=0

        for t in "${found_tables[@]}"; do
            if [[ "$(to_lower "$t")" == "$(to_lower "$base")" ]]; then
                seen=1
                break
            fi
        done

        if [[ "$seen" -eq 0 ]]; then
            found_tables+=("$base")
        fi
    done

    if [[ -n "$array_name" ]]; then
        local -n tables_ref="$array_name"
        tables_ref=("${found_tables[@]}")
        return 0
    fi

    if [[ "${#found_tables[@]}" -eq 0 ]]; then
        echo "Info: no tables found in this database."
        return 0
    fi

    echo
    echo "========== AVAILABLE TABLES =========="
    echo

    for t in "${found_tables[@]}"; do
        i=$((i + 1))
        printf "%d. %s\n" "$i" "$t"
    done

    echo
    return 0
}

drop_table() {
    local db_path="${1:-${CURRENT_DB_PATH:-}}"
    local preset_table="${2:-}"

    if [[ -z "$db_path" || ! -d "$db_path" ]]; then
        echo "Error: valid database path is required."
        return 1
    fi

    local table_name=""

    if ! select_table_from_db "$db_path" table_name "$preset_table"; then
        echo "Cancelled."
        return 1
    fi

    if [[ -n "$preset_table" ]]; then
        rm -f "$db_path/$table_name.meta" "$db_path/$table_name.data"
        echo "Table '$table_name' dropped successfully."
        return 0
    fi

    local confirm=""
    IFS= read -r -p "Are you sure you want to drop '$table_name'? (y/N): " confirm || {
        echo
        echo "Cancelled."
        return 1
    }

    case "$(to_lower "$confirm")" in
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

truncate_table() {
    local db_path="${1:-${CURRENT_DB_PATH:-}}"

    if [[ -z "$db_path" || ! -d "$db_path" ]]; then
        echo "Error: valid database path is required."
        return 1
    fi

    local table_name=""

    if ! select_table_from_db "$db_path" table_name; then
        echo "Cancelled."
        return 1
    fi

    local confirm=""
    IFS= read -r -p "Are you sure you want to truncate '$table_name'? (y/N): " confirm || {
        echo
        echo "Cancelled."
        return 1
    }

    case "$(to_lower "$confirm")" in
        y|yes)
            local data_file="$db_path/$table_name.data"

            if [[ ! -s "$data_file" ]]; then
                echo "Note: '$table_name' has no rows (it may already be empty or previously truncated), but you can still truncate it again."
            fi

            : > "$data_file"

            echo "Table '$table_name' truncated successfully."
            return 0
            ;;

        *)
            echo "Cancelled."
            return 1
            ;;
    esac
}

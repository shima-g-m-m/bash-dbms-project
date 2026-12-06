#!/bin/bash

#-------common.sh----------
#
# Shared Zenity helpers for the Bash DBMS GUI.

gui_info() {
    local msg="$1"
    local title="${2:-Bash DBMS}"

    zenity --info \
        --title="$title" \
        --width=360 \
        --text="$msg"
}

gui_warning() {
    local msg="$1"
    local title="${2:-Bash DBMS}"

    zenity --warning \
        --title="$title" \
        --width=360 \
        --text="$msg"
}

gui_error() {
    local msg="$1"
    local title="${2:-Bash DBMS}"

    zenity --error \
        --title="$title" \
        --width=360 \
        --text="$msg"
}

# Returns 0 if confirmed, 1 if cancelled/closed/no.
gui_confirm() {
    local msg="$1"
    local title="${2:-Bash DBMS}"

    zenity --question \
        --title="$title" \
        --width=380 \
        --text="$msg"
}

# Prints trimmed input on stdout and returns 0.
# Returns 1 when user cancels or closes the dialog.
gui_input() {
    local prompt="$1"
    local title="${2:-Bash DBMS}"
    local default_val="${3:-}"
    local val=""
    local status=0

    val=$(zenity --entry \
        --title="$title" \
        --width=380 \
        --text="$prompt" \
        --entry-text="$default_val")
    status=$?

    if [ "$status" -ne 0 ]; then
        return 1
    fi

    printf '%s' "$val"
    return 0
}
# helper to pass build table 
_gui_show_list() {
    local title="$1"
    local text="$2"
    local column_count="$3"
    shift 3

    local -a headers=("${@:1:column_count}")
    local -a cells=("${@:column_count + 1}")
    local -a zenity_args=()
    local idx

    for ((idx=0; idx<column_count; idx++)); do
        zenity_args+=(--column="${headers[$idx]}")
    done

    zenity --list \
        --title="$title" \
        --width=700 \
        --height=420 \
        --text="$text" \
        "${zenity_args[@]}" \
        "${cells[@]}" >/dev/null 2>&1
}
# flatten returned values to show
_gui_display_table() {
    local table_name="$1"
    local column_count="$2"
    shift 2

    local -a headers=("${@:1:column_count}")
    local -a table_rows=("${@:column_count + 1}")
    local -a cells=()
    local -a fields=()
    local row cell idx

    for row in "${table_rows[@]}"; do
        fields=()
        IFS='|' read -r -a fields <<< "$row|"

        for ((idx=0; idx<column_count; idx++)); do
            cell="${fields[$idx]:-}"
            [[ "$cell" == '\N' ]] && cell="NULL"
            cells+=("$cell")
        done
    done

    _gui_show_list "Table Preview: $table_name" \
        "Current records in '$table_name': ${#table_rows[@]}" \
        "$column_count" "${headers[@]}" "${cells[@]}"
}

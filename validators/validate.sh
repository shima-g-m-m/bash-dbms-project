#!/bin/bash

source "$(dirname "${BASH_SOURCE[0]}")/reserved_words.sh"

to_lower() {
    printf '%s' "$1" | tr 'A-Z' 'a-z'
}

# Returns 0 if valid, or 1-6 for the specific failure.

is_valid_identifier() {
    local name="$1"

    [ -z "$name" ] && return 1

    case "$name" in
        " "*|*" ") return 2 ;;
    esac

    case "$name" in
        *[[:space:]]*) return 3 ;;
    esac

    case "$name" in
        [A-Za-z]*) ;;
        *) return 4 ;;
    esac

    case "$name" in
        *[!A-Za-z0-9_]*) return 5 ;;
    esac

    [ ${#name} -gt 30 ] && return 6

    return 0
}

# 0 = IS reserved, 1 = not reserved.
is_reserved_word() {
    local lower word
    lower=$(to_lower "$1")

    for word in $RESERVED_WORDS; do
        [ "$lower" = "$word" ] && return 0
    done

    return 1
}

# 0 = exists (any letter case), 1 = not.
is_database_exists() {
    local lower dir dir_lower
    lower=$(to_lower "$1")

    for dir in "$2"/*; do
        if [ -d "$dir" ]; then
            dir_lower=$(to_lower "$(basename "$dir")")
            [ "$dir_lower" = "$lower" ] && return 0
        fi
    done

    return 1
}

# Combines all checks. 0 valid, 1-6 format, 7 reserved, 8 duplicate.
validate_db_name() {
    local code
    is_valid_identifier "$1"
    code=$?
    [ $code -ne 0 ] && return $code

    is_reserved_word "$1" && return 7
    is_database_exists "$1" "$2" && return 8

    return 0
}


valid_name() {
    local code
    is_valid_identifier "$1"
    code=$?

    if [ $code -eq 0 ] && is_reserved_word "$1"; then
        code=7
    fi

    case "$code" in
        0) return 0 ;;
        1) echo "Error: name cannot be empty." ;;
        2) echo "Error: name cannot start or end with spaces." ;;
        3) echo "Error: name cannot contain spaces." ;;
        4) echo "Error: name must start with an English letter (A-Z, a-z)." ;;
        5) echo "Error: only letters, numbers and underscores are allowed." ;;
        6) echo "Error: name is too long (maximum 30 characters)." ;;
        7) echo "Error: '$1' is a reserved word." ;;
    esac

    return 1
}

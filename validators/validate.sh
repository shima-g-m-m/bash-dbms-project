#!/bin/bash

#-------Validate.sh----------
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

    for word in "${RESERVED_WORDS[@]}" ; do
        [ "$lower" = "$word" ] && return 0
    done

    return 1
}

# 0 = exists (any letter case), 1 = not.
is_database_exists() {
    local lower dir dir_lower
    lower=$(to_lower "$1")

    for dir in "$2"/* "$2"/.[!.]* "$2"/..?*; do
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

# ----------------Datatypes Validation-----------------------------

MAX_VARCHAR_LENGTH=255

validate_int() {
    local value="$1"
    local digits

    if [[ -z "$value" ]]; then
        return 11 #   11 empty value
    fi

    if [[ ! "$value" =~ ^-?[0-9]+$ ]]; then
        return 12 #   12 invalid format (not an integer)
    fi

    digits="${value#-}"

    if [[ "$digits" =~ ^0[0-9]+$ || "$value" == "-0" ]]; then
        return 13 #   13 leading zero (or negative zero)
    fi

    # More than 10 digits is always out of range.
    if [[ ${#digits} -gt 10 ]]; then
        return 14 #   14 out of 32-bit range
    fi

    if [[ ${#digits} -eq 10 ]]; then
        if [[ "$value" == -* && "$digits" > "2147483648" ]]; then
            return 14
        fi
        if [[ "$value" != -* && "$digits" > "2147483647" ]]; then
            return 14
        fi
    fi

    return 0
}

#   0  valid (an empty string is valid)





validate_string() {
    local value="$1"
    local max_length="$2"

    if [[ ! "$max_length" =~ ^[1-9][0-9]*$ ]]; then
        return 21 #   21 max length is not a positive integer
    fi

    if [[ ${#max_length} -gt ${#MAX_VARCHAR_LENGTH} ]]; then
        return 25 #   25 max length is larger than MAX_VARCHAR_LENGTH
    fi

    if [[ $max_length -gt $MAX_VARCHAR_LENGTH ]]; then
        return 25 #   25 max length is larger than MAX_VARCHAR_LENGTH
    fi

    if [[ ${#value} -gt $max_length ]]; then
        return 22  #   22 value is longer than max length
    fi

    if [[ "$value" == *$'\t'* || "$value" == *$'\n'* || "$value" == *$'\r'* ]]; then
        return 23  #   23 value contains a tab or line break
    fi

    if [[ "$value" == *"|"* ]]; then
        return 24  #   24 value contains the '|' delimiter
    fi

    return 0
}

validate_datatype() {
    local definition="$1"
    local lower length code

    if [[ -z "$definition" ]]; then
        return 31  #   31 empty definition
    fi

    if [[ "$definition" == *[[:space:]]* ]]; then
        return 32  #   32 definition contains whitespace
    fi

    lower=$(to_lower "$definition")

    case "$lower" in
        int)
            return 0
            ;;
        varchar)
            return 36 # VARCHAR size is missing
            ;;
    esac

    if [[ "$lower" == varchar\(*\) ]]; then
        length="${lower#varchar(}"
        length="${length%)}"

        if [[ ! "$length" =~ ^[1-9][0-9]*$ ]]; then
            return 34 #   34 VARCHAR length is not a positive integer
        fi

        if [[ ${#length} -gt ${#MAX_VARCHAR_LENGTH} ]]; then
            return 35  #   35 VARCHAR length is larger than MAX_VARCHAR_LENGTH
        fi

        if [[ $length -gt $MAX_VARCHAR_LENGTH ]]; then
            return 35  #   35 VARCHAR length is larger than MAX_VARCHAR_LENGTH
        fi

        return 0
    fi


    return 33 #   33 unsupported or malformed datatype
}

validate_value_by_type() {
    local definition="$1"
    local value="$2"
    local lower length code

    validate_datatype "$definition"
    code=$?

    if [[ $code -ne 0 ]]; then
        return $code
    fi

    lower=$(to_lower "$definition")

    case "$lower" in
        int)
            validate_int "$value"
            return $?
            ;;
            
        varchar*)
            length="${lower#varchar(}"
            length="${length%)}"
            validate_string "$value" "$length"
            return $?
            ;;
    esac

    return 33
}
display_validation_error() {
    local type="$1"
    local code="$2"

    case "$type" in
        int)
            case "$code" in
                11) echo "Error: integer value cannot be empty." ;;
                12) echo "Error: invalid integer format." ;;
                13) echo "Error: leading zeros are not allowed in integers." ;;
                14) echo "Error: integer out of range (-2147483648 to 2147483647)." ;;
                *)  echo "Error: invalid integer (code $code)." ;;
            esac
            ;;
        string)
            case "$code" in
                21) echo "Error: maximum string length must be a positive integer." ;;
                22) echo "Error: string is longer than the allowed length." ;;
                23) echo "Error: string cannot contain tabs or line breaks." ;;
                24) echo "Error: string cannot contain the '|' character." ;;
                25) echo "Error: maximum string length cannot exceed $MAX_VARCHAR_LENGTH." ;;
                *)  echo "Error: invalid string (code $code)." ;;
            esac
            ;;
        datatype)
            case "$code" in
                31) echo "Error: datatype cannot be empty." ;;
                32) echo "Error: datatype cannot contain spaces." ;;
                33) echo "Error: unsupported datatype (use int, varchar(N))." ;;
                34) echo "Error: VARCHAR length must be a positive integer." ;;
                35) echo "Error: VARCHAR length cannot exceed $MAX_VARCHAR_LENGTH." ;;
                36) echo "Error: varchar requires a size (e.g. varchar(20))." ;;
                *)  echo "Error: invalid datatype (code $code)." ;;
            esac
            ;;
        value)
            case "$code" in
                11|12|13|14) display_validation_error "int" "$code" ;;
                21|22|23|24|25) display_validation_error "string" "$code" ;;
                31|32|33|34|35|36|37|38|39|40|43) display_validation_error "datatype" "$code" ;;
                *) echo "Error: invalid value (code $code)." ;;
            esac
            ;;
        *)
            echo "Error: unknown validation type '$type'."
            ;;
    esac
}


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
MAX_DECIMAL_PRECISION=65
MAX_DECIMAL_SCALE=30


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

# validate_boolean "value"
# Return codes: 0 valid (true/false/1/0, any case) | 41 empty | 42 invalid
validate_boolean() {
    local value="$1"
    local lower

    if [[ -z "$value" ]]; then
        return 41
    fi

    lower=$(to_lower "$value")

    case "$lower" in
        true|false|1|0) return 0 ;;
    esac

    return 42
}

# validate_decimal_params "precision" "scale"
# Checks a DECIMAL(p,s) definition. Return codes:
#   0 valid | 36 precision not positive integer | 37 precision above maximum
#   38 scale not non-negative integer | 39 scale exceeds precision
#   43 scale above maximum
validate_decimal_params() {
    local precision="$1"
    local scale="$2"

    if [[ ! "$precision" =~ ^[1-9][0-9]*$ ]]; then
        return 36
    fi

    if [[ ! "$scale" =~ ^(0|[1-9][0-9]*)$ ]]; then
        return 38
    fi

    if [[ ${#precision} -gt ${#MAX_DECIMAL_PRECISION} ]]; then
        return 37
    fi

    if [[ $precision -gt $MAX_DECIMAL_PRECISION ]]; then
        return 37
    fi

    if [[ ${#scale} -gt ${#precision} ]]; then
        return 39
    fi

    if [[ $scale -gt $precision ]]; then
        return 39
    fi

    if [[ $scale -gt $MAX_DECIMAL_SCALE ]]; then
        return 43
    fi

    return 0
}

# validate_decimal "value" "precision" "scale"
# Return codes: 0 valid | 51 empty | 52 bad format | 53 leading/negative zero
#   54 too many integer digits | 55 too many fractional digits
#   (36-39, 43 if precision/scale themselves are invalid)
validate_decimal() {
    local value="$1"
    local precision="$2"
    local scale="$3"
    local decimal_pattern='^-?[0-9]+(\.[0-9]+)?$'
    local number int_part frac_part int_digits max_int_digits code

    validate_decimal_params "$precision" "$scale"
    code=$?
    if [[ $code -ne 0 ]]; then
        return $code
    fi

    if [[ -z "$value" ]]; then
        return 51
    fi

    if [[ ! "$value" =~ $decimal_pattern ]]; then
        return 52
    fi

    number="${value#-}"
    int_part="${number%%.*}"
    frac_part=""
    if [[ "$number" == *.* ]]; then
        frac_part="${number#*.}"
    fi

    if [[ "$int_part" =~ ^0[0-9]+$ ]]; then
        return 53
    fi

    if [[ "$value" == -* && "$int_part" == "0" && ! "$frac_part" =~ [1-9] ]]; then
        return 53
    fi

    # A lone integer part "0" counts as zero digits.
    int_digits=${#int_part}
    if [[ "$int_part" == "0" ]]; then
        int_digits=0
    fi

    max_int_digits=$((precision - scale))

    if [[ $int_digits -gt $max_int_digits ]]; then
        return 54
    fi

    if [[ ${#frac_part} -gt $scale ]]; then
        return 55
    fi

    return 0
}

# validate_text "value"
# Return codes: 0 valid (empty is valid, no length limit) | 61 tab/line break | 62 contains '|'
validate_text() {
    local value="$1"

    if [[ "$value" == *$'\t'* || "$value" == *$'\n'* || "$value" == *$'\r'* ]]; then
        return 61
    fi

    if [[ "$value" == *"|"* ]]; then
        return 62
    fi

    return 0
}

# validate_date "value"   (format YYYY-MM-DD)
# Return codes: 0 valid | 71 empty | 72 bad format | 73 invalid month
#   74 invalid day | 75 year outside 1000-9999
validate_date() {
    local value="$1"
    local date_pattern='^[0-9]{4}-[0-9]{2}-[0-9]{2}$'
    local year month day max_day

    if [[ -z "$value" ]]; then
        return 71
    fi

    if [[ ! "$value" =~ $date_pattern ]]; then
        return 72
    fi

    # 10# stops values like 08 and 09 from being read as octal.
    year=$((10#${value:0:4}))
    month=$((10#${value:5:2}))
    day=$((10#${value:8:2}))

    if [[ $year -lt 1000 ]]; then
        return 75
    fi

    if [[ $month -lt 1 || $month -gt 12 ]]; then
        return 73
    fi

    case "$month" in
        1|3|5|7|8|10|12) max_day=31 ;;
        4|6|9|11)        max_day=30 ;;
        2)
            if [[ $((year % 400)) -eq 0 ]] || [[ $((year % 4)) -eq 0 && $((year % 100)) -ne 0 ]]; then
                max_day=29
            else
                max_day=28
            fi
            ;;
    esac

    if [[ $day -lt 1 || $day -gt $max_day ]]; then
        return 74
    fi

    return 0
}

# validate_datetime "value"   (format YYYY-MM-DD HH:MM:SS)
# Return codes: 0 valid | 81 empty | 82 bad format | 83 invalid hour
#   84 invalid minute | 85 invalid second | 72-75 date-part errors (from validate_date)
validate_datetime() {
    local value="$1"
    local datetime_pattern='^[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}:[0-9]{2}$'
    local hour minute second code

    if [[ -z "$value" ]]; then
        return 81
    fi

    if [[ ! "$value" =~ $datetime_pattern ]]; then
        return 82
    fi

    validate_date "${value:0:10}"
    code=$?
    if [[ $code -ne 0 ]]; then
        return $code
    fi

    hour=$((10#${value:11:2}))
    minute=$((10#${value:14:2}))
    second=$((10#${value:17:2}))

    if [[ $hour -gt 23 ]]; then
        return 83
    fi

    if [[ $minute -gt 59 ]]; then
        return 84
    fi

    if [[ $second -gt 59 ]]; then
        return 85
    fi

    return 0
}


validate_datatype() {
    local definition="$1"
    local lower length inner precision scale code

    if [[ -z "$definition" ]]; then
        return 31  #   31 empty definition
    fi

    if [[ "$definition" == *[[:space:]]* ]]; then
        return 32  #   32 definition contains whitespace
    fi

    lower=$(to_lower "$definition")

    case "$lower" in
        int|boolean|text|date|datetime)
            return 0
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

    if [[ "$lower" == decimal\(*\) ]]; then
        inner="${lower#decimal(}"
        inner="${inner%)}"

        # Exactly one comma is required: decimal(p,s)
        if [[ "$inner" != *,* ]]; then
            return 40  #   40 malformed decimal definition
        fi

        precision="${inner%%,*}"
        scale="${inner#*,}"

        if [[ "$scale" == *,* ]]; then
            return 40
        fi

        validate_decimal_params "$precision" "$scale"
        code=$?
        return $code   #   36-39, 43 or 0
    fi

    return 33 #   33 unsupported or malformed datatype
}

validate_value_by_type() {
    local definition="$1"
    local value="$2"
    local lower length inner precision scale code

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
        boolean)
            validate_boolean "$value"
            return $?
            ;;
        text)
            validate_text "$value"
            return $?
            ;;
        date)
            validate_date "$value"
            return $?
            ;;
        datetime)
            validate_datetime "$value"
            return $?
            ;;
        varchar*)
            length="${lower#varchar(}"
            length="${length%)}"
            validate_string "$value" "$length"
            return $?
            ;;
        decimal*)
            inner="${lower#decimal(}"
            inner="${inner%)}"
            precision="${inner%%,*}"
            scale="${inner#*,}"
            validate_decimal "$value" "$precision" "$scale"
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
                33) echo "Error: unsupported datatype (use int, boolean, varchar(N), decimal(P,S), text, date or datetime)." ;;
                34) echo "Error: VARCHAR length must be a positive integer." ;;
                35) echo "Error: VARCHAR length cannot exceed $MAX_VARCHAR_LENGTH." ;;
                36) echo "Error: DECIMAL precision must be a positive integer." ;;
                37) echo "Error: DECIMAL precision cannot exceed $MAX_DECIMAL_PRECISION." ;;
                38) echo "Error: DECIMAL scale must be a non-negative integer." ;;
                39) echo "Error: DECIMAL scale cannot exceed precision." ;;
                40) echo "Error: malformed DECIMAL definition (use decimal(P,S))." ;;
                43) echo "Error: DECIMAL scale cannot exceed $MAX_DECIMAL_SCALE." ;;
                *)  echo "Error: invalid datatype (code $code)." ;;
            esac
            ;;
        boolean)
            case "$code" in
                41) echo "Error: boolean value cannot be empty." ;;
                42) echo "Error: boolean must be true, false, 1 or 0." ;;
                *)  echo "Error: invalid boolean (code $code)." ;;
            esac
            ;;
        decimal)
            case "$code" in
                51) echo "Error: decimal value cannot be empty." ;;
                52) echo "Error: invalid decimal format." ;;
                53) echo "Error: leading zeros and negative zero are not allowed in decimals." ;;
                54) echo "Error: too many digits before the decimal point." ;;
                55) echo "Error: too many digits after the decimal point." ;;
                36|37|38|39|40|43) display_validation_error "datatype" "$code" ;;
                *)  echo "Error: invalid decimal (code $code)." ;;
            esac
            ;;
        text)
            case "$code" in
                61) echo "Error: text cannot contain tabs or line breaks." ;;
                62) echo "Error: text cannot contain the '|' character." ;;
                *)  echo "Error: invalid text (code $code)." ;;
            esac
            ;;
        date)
            case "$code" in
                71) echo "Error: date cannot be empty." ;;
                72) echo "Error: invalid date format (use YYYY-MM-DD)." ;;
                73) echo "Error: invalid month (1-12)." ;;
                74) echo "Error: invalid day for this month and year." ;;
                75) echo "Error: year must be between 1000 and 9999." ;;
                *)  echo "Error: invalid date (code $code)." ;;
            esac
            ;;
        datetime)
            case "$code" in
                81) echo "Error: datetime cannot be empty." ;;
                82) echo "Error: invalid datetime format (use YYYY-MM-DD HH:MM:SS)." ;;
                83) echo "Error: invalid hour (00-23)." ;;
                84) echo "Error: invalid minute (00-59)." ;;
                85) echo "Error: invalid second (00-59)." ;;
                71|72|73|74|75) display_validation_error "date" "$code" ;;
                *)  echo "Error: invalid datetime (code $code)." ;;
            esac
            ;;
        value)
            case "$code" in
                11|12|13|14) display_validation_error "int" "$code" ;;
                21|22|23|24|25) display_validation_error "string" "$code" ;;
                31|32|33|34|35|36|37|38|39|40|43) display_validation_error "datatype" "$code" ;;
                41|42) display_validation_error "boolean" "$code" ;;
                51|52|53|54|55) display_validation_error "decimal" "$code" ;;
                61|62) display_validation_error "text" "$code" ;;
                71|72|73|74|75) display_validation_error "date" "$code" ;;
                81|82|83|84|85) display_validation_error "datetime" "$code" ;;
                *) echo "Error: invalid value (code $code)." ;;
            esac
            ;;
        *)
            echo "Error: unknown validation type '$type'."
            ;;
    esac
}


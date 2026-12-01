#!/bin/bash

valid_name() {
  local name="$1"
  if [ -z "$name" ]; then
    echo "Error: name cannot be empty."
    return 1
  fi
  if [ "${#name}" -gt 64 ]; then
    echo "Error: name cannot exceed 64 characters."
    return 1
  fi
  if [[ "$name" =~ ^[0-9]+$ ]]; then
    echo "Error: name cannot contain only digits."
    return 1
  fi
  if [[ ! "$name" =~ ^[A-Za-z0-9_$]+$ ]]; then
    echo "Error: name may only contain letters, digits, _ and $."
    return 1
  fi
  if _is_reserved "$name"; then
    echo "Error: '$name' is a reserved word."
    return 1
  fi
  return 0
}
_is_reserved() {
  local low
  low=$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')
  case "$low" in
    select|insert|update|delete|from|where|table|database|create|drop|alter|index|key|primary|into|values|set|and|or|not|null|true|false|order|group|by|having|limit|join|on|as|distinct|union|exists|in|like|between|is|case|when|then|else|end|show|use|describe|desc|asc|int|integer|varchar|text|date|datetime|decimal|boolean)
      return 0 ;;
    *) return 1 ;;
  esac
}

validate_int() {
  local val="$1"
  if [ -z "$val" ]; then
    echo "Error: int value cannot be empty."
    return 1
  fi
  if [[ ! "$val" =~ ^-?[0-9]+$ ]]; then
    echo "Error: invalid integer format."
    return 1
  fi
  if [[ "$val" =~ ^0[0-9]+$ || "$val" =~ ^-0 ]]; then
    echo "Error: leading zeros are not allowed in int."
    return 1
  fi
  if [ "$val" -lt -2147483648 ] || [ "$val" -gt 2147483647 ]; then
    echo "Error: int out of range (-2147483648..2147483647)."
    return 1
  fi
  return 0
}

validate_boolean() {
  local val="$1"
  if [ -z "$val" ]; then
    echo "Error: boolean value cannot be empty."
    return 1
  fi
  case "$val" in
    0|1|true|false)
      return 0
      ;;
    *)
      echo "Error: boolean must be 0, 1, true, or false."
      return 1
      ;;
  esac
}

validate_varchar() {
  local val="$1" max_len="$2"
  if [ -z "$max_len" ] || [[ ! "$max_len" =~ ^[1-9][0-9]*$ ]]; then
    echo "Error: varchar max length must be a positive integer."
    return 1
  fi
  if [ "${#val}" -gt "$max_len" ]; then
    echo "Error: varchar length exceeds maximum ($max_len)."
    return 1
  fi
  if [[ "$val" == *$'\t'* || "$val" == *$'\n'* || "$val" == *$'\r'* ]]; then
    echo "Error: varchar cannot contain tabs or line breaks."
    return 1
  fi
  return 0
}

validate_decimal() {
  local val="$1" precision="$2" scale="$3"
  if [ -z "$val" ]; then
    echo "Error: decimal value cannot be empty."
    return 1
  fi
  if [[ ! "$val" =~ ^-?(0|[1-9][0-9]*)(\.[0-9]+)?$ ]]; then
    echo "Error: invalid decimal format."
    return 1
  fi
  if [ -n "$precision" ] || [ -n "$scale" ]; then
    if [[ ! "$precision" =~ ^[1-9][0-9]*$ ]] || [[ ! "$scale" =~ ^[0-9]+$ ]] || [ "$scale" -gt "$precision" ]; then
      echo "Error: invalid decimal precision or scale."
      return 1
    fi
    local unsigned="${val#-}"
    local int_part="${unsigned%%.*}"
    local frac_part=""
    if [[ "$unsigned" == *.* ]]; then
      frac_part="${unsigned#*.}"
    fi
    if [ "${#frac_part}" -gt "$scale" ]; then
      echo "Error: decimal scale exceeds maximum ($scale)."
      return 1
    fi
    local total_digits=$(( ${#int_part} + ${#frac_part} ))
    if [ "$total_digits" -gt "$precision" ]; then
      echo "Error: decimal precision exceeds maximum ($precision)."
      return 1
    fi
  fi
  return 0
}

validate_datetime() {
  local val="$1"
  if [ -z "$val" ]; then
    echo "Error: datetime value cannot be empty."
    return 1
  fi
  if [[ ! "$val" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}\ [0-9]{2}:[0-9]{2}:[0-9]{2}$ ]]; then
    echo "Error: datetime must be in YYYY-MM-DD HH:MM:SS format."
    return 1
  fi
  if ! date -d "$val" +%Y-%m-%d\ %H:%M:%S >/dev/null 2>&1; then
    echo "Error: invalid calendar date or time."
    return 1
  fi
  return 0
}

validate_datetime() {
  local val="$1"
  if [ -z "$val" ]; then
    echo "Error: datetime value cannot be empty."
    return 1
  fi
  if [[ ! "$val" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}\ [0-9]{2}:[0-9]{2}:[0-9]{2}$ ]]; then
    echo "Error: datetime must be in YYYY-MM-DD HH:MM:SS format."
    return 1
  fi
  if ! date -d "$val" +%Y-%m-%d\ %H:%M:%S >/dev/null 2>&1; then
    echo "Error: invalid calendar date or time."
    return 1
  fi
  return 0
}

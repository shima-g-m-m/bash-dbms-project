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

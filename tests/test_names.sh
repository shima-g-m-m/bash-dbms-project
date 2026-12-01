#!/bin/bash
source lib/validate.sh
pass=0
fail=0
run_case() {
  local exp="$1" val="$2" rc
  (valid_name "$val" >/dev/null 2>&1)
  rc=$?
  [ "$rc" -eq "$exp" ] && pass=$((pass + 1)) || fail=$((fail + 1))
}
run_case 0 "users"; run_case 0 "user_1"; run_case 0 "col$1"; run_case 0 "_priv"
run_case 0 "my_var"; run_case 0 "UsersTable"; run_case 0 "a1b2c3"; run_case 0 "x_y_z"
run_case 0 "col_99$"; run_case 0 "$(printf 'a%.0s' {1..64})"
run_case 1 ""; run_case 1 "$(printf 'a%.0s' {1..65})"; run_case 1 "123"; run_case 1 "0"
run_case 1 "bad name"; run_case 1 "bad-name"; run_case 1 "bad.name"; run_case 1 "bad@name"
run_case 1 "select"; run_case 1 "SELECT"; run_case 1 "table"; run_case 1 "Database"
run_case 1 "primary"
echo "Passed: $pass Failed: $fail"
[ "$fail" -eq 0 ]

#!/bin/sh
# Runs the analyzer on made-up logs and checks return codes and reports.
cd "$(dirname "$0")/.." || exit 1
out=$(mktemp -d)
trap 'rm -rf "$out"' EXIT
failed=0

# check NAME WANTED-RC LOG
check() {
    sh run.sh "$3" "$out/$1.txt" >"$out/$1.log" 2>&1
    rc=$?
    if [ "$rc" -ne "$2" ]; then
        echo "FAIL $1: return code $rc, wanted $2"
        cat "$out/$1.log"
        failed=1
    elif [ -f "tests/expected/$1.txt" ] &&
         ! diff -u "tests/expected/$1.txt" "$out/$1.txt"; then
        echo "FAIL $1: report is different"
        failed=1
    else
        echo "PASS $1"
    fi
}

check clean   0 tests/logs/clean.txt
check mixed   4 tests/logs/mixed.txt
check unknown 8 tests/logs/unknown.txt

: >"$out/empty-input"
check empty-log 0 "$out/empty-input"
check missing-log 16 tests/logs/no-such-file.txt

ABNDTAB=$out/no-such-table
export ABNDTAB
check missing-table 16 tests/logs/clean.txt

echo 'S0C7  X WRONG TYPE' >"$out/bad-table"
ABNDTAB=$out/bad-table
check bad-table 16 tests/logs/clean.txt

exit "$failed"

#!/bin/sh
# Compile (if needed) and run the analyzer on a PC.
# Usage: sh run.sh JOBLOG [REPORT]
cd_home=$(cd "$(dirname "$0")" && pwd)
log=$1
report=${2:-report.txt}

if [ -z "$log" ]; then
    echo "Usage: sh run.sh JOBLOG [REPORT]" >&2
    exit 16
fi

bin="$cd_home/bin/abndanlz"
src="$cd_home/src/ABNDANLZ.cbl"
if [ ! -x "$bin" ] || [ "$src" -nt "$bin" ]; then
    mkdir -p "$cd_home/bin"
    cobc -x -std=ibm -Wall -o "$bin" "$src" || exit 16
fi

# GnuCOBOL finds each file through DD_name, like a DD statement in JCL.
DD_JOBLOG=$log \
DD_ABNDTAB=${ABNDTAB:-$cd_home/data/abndtab.txt} \
DD_REPORT1=$report \
"$bin"
rc=$?
[ "$rc" -lt 16 ] && cat "$report"
exit "$rc"

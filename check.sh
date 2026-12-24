#!/bin/sh
# Offline source checks only. Do not build images or touch host units.
set -eu
cd "$(dirname "$0")"
sh -n check.sh
for file in deploy/*.sh; do
    test -x "$file"
    bash -n "$file"
done
out=$(mktemp -d)
trap 'rm -rf -- "$out"' EXIT
cc -std=c11 -Wall -Wextra -Werror -O2 -fPIC -shared -Wl,-z,relro,-z,now,-z,defs \
   -o "$out/ubv-nfs.so" deploy/ubv-nfs.c -ldl
python3 -B tests/test_source.py

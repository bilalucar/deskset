#!/bin/zsh
# Verifies every L("key") used in Sources/ exists in each language, and that
# languages don't drift apart. Run in CI and before releases.
set -euo pipefail
export LC_ALL=C

PROJECT_DIR="${0:A:h:h}"
cd "$PROJECT_DIR"

used=$(grep -rhoE 'L\(\s*"[a-zA-Z0-9_.]+"' Sources/Deskset | sed -E 's/L\(\s*"([^"]+)"/\1/' | sort -u)
# Multi-line calls: L(\n "key"
used_multiline=$(perl -0777 -ne 'while (/\bL\(\s*\n\s*"([a-zA-Z0-9_.]+)"/g) { print "$1\n" }' Sources/Deskset/**/*.swift | sort -u)
used=$(printf '%s\n%s\n' "$used" "$used_multiline" | sed '/^$/d' | sort -u)

exit_code=0
for lang in Resources/*.lproj; do
    file="$lang/Localizable.strings"
    defined=$(plutil -convert json -o - "$file" | python3 -c 'import json,sys; print("\n".join(sorted(json.load(sys.stdin))))')
    missing=$(comm -23 <(print -r -- "$used") <(print -r -- "$defined"))
    unused=$(comm -13 <(print -r -- "$used") <(print -r -- "$defined"))
    if [[ -n "$missing" ]]; then
        print -u2 "FAIL: $file is missing:"; print -u2 -- "$missing"; exit_code=1
    fi
    if [[ -n "$unused" ]]; then
        print "WARN: $file has unused keys:"; print -- "$unused"
    fi
done

if (( exit_code == 0 )); then
    print "PASS: $(print -r -- "$used" | wc -l | tr -d ' ') keys present in all languages."
fi
exit $exit_code

#!/bin/zsh
# Fails when a key's format specifiers (%@, %ld, %1$@ …) differ between
# languages, or when a .stringsdict plural entry doesn't take the same
# arguments as the key's fallback in Localizable.strings. A mismatch would
# crash or print the wrong value at runtime. Run in CI next to
# check-localizations.sh.
set -euo pipefail

PROJECT_DIR="${0:A:h:h}"
cd "$PROJECT_DIR"

exec python3 -I - Resources <<'PY'
import glob, os, plistlib, re, subprocess, json, sys

SPEC = re.compile(
    r"%(?:(\d+)\$)?(#@[A-Za-z0-9_]+@|[-+ #0']*\d*(?:\.\d+)?(?:hh|h|ll|l|q|z|t|j|L)?[@dDiuUxXoOfeEgGcCsSpaAF%])"
)

def specifiers(value, variables=None):
    """Returns {position: type} for a format string. Plural variables
    (%#@name@) are expanded through `variables`."""
    found, next_pos = {}, 1
    for m in SPEC.finditer(value):
        pos, conv = m.group(1), m.group(2)
        if conv == "%":
            continue
        if conv.startswith("#@"):
            name = conv[2:-1]
            rule = (variables or {}).get(name, {})
            kind = rule.get("NSStringFormatValueTypeKey", "?")
            p = int(pos) if pos else next_pos
            found.setdefault(p, set()).add(kind)
            # Variants may only use this argument (or others already listed).
            for variant, text in rule.items():
                if variant.startswith("NSString"):
                    continue
                for vp, vk in specifiers(text).items():
                    # An unnumbered %ld in a variant refers to the variable's own argument.
                    target = p if vp == 1 and not re.search(r"%\d+\$", text) else vp
                    found.setdefault(target, set()).update(vk)
            next_pos = p + 1
            continue
        p = int(pos) if pos else next_pos
        found.setdefault(p, set()).add(re.sub(r"^[-+ #0']*\d*(?:\.\d+)?", "", conv))
        next_pos = p + 1
    return {p: frozenset(k) for p, k in found.items()}

def load(path):
    out = subprocess.run(["plutil", "-convert", "json", "-o", "-", path], capture_output=True, check=True)
    return json.loads(out.stdout)

def norm(spec):
    # %d/%ld/%i are all integers; %@ is an object.
    return {p: frozenset({"int" if k.endswith(("d", "i")) else k for k in ks}) for p, ks in spec.items()}

def fmt(spec):
    return ", ".join(f"{p}:{'/'.join(sorted(k))}" for p, k in sorted(spec.items())) or "none"

root = sys.argv[1]
langs = sorted(glob.glob(os.path.join(root, "*.lproj")))
strings = {os.path.basename(l): load(os.path.join(l, "Localizable.strings")) for l in langs}
base = "en.lproj" if "en.lproj" in strings else next(iter(strings))
failures = []

for lang, table in strings.items():
    if lang == base:
        continue
    for key, value in table.items():
        if key not in strings[base]:
            continue
        a, b = norm(specifiers(strings[base][key])), norm(specifiers(value))
        if a != b:
            failures.append(f"{lang}/{key}: {fmt(b)} but {base} has {fmt(a)}")

for lang in langs:
    path = os.path.join(lang, "Localizable.stringsdict")
    if not os.path.exists(path):
        continue
    name = os.path.basename(lang)
    with open(path, "rb") as f:
        plurals = plistlib.load(f)
    for key, entry in plurals.items():
        fallback = strings[name].get(key)
        if fallback is None:
            failures.append(f"{name}/Localizable.stringsdict/{key}: key missing from Localizable.strings")
            continue
        a = norm(specifiers(fallback))
        b = norm(specifiers(entry["NSStringLocalizedFormatKey"], entry))
        if a != b:
            failures.append(f"{name}/Localizable.stringsdict/{key}: {fmt(b)} but Localizable.strings has {fmt(a)}")

if failures:
    print("FAIL: format specifiers differ:", file=sys.stderr)
    print("\n".join(failures), file=sys.stderr)
    sys.exit(1)
print(f"PASS: format specifiers match across {', '.join(strings)} and plural rules.")
PY

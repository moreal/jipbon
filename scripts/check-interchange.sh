#!/usr/bin/env bash
set -u

shopt -s nullglob

root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
schema="$root/docs/interchange/house.schema.json"
examples=("$root"/docs/interchange/examples/*.house.json)

if [[ ! -f "$schema" ]]; then
    printf 'missing schema: %s\n' "$schema" >&2
    exit 1
fi

if ((${#examples[@]} == 0)); then
    printf 'no examples found in %s\n' "$root/docs/interchange/examples" >&2
    exit 1
fi

status=0
output="$(
    uv run --quiet --with jsonschema python - "$schema" "${examples[@]}" <<'PY'
import json
import sys

from jsonschema import Draft202012Validator

schema_path, *document_paths = sys.argv[1:]
with open(schema_path, encoding="utf-8") as handle:
    schema = json.load(handle)

Draft202012Validator.check_schema(schema)
validator = Draft202012Validator(schema, format_checker=Draft202012Validator.FORMAT_CHECKER)

failed = False
for document_path in document_paths:
    try:
        with open(document_path, encoding="utf-8") as handle:
            document = json.load(handle)
    except json.JSONDecodeError as error:
        failed = True
        print(f"{document_path}: not valid JSON: {error}")
        continue

    errors = sorted(validator.iter_errors(document), key=lambda item: list(item.absolute_path))
    if errors:
        failed = True
        for error in errors:
            location = "/".join(str(part) for part in error.absolute_path) or "<root>"
            print(f"{document_path}: {location}: {error.message}")

sys.exit(1 if failed else 0)
PY
)" || status=$?

if ((status != 0)); then
    printf '%s\n' "$output" >&2
    exit 1
fi

# The reference reader is a second implementation of the format, written from SPEC.md alone.
# Draw every example with it and compare that drawing with the plan the app wrote: a difference
# means the specification does not determine the drawing.
work="$(mktemp -d "${TMPDIR:-/tmp}/interchange.XXXXXX")"
trap 'rm -rf "$work"' EXIT

for example in "${examples[@]}"; do
    name="$(basename "$example" .house.json)"
    plan="${example%.house.json}.plan.svg"
    drawing="$work/$name.svg"

    if [[ ! -f "$plan" ]]; then
        printf 'missing plan for %s: %s\n' "$example" "$plan" >&2
        status=1
        continue
    fi

    if ! python3 "$root/tools/house2svg.py" "$example" >"$drawing"; then
        printf 'reference reader failed for %s\n' "$example" >&2
        status=1
        continue
    fi

    if ! python3 "$root/tools/compare_plan_svg.py" "$drawing" "$plan"; then
        printf 'plan mismatch: %s against %s\n' "$example" "$plan" >&2
        status=1
    fi
done

if ((status != 0)); then
    exit 1
fi

printf 'interchange check passed\n'

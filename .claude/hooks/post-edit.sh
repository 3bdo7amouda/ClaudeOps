#!/usr/bin/env bash
# Runs after Write/Edit tool calls. Validates the changed file by type.
# The edit has already happened, so nothing is blocked here. On a problem it
# exits 2, because that is how a PostToolUse hook shows its stderr to Claude.

set -uo pipefail

INPUT=$(cat)

FILE=$(echo "$INPUT" | python3 -c "
import json, sys
d = json.load(sys.stdin)
inp = d.get('tool_input', {})
print(inp.get('file_path', ''))
" 2>/dev/null || true)

[[ -z "$FILE" || ! -f "$FILE" ]] && exit 0

report() {
  echo "[hook] $1 in $FILE:" >&2
  echo "$2" >&2
  exit 2
}

case "$FILE" in
  *.tf)
    if command -v terraform &>/dev/null; then
      OUT=$(terraform fmt "$FILE" 2>&1 >/dev/null) || report "Terraform syntax error" "$OUT"
      # validate needs an initialized directory
      DIR=$(dirname "$FILE")
      if [[ -d "$DIR/.terraform" ]]; then
        OUT=$(cd "$DIR" && terraform validate -no-color 2>&1) || report "Terraform validation error" "$OUT"
      fi
    fi
    ;;
  *.py)
    if command -v python3 &>/dev/null; then
      OUT=$(python3 -m py_compile "$FILE" 2>&1) || report "Python syntax error" "$OUT"
    fi
    ;;
  *.yaml|*.yml)
    # Skipped when PyYAML is not installed
    if python3 -c "import yaml" &>/dev/null; then
      OUT=$(python3 -c "import yaml, sys; list(yaml.safe_load_all(open(sys.argv[1])))" "$FILE" 2>&1) || report "YAML parse error" "$OUT"
    fi
    ;;
  *.json)
    if command -v python3 &>/dev/null; then
      OUT=$(python3 -m json.tool "$FILE" 2>&1 >/dev/null) || report "JSON parse error" "$OUT"
    fi
    ;;
esac

exit 0

#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
CONFIG="${OPENCODE_CONFIG:-$HOME/.config/opencode/opencode.json}"
OUTPUT="$REPO_ROOT/agents.json"

if ! command -v jq >/dev/null 2>&1; then
  echo "Ошибка: нужна утилита jq." >&2
  exit 1
fi

if [[ ! -f "$CONFIG" ]]; then
  echo "Ошибка: файл конфигурации opencode не найден." >&2
  exit 1
fi

if ! jq -e '.agents | type == "object" and length > 0' "$CONFIG" >/dev/null 2>&1; then
  echo "Ошибка: в конфигурации нет непустого объекта agents." >&2
  exit 1
fi

if ! jq -e '.agents | to_entries | all(.value | type == "object")' "$CONFIG" >/dev/null 2>&1; then
  echo "Ошибка: каждая роль agents должна быть объектом." >&2
  exit 1
fi

if ! jq -e '.agents | to_entries | all(.value | ((has("model") | not) or (.model | type == "string" and length > 0)))' "$CONFIG" >/dev/null 2>&1; then
  echo "Ошибка: поле model должно быть непустой строкой." >&2
  exit 1
fi

TMP_FILE="$(mktemp "$REPO_ROOT/.agents.json.XXXXXX")"
PRETTY_FILE="$(mktemp "$REPO_ROOT/.agents.json.pretty.XXXXXX")"
trap 'rm -f "$TMP_FILE" "$PRETTY_FILE"' EXIT

jq '{
  agents: (.agents | with_entries(
    if (.value | has("model")) then
      .value.model |= (split("/") | last)
    else
      .
    end
  ))
}' "$CONFIG" > "$TMP_FILE"

FORBIDDEN_KEYS="$(jq -r '
  [.. | objects | keys[] | select(test("^(apiKey|token|secret|password|environment|headers)$"; "i"))]
  | unique | join(",")
' "$TMP_FILE")"

if [[ -n "$FORBIDDEN_KEYS" ]]; then
  echo "Ошибка: в agents.json найдены запрещённые поля: $FORBIDDEN_KEYS" >&2
  exit 1
fi

jq . "$TMP_FILE" > "$PRETTY_FILE"
mv "$PRETTY_FILE" "$OUTPUT"
echo "agents.json обновлён."

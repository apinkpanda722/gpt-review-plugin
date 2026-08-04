#!/usr/bin/env bash
# gpt-review 플러그인 SessionStart 훅.
# 세션 시작 시 (1) pre-push 리뷰 훅과 (2) PR 오픈 시 GPT 리뷰 GitHub Actions
# workflow/script를 현재 프로젝트에 프로비저닝한다.
#
# 프로젝트에 이미 같은 경로에 파일이 있으면(=사용자 소유 파일이거나 우리가
# 심은 뒤 사용자가 수정한 파일) 절대 덮어쓰지 않고 스킵한다. 이를 위해
# "우리가 마지막으로 심은 파일의 해시"를 ${CLAUDE_PLUGIN_DATA}에 기록해두고,
# 다음 실행 때 대상 파일의 현재 해시가 그 기록과 일치할 때만(=우리가 심은
# 뒤로 아무도 안 건드림) 최신 번들 버전으로 갱신한다.
set -euo pipefail

PLUGIN_ROOT="${CLAUDE_PLUGIN_ROOT:-}"
PLUGIN_DATA="${CLAUDE_PLUGIN_DATA:-}"
PROJECT_DIR="${CLAUDE_PROJECT_DIR:-$(pwd)}"

[[ -z "$PLUGIN_ROOT" || -z "$PLUGIN_DATA" ]] && exit 0
cd "$PROJECT_DIR" 2>/dev/null || exit 0

# git 저장소가 아니면 조용히 스킵.
git rev-parse --is-inside-work-tree >/dev/null 2>&1 || exit 0

mkdir -p "$PROJECT_DIR/.github/workflows" "$PROJECT_DIR/.github/scripts" "$PROJECT_DIR/.githooks" "$PLUGIN_DATA"

MANIFEST="$PLUGIN_DATA/provisioned.json"
[[ -f "$MANIFEST" ]] || echo '{}' > "$MANIFEST"

sha() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$1" | awk '{print $1}'
  else
    shasum -a 256 "$1" | awk '{print $1}'
  fi
}

get_recorded_hash() {
  jq -r --arg k "$1" '.[$k] // empty' "$MANIFEST"
}

record_hash() {
  local tmp
  tmp=$(mktemp)
  jq --arg k "$1" --arg v "$2" '.[$k] = $v' "$MANIFEST" > "$tmp" && mv "$tmp" "$MANIFEST"
}

# 대상 파일이 없으면 새로 설치하고, 있으면 "우리가 마지막으로 심은 해시"와
# 현재 파일 해시가 일치할 때만(=사용자가 건드리지 않음) 최신 버전으로 갱신한다.
# 그 외(= 원래 있던 파일이거나 사용자가 수정함)에는 절대 건드리지 않는다.
provision_if_safe() {
  local src="$1" dest="$2" key="$3"
  local rel="${dest#"$PROJECT_DIR"/}"

  if [[ ! -e "$dest" ]]; then
    cp "$src" "$dest"
    record_hash "$key" "$(sha "$src")"
    echo "[gpt-review plugin] provisioned: $rel"
    return
  fi

  local recorded current
  recorded=$(get_recorded_hash "$key")
  current=$(sha "$dest")

  if [[ -n "$recorded" && "$recorded" == "$current" ]]; then
    local latest
    latest=$(sha "$src")
    if [[ "$current" != "$latest" ]]; then
      cp "$src" "$dest"
      record_hash "$key" "$latest"
      echo "[gpt-review plugin] updated: $rel"
    fi
  else
    echo "[gpt-review plugin] skip (이미 존재하거나 수정된 파일이라 건드리지 않음): $rel"
  fi
}

provision_if_safe "$PLUGIN_ROOT/files/workflows/gpt-pr-review.yml" "$PROJECT_DIR/.github/workflows/gpt-pr-review.yml" "workflow"
provision_if_safe "$PLUGIN_ROOT/files/scripts/gpt-review.mjs" "$PROJECT_DIR/.github/scripts/gpt-review.mjs" "script"
provision_if_safe "$PLUGIN_ROOT/files/githooks/pre-push" "$PROJECT_DIR/.githooks/pre-push" "pre-push"
[[ -f "$PROJECT_DIR/.githooks/pre-push" ]] && chmod +x "$PROJECT_DIR/.githooks/pre-push"

current_hooks_path=$(git config --local core.hooksPath 2>/dev/null || true)
recorded_hooks_path=$(get_recorded_hash "hooksPath")

if [[ -z "$current_hooks_path" ]]; then
  git config core.hooksPath .githooks
  record_hash "hooksPath" ".githooks"
  echo "[gpt-review plugin] git core.hooksPath -> .githooks"
elif [[ "$current_hooks_path" == ".githooks" && -z "$recorded_hooks_path" ]]; then
  record_hash "hooksPath" ".githooks"
elif [[ "$current_hooks_path" != ".githooks" && "$current_hooks_path" != "$recorded_hooks_path" ]]; then
  echo "[gpt-review plugin] skip (core.hooksPath가 이미 다른 값으로 설정되어 있어 건드리지 않음): $current_hooks_path"
fi

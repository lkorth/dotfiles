#!/usr/bin/env bash
# Ask a Google Gemini model (Neon or Carbon) through the Antigravity CLI (agy)
# for a second opinion. The reviewer can read files and run commands, but the
# agy file-writing tools are denied. The reviewer returns text only.
#
# Usage:
#   ask.sh [options] PROMPT_FILE      # prompt from a file
#   ask.sh [options] -                # prompt from stdin
#
# Options:
#   --model neon|carbon|<agy model id>   default: neon
#   --effort low|medium|high|xhigh       default: medium (Carbon has no xhigh)
#   --cwd DIR          workspace the reviewer starts in (default: current dir)
#   --add-dir DIR      extra directory the reviewer can read (repeatable)
#   --resume ID        continue an earlier review conversation (follow-up question)
#   --timeout SECS     hard limit for the run (default: neon 600, carbon 1800)
#   --raw              do not add the reviewer instructions to the prompt
#   --json             print the full agy JSON result instead of the summary
set -uo pipefail

model="neon"
effort="medium"
cwd="$PWD"
add_dirs=()
resume=""
timeout_s=""
raw=0
json=0
prompt_src=""

die() { echo "ask.sh: $*" >&2; exit 2; }

while [[ $# -gt 0 ]]; do
  case "$1" in
    --model)   model="${2:?}"; shift 2 ;;
    --effort)  effort="${2:?}"; shift 2 ;;
    --cwd)     cwd="${2:?}"; shift 2 ;;
    --add-dir) add_dirs+=("${2:?}"); shift 2 ;;
    --resume)  resume="${2:?}"; shift 2 ;;
    --timeout) timeout_s="${2:?}"; shift 2 ;;
    --raw)     raw=1; shift ;;
    --json)    json=1; shift ;;
    -h|--help) sed -n '2,22p' "$0"; exit 0 ;;
    -)         prompt_src="-"; shift ;;
    -*)        die "unknown option: $1" ;;
    *)         prompt_src="$1"; shift ;;
  esac
done

command -v agy >/dev/null || die "agy (Antigravity CLI) is not on PATH"
command -v jq  >/dev/null || die "jq is required"
[[ -n "$prompt_src" ]] || die "give a prompt file, or - for stdin"
[[ -d "$cwd" ]] || die "--cwd is not a directory: $cwd"

case "$model" in
  neon)   model_id="gemini-4-neon-$effort";   default_timeout=600 ;;
  carbon) [[ "$effort" == "xhigh" ]] && die "Carbon supports low, medium, high only"
          model_id="gemini-4-carbon-$effort"; default_timeout=1800 ;;
  *)      model_id="$model";                  default_timeout=1800 ;;
esac
timeout_s="${timeout_s:-$default_timeout}"

if [[ "$prompt_src" == "-" ]]; then
  user_prompt="$(cat)"
else
  [[ -f "$prompt_src" ]] || die "prompt file not found: $prompt_src"
  user_prompt="$(cat "$prompt_src")"
fi
[[ -n "${user_prompt//[[:space:]]/}" ]] || die "the prompt is empty"

read -r -d '' preamble <<'EOF'
You are a reviewer. Another AI agent (the orchestrator) did the work described below and asks for your independent second opinion. The orchestrator will decide what to change. Your job is to find problems and ideas, not to fix them.

Rules:
1. Do not create, edit, move, or delete any file. Your file-writing tools are disabled. Do not use shell commands to change files either: no redirection into files, no `sed -i`, no `git commit/checkout/reset/stash/apply`, no package installs, no formatters that rewrite files.
2. You can run read-only commands to explore and to verify claims: list and read files, search, `git log/diff/show/blame`, and run existing tests or scripts when they do not modify the repository. If a useful command would change files, do not run it. Describe it in your answer instead.
3. Check claims against the actual code or data before you report them. Say how you verified each finding, or say that it is unverified.
4. Be direct. Disagree with the orchestrator when the evidence supports it. Do not pad the answer with praise.

Answer format (omit a section if it is empty):
- Verdict: one or two sentences.
- Findings: ranked most severe first. For each: severity (critical/major/minor/nit), location (file:line when relevant), the problem, the evidence, and a suggested fix described in words or a short snippet.
- Test scenarios: concrete cases the orchestrator should add or run. For each: setup/input, expected result, and the risk it covers.
- Alternatives and ideas: other approaches worth considering, with trade-offs.
- Open questions: assumptions you could not verify.

The orchestrator's request follows.
---
EOF

if [[ $raw -eq 1 || -n "$resume" ]]; then
  full_prompt="$user_prompt"
else
  full_prompt="$preamble"$'\n'"$user_prompt"
fi

# Linux limits one argument to 128 KiB. agy reads the prompt only from -p.
if (( ${#full_prompt} > 120000 )); then
  die "prompt is ${#full_prompt} bytes (limit about 120000). Put large content in files and give the reviewer their paths."
fi

settings='{"permissions":{"deny":["write_file(*)"]}}'
args=(--model "$model_id" --settings "$settings" --output-format json
      --print-timeout "${timeout_s}s" --disable-slash-commands)
for d in "${add_dirs[@]+"${add_dirs[@]}"}"; do args+=(--add-dir "$d"); done
[[ -n "$resume" ]] && args+=(--conversation "$resume")

marker="$(mktemp)"
start=$(date +%s)
out="$(cd "$cwd" && agy "${args[@]}" -p="$full_prompt" 2>&1)"
rc=$?

# Report files under the workspace that changed while the reviewer ran.
changed="$(find "$cwd" -xdev -type f -newer "$marker" \
  -not -path '*/.git/*' -not -path '*/node_modules/*' -not -path '*/__pycache__/*' \
  -not -path '*/.venv/*' -not -path '*/target/*' 2>/dev/null | head -50)"
rm -f "$marker"

report_changed() {
  [[ -n "$changed" ]] || return 0
  echo "--- WARNING: these files changed while the reviewer ran. Inspect them (for example with git diff) before you continue:"
  echo "$changed"
}

if ! jq -e . >/dev/null 2>&1 <<<"$out"; then
  echo "agy failed (exit $rc) after $(( $(date +%s) - start ))s:" >&2
  echo "$out" >&2
  report_changed >&2
  exit 1
fi

if [[ $json -eq 1 ]]; then
  echo "$out"
else
  status="$(jq -r '.status // "UNKNOWN"' <<<"$out")"
  jq -r '.response // ""' <<<"$out"
  echo
  echo "--- second-opinion: model=$model_id status=$status" \
       "duration=$(jq -r '(.duration_seconds // 0) | floor' <<<"$out")s" \
       "conversation_id=$(jq -r '.conversation_id // ""' <<<"$out")"
  if [[ "$status" != "SUCCESS" ]]; then
    echo "--- error: $(jq -c '.error // .result.error // "none reported"' <<<"$out")"
  fi
fi

report_changed

[[ "$(jq -r '.status // ""' <<<"$out")" == "SUCCESS" ]] || exit 1

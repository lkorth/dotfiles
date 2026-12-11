#!/bin/bash
input=$(cat)

model=$(echo "$input" | jq -r '.model.display_name // .model.id // empty')
effort=$(echo "$input" | jq -r '.effort.level // empty')
model_info="${model}${effort:+ (${effort})}"

ctx_pct=$(echo "$input" | jq -r '.context_window.used_percentage // 0' | awk '{printf "%.0f", $1}')

five_h=$(echo "$input" | jq -r '.rate_limits.five_hour.used_percentage // empty')
seven_d=$(echo "$input" | jq -r '.rate_limits.seven_day.used_percentage // empty')

limits=""
if [ -n "$five_h" ]; then
  limits="5h: $(printf '%.0f' "$five_h")%"
fi
if [ -n "$seven_d" ]; then
  limits="${limits:+$limits | }7d: $(printf '%.0f' "$seven_d")%"
fi

line="${model_info:+$model_info | }ctx: ${ctx_pct}%"
echo "${line}${limits:+ | $limits}"

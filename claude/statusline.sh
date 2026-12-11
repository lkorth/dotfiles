#!/bin/bash
input=$(cat)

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

if [ -n "$limits" ]; then
  echo "ctx: ${ctx_pct}% | ${limits}"
else
  echo "ctx: ${ctx_pct}%"
fi

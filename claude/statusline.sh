#!/usr/bin/env bash
# Status line 2 dòng: model, thư mục, git | context, cost, thời gian, badge plugin.
# Chỉ dùng ký tự Unicode chuẩn (không cần Nerd Font). Cần jq và git.
in=$(cat)
q() { printf '%s' "$in" | jq -r "$1 // empty" 2>/dev/null; }

model=$(q .model.display_name); model=${model:-Claude}
dir=$(q .workspace.current_dir); dir=${dir:-$PWD}
pct=$(q .context_window.used_percentage); pct=${pct%.*}; pct=${pct:-0}
cost=$(q .cost.total_cost_usd)
ms=$(q .cost.total_duration_ms); ms=${ms:-0}

C=$'\033[36m'; G=$'\033[32m'; Y=$'\033[33m'; R=$'\033[31m'; D=$'\033[2m'; Z=$'\033[0m'
col=$G; [ "$pct" -ge 70 ] && col=$Y; [ "$pct" -ge 90 ] && col=$R
f=$((pct / 10)); [ "$f" -gt 10 ] && f=10
rep() { local o="" i; for ((i = 0; i < $2; i++)); do o+=$1; done; printf '%s' "$o"; }
bar="$(rep █ $f)$D$(rep ░ $((10 - f)))$Z"

git_part=""
if br=$(cd "$dir" 2>/dev/null && timeout 1 git status --porcelain=v1 -b 2>/dev/null); then
  head=$(printf '%s\n' "$br" | head -1); head=${head#\#\# }; head=${head%%...*}; head=${head#No commits yet on }
  files=$(printf '%s\n' "$br" | tail -n +2)
  s=$(printf '%s\n' "$files" | grep -c '^[MADRC]' )
  m=$(printf '%s\n' "$files" | grep -c '^.[MD]')
  u=$(printf '%s\n' "$files" | grep -c '^??')
  git_part=" ${D}⎇${Z} $head"
  [ "$s" -gt 0 ] && git_part+=" ${G}+$s${Z}"
  [ "$m" -gt 0 ] && git_part+=" ${Y}~$m${Z}"
  [ "$u" -gt 0 ] && git_part+=" ${D}?$u${Z}"
fi

badges=""
for s in "$HOME"/.claude/plugins/cache/ponytail/ponytail/*/hooks/ponytail-statusline.sh \
         "$HOME"/.claude/plugins/cache/caveman/caveman/*/src/hooks/caveman-statusline.sh; do
  [ -f "$s" ] || continue
  o=$(bash "$s" 2>/dev/null); [ -n "$o" ] && badges+=" $o"
done

printf '%s\n' "${C}${model}${Z} ${D}·${Z} ${dir##*/}${git_part}"
line2="${col}${bar}${Z} ${pct}% ctx"
[ -n "$cost" ] && line2+=" ${D}·${Z} ${Y}$(LC_ALL=C printf '$%.2f' "$cost")${Z}"
line2+=" ${D}·${Z} $((ms / 60000))m"
printf '%s\n' "${line2}${badges}"

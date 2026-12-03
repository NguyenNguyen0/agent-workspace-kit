#!/usr/bin/env bash
# Status line 2 dòng: model, thư mục, git, tài khoản | context, cost, thời gian,
# cache còn warm bao lâu, mức dùng 5h / 7 ngày, badge plugin.
# Chỉ dùng ký tự Unicode chuẩn (không cần Nerd Font). Cần jq và git.
in=$(cat)
q() { printf '%s' "$in" | jq -r "$1 // empty" 2>/dev/null; }

model=$(q .model.display_name); model=${model:-Claude}
dir=$(q .workspace.current_dir); dir=${dir:-$PWD}
pct=$(q .context_window.used_percentage); pct=${pct%.*}; pct=${pct:-0}
cost=$(q .cost.total_cost_usd)
ms=$(q .cost.total_duration_ms); ms=${ms:-0}

C=$'\033[36m'; G=$'\033[32m'; Y=$'\033[33m'; R=$'\033[31m'; D=$'\033[2m'; Z=$'\033[0m'
f=$((pct / 10)); [ "$f" -gt 10 ] && f=10
rep() { local o="" i; for ((i = 0; i < $2; i++)); do o+=$1; done; printf '%s' "$o"; }

now=$(date +%s)
cfg=${CLAUDE_CONFIG_DIR:-$HOME}
acct=$(jq -r '.oauthAccount | (.displayName // (.emailAddress // "" | split("@")[0])) // empty' "$cfg/.claude.json" 2>/dev/null)

# Màu theo mức dùng: <70 xanh, <90 vàng, còn lại đỏ
lvl() { if [ "$1" -ge 90 ]; then printf '%s' "$R"; elif [ "$1" -ge 70 ]; then printf '%s' "$Y"; else printf '%s' "$G"; fi; }

# Prompt cache: ◷ số phút còn lại trước khi nguội (60m → 0m)
cache=""
ttl=$(q .prompt_cache.ttl); exp=$(q .prompt_cache.expires_at); obs=$(q .prompt_cache.caching_observed)
if [ -n "$ttl" ] && [ "$obs" != false ]; then
  tt=3600; [ "$ttl" = 5m ] && tt=300
  if [ -n "$exp" ] && [ "${exp%.*}" -gt "$now" ]; then
    left=$((${exp%.*} - now)); share=$((left * 100 / tt))
    c=$G; [ "$share" -lt 50 ] && c=$Y; [ "$share" -lt 20 ] && c=$R
    cache=" ${D}·${Z} ${c}◷ $(((left + 59) / 60))m${Z}"
  else
    cache=" ${D}·${Z} ${D}◷ cold${Z}"
  fi
fi

# Hạn mức gói: 5 giờ và 7 ngày (chỉ có với gói Pro/Max)
limits=""
for w in "five_hour:5h" "seven_day:7d"; do
  p=$(q ".rate_limits.${w%%:*}.used_percentage"); p=${p%.*}
  [ -n "$p" ] && limits+=" ${D}·${Z} ${w##*:} $(lvl "$p")${p}%${Z}"
done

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

line1="${C}${model}${Z} ${D}·${Z} ${dir##*/}${git_part}"
[ -n "$acct" ] && line1+=" ${D}· ${acct}${Z}"
printf '%s\n' "$line1"
col=$(lvl "$pct")
bar="${col}$(rep █ $f)${D}$(rep ░ $((10 - f)))${Z}"
line2="${bar} ${pct}% ctx"
[ -n "$cost" ] && line2+=" ${D}·${Z} ${Y}$(LC_ALL=C printf '$%.2f' "$cost")${Z}"
line2+=" ${D}·${Z} $((ms / 60000))m${cache}${limits}"
printf '%s\n' "${line2}${badges}"

#!/usr/bin/env bash
# Status line 2 dòng: model, thư mục, git, tài khoản | context, cost, thời gian,
# cache còn warm bao lâu, mức dùng 5h / 7 ngày, badge plugin.
# Chỉ dùng ký tự Unicode chuẩn (không cần Nerd Font). Cần jq và git.
in=$(cat)
q() { printf '%s' "$in" | jq -r "$1 // empty" 2>/dev/null; }

model=$(q .model.display_name); model=${model:-Claude}
eff=$(q .effort.level); [ -n "$eff" ] && model+="/${eff^}"
dir=$(q .workspace.current_dir); dir=${dir:-$PWD}
pct=$(q .context_window.used_percentage); pct=${pct%.*}; pct=${pct:-0}
cost=$(q .cost.total_cost_usd)
ms=$(q .cost.total_duration_ms); ms=${ms:-0}

C=$'\033[36m'; G=$'\033[32m'; Y=$'\033[33m'; R=$'\033[31m'; D=$'\033[2m'; Z=$'\033[0m'
rep() { local o="" i; for ((i = 0; i < $2; i++)); do o+=$1; done; printf '%s' "$o"; }

now=$(date +%s)
cfg=${CLAUDE_CONFIG_DIR:-$HOME}
acct=$(jq -r '.oauthAccount | (.displayName // (.emailAddress // "" | split("@")[0])) // empty' "$cfg/.claude.json" 2>/dev/null)

# Màu theo mức dùng: <70 xanh, <90 vàng, còn lại đỏ
lvl() { if [ "$1" -ge 90 ]; then printf '%s' "$R"; elif [ "$1" -ge 70 ]; then printf '%s' "$Y"; else printf '%s' "$G"; fi; }

# Prompt cache: ◷ số phút còn lại trước khi nguội (60m → 0m).
# JSON của CLI (bản này) chưa có prompt_cache; mod tui-plus ghi file theo session_id.
cache=""
ttl=$(q .prompt_cache.ttl); exp=$(q .prompt_cache.expires_at); obs=$(q .prompt_cache.caching_observed)
cdir=${XDG_CACHE_HOME:-$HOME/.cache}/wskit
sid=$(q .session_id)
if [ -z "$ttl" ] && [ -n "$sid" ] && [ -f "$cdir/cache-$sid.json" ]; then
  ttl=$(jq -r '.ttl // empty' "$cdir/cache-$sid.json" 2>/dev/null)
  exp=$(jq -r '.expires_at // empty' "$cdir/cache-$sid.json" 2>/dev/null)
fi
find "$cdir" -name 'cache-*.json' -mtime +2 -delete 2>/dev/null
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

# [///·······] 10 ô theo mức dùng, cùng kiểu cho context và hạn mức gói
meter() { local p=$1 n; n=$((p / 10)); [ "$n" -gt 10 ] && n=10; printf '%s[%s%s%s%s]%s' "$D" "$(lvl "$p")$(rep / $n)" "$D" "$(rep · $((10 - n)))" "$D" "$Z"; }
# 7260 → 2h01m, 270000 → 3d03h
dur() { local t=$1; if [ "$t" -ge 86400 ]; then printf '%dd%02dh' $((t / 86400)) $((t % 86400 / 3600)); elif [ "$t" -ge 3600 ]; then printf '%dh%02dm' $((t / 3600)) $((t % 3600 / 60)); else printf '%dm' $((t / 60)); fi; }

# Hạn mức gói: cửa sổ 5 giờ và 7 ngày kèm thời gian reset (chỉ có với gói Pro/Max)
limits=""
for w in "five_hour:5h" "seven_day:7d"; do
  p=$(q ".rate_limits.${w%%:*}.used_percentage"); p=${p%.*}
  [ -n "$p" ] || continue
  rs=$(q ".rate_limits.${w%%:*}.resets_at"); rs=${rs%.*}
  seg="${w##*:} $(meter "$p") ${p}%"
  [ -n "$rs" ] && [ "$rs" -gt "$now" ] && seg+=" ${D}↻ $(dur $((rs - now)))${Z}"
  limits+="${limits:+ ${D}·${Z} }$seg"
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
line2="ctx $(meter "$pct") ${pct}%"
[ -n "$cost" ] && line2+=" ${D}·${Z} ${Y}$(LC_ALL=C printf '$%.2f' "$cost")${Z}"
line2+=" ${D}·${Z} session $(dur $((ms / 1000)))${cache}"
printf '%s\n' "${line2}${badges}"
if [ -n "$limits" ]; then printf '%s\n' "$limits"; fi

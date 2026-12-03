#!/usr/bin/env bash
# Status line 3 dòng:
#   1: model/effort · thư mục · git · tài khoản
#   2: Ctx · cache còn bao lâu · hạn mức 5h · hạn mức 7 ngày
#   3: cost · thời gian phiên · badge plugin
# Chỉ dùng ký tự Unicode chuẩn (không cần Nerd Font). Cần jq và git.
in=$(cat)
q() { printf '%s' "$in" | jq -r "$1 // empty" 2>/dev/null; }

model=$(q .model.display_name); model=${model:-Claude}
eff=$(q .effort.level); [ -n "$eff" ] && model+="/${eff^}"
dir=$(q .workspace.current_dir); dir=${dir:-$PWD}
pct=$(q .context_window.used_percentage); pct=${pct%.*}; pct=${pct:-0}
cost=$(q .cost.total_cost_usd)
ms=$(q .cost.total_duration_ms); ms=${ms:-0}
now=$(date +%s)

C=$'\033[36m'; G=$'\033[32m'; Y=$'\033[33m'; R=$'\033[31m'; D=$'\033[2m'; Z=$'\033[0m'
SEP=" ${D}·${Z} "
rep() { local o="" i; for ((i = 0; i < $2; i++)); do o+=$1; done; printf '%s' "$o"; }
# Màu theo mức dùng: <70 xanh, <90 vàng, còn lại đỏ
lvl() { if [ "$1" -ge 90 ]; then printf '%s' "$R"; elif [ "$1" -ge 70 ]; then printf '%s' "$Y"; else printf '%s' "$G"; fi; }
# ██░░░░░░░░ 10 ô, dùng chung cho context và hạn mức gói
meter() { local p=$1 n; n=$((p / 10)); [ "$n" -gt 10 ] && n=10; printf '%s%s%s%s%s' "$(lvl "$p")" "$(rep █ $n)" "$D" "$(rep ░ $((10 - n)))" "$Z"; }
# 7260 → 2h01m, 270000 → 3d03h
dur() { local t=$1; if [ "$t" -ge 86400 ]; then printf '%dd%02dh' $((t / 86400)) $((t % 86400 / 3600)); elif [ "$t" -ge 3600 ]; then printf '%dh%02dm' $((t / 3600)) $((t % 3600 / 60)); else printf '%dm' $((t / 60)); fi; }
# join: nối các phần không rỗng bằng SEP
join() { local o="" x; for x in "$@"; do [ -n "$x" ] && o+="${o:+$SEP}$x"; done; printf '%s' "$o"; }

# ---- dòng 1 ----
acct=$(jq -r '.oauthAccount | (.displayName // (.emailAddress // "" | split("@")[0])) // empty' "${CLAUDE_CONFIG_DIR:-$HOME}/.claude.json" 2>/dev/null)
git_part=""
if br=$(cd "$dir" 2>/dev/null && timeout 1 git status --porcelain=v1 -b 2>/dev/null); then
  head=$(printf '%s\n' "$br" | head -1); head=${head#\#\# }; head=${head%%...*}; head=${head#No commits yet on }
  files=$(printf '%s\n' "$br" | tail -n +2)
  s=$(printf '%s\n' "$files" | grep -c '^[MADRC]')
  m=$(printf '%s\n' "$files" | grep -c '^.[MD]')
  u=$(printf '%s\n' "$files" | grep -c '^??')
  git_part=" ${D}⎇${Z} $head"
  [ "$s" -gt 0 ] && git_part+=" ${G}+$s${Z}"
  [ "$m" -gt 0 ] && git_part+=" ${Y}~$m${Z}"
  [ "$u" -gt 0 ] && git_part+=" ${D}?$u${Z}"
fi
line1="${C}${model}${Z}${SEP}${dir##*/}${git_part}"
[ -n "$acct" ] && line1+=" ${D}· ${acct}${Z}"

# ---- dòng 2 ----
# Prompt cache: ◷ phút còn lại trước khi nguội. Dùng prompt_cache của CLI nếu có;
# bản hiện tại chưa gửi, nên suy ra từ transcript: thời điểm phản hồi cuối + TTL
# (1h nếu lần ghi cache gần nhất dùng tầng 1h, ngược lại 5m).
ttl=$(q .prompt_cache.ttl); exp=$(q .prompt_cache.expires_at); obs=$(q .prompt_cache.caching_observed)
tp=$(q .transcript_path)
if [ -z "$ttl" ] && [ -f "$tp" ]; then
  read -r ttl exp < <(tail -n 60 "$tp" | jq -rs '
    [ .[] | select(.type == "assistant" and (.isSidechain | not)
        and ((.message.usage.cache_read_input_tokens // 0) + (.message.usage.cache_creation_input_tokens // 0) > 0)) ] as $a
    | if ($a | length) == 0 then empty else
        ($a | map(select((.message.usage.cache_creation_input_tokens // 0) > 0)) | last) as $w
        | (if $w != null and (($w.message.usage.cache_creation.ephemeral_1h_input_tokens // 0) > 0) then "1h" else "5m" end) as $t
        | "\($t) \(($a | last).timestamp | sub("\\.[0-9]+Z$"; "Z") | fromdateiso8601 + (if $t == "1h" then 3600 else 300 end))"
      end' 2>/dev/null)
fi
cache=""
if [ -n "$ttl" ] && [ "$obs" != false ]; then
  tt=3600; [ "$ttl" = 5m ] && tt=300
  if [ -n "$exp" ] && [ "${exp%.*}" -gt "$now" ]; then
    left=$((${exp%.*} - now)); share=$((left * 100 / tt))
    c=$G; [ "$share" -lt 50 ] && c=$Y; [ "$share" -lt 20 ] && c=$R
    cache="${c}◷ $(((left + 59) / 60))m${Z}"
  else
    cache="${D}◷ cold${Z}"
  fi
fi

# Hạn mức gói: cửa sổ 5 giờ và 7 ngày kèm thời gian reset (chỉ có với gói Pro/Max)
lim5=""; lim7=""
for w in "five_hour:5h" "seven_day:7d"; do
  p=$(q ".rate_limits.${w%%:*}.used_percentage"); p=${p%.*}
  [ -n "$p" ] || continue
  rs=$(q ".rate_limits.${w%%:*}.resets_at"); rs=${rs%.*}
  seg="${w##*:} $(meter "$p") ${p}%"
  [ -n "$rs" ] && [ "$rs" -gt "$now" ] && seg+=" ${D}↻ $(dur $((rs - now)))${Z}"
  if [ "${w##*:}" = 5h ]; then lim5=$seg; else lim7=$seg; fi
done
line2=$(join "Ctx $(meter "$pct") ${pct}%" "$cache" "$lim5" "$lim7")

# ---- dòng 3 ----
badges=""
for s in "$HOME"/.claude/plugins/cache/ponytail/ponytail/*/hooks/ponytail-statusline.sh \
         "$HOME"/.claude/plugins/cache/caveman/caveman/*/src/hooks/caveman-statusline.sh; do
  [ -f "$s" ] || continue
  o=$(bash "$s" 2>/dev/null); [ -n "$o" ] && badges+="${badges:+ }$o"
done
costseg=""; [ -n "$cost" ] && costseg="${Y}$(LC_ALL=C printf '$%.2f' "$cost")${Z}"
line3=$(join "$costseg" "session $(dur $((ms / 1000)))" "$badges")

printf '%s\n%s\n%s\n' "$line1" "$line2" "$line3"

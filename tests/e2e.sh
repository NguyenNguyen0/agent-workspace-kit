#!/usr/bin/env bash
# Test end-to-end trong HOME giả, không đụng cấu hình thật.
set -uo pipefail
KIT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
export HOME="$T/home"; mkdir -p "$HOME/.codex"
export PATH="$HOME/.local/bin:$PATH"
git config --global user.email t@t; git config --global user.name t; git config --global init.defaultBranch main
PASS=0; FAIL=0
check() { if out=$(eval "$2" 2>&1); then echo "  PASS $1"; PASS=$((PASS+1)); else echo "  FAIL $1"; [ -n "${VERBOSE:-}" ] && echo "$out" | sed 's/^/       /'; FAIL=$((FAIL+1)); fi; }
hook() { echo "$2" | python3 "$KIT/hooks/claude/$1"; }
asks() { hook "$1" "$2" | grep -q '"ask"'; }
silent() { test -z "$(hook "$1" "$2")"; }
# pre(tool, cwd, tool_input_json) / post(...) cho guard_secrets, session cố định "s1"
pre()  { echo "{\"hook_event_name\":\"PreToolUse\",\"session_id\":\"s1\",\"tool_name\":\"$1\",\"cwd\":\"$2\",\"tool_input\":$3}"; }
post() { echo "{\"hook_event_name\":\"PostToolUse\",\"session_id\":\"s1\",\"tool_name\":\"$1\",\"cwd\":\"$2\",\"tool_input\":$3}"; }

echo "== install-global"
echo '<!-- wskit:begin -->
old codex rule
<!-- wskit:end -->' > "$HOME/.codex/AGENTS.md"
mkdir -p "$HOME/.claude"
echo 'echo mine' > "$HOME/.claude/statusline.sh"
echo '{"bindings":[{"context":"Chat","bindings":{"ctrl+e":"chat:externalEditor","ctrl+z":"chat:undo"}}]}' > "$HOME/.claude/keybindings.json"
"$KIT/install.sh" >/dev/null
check "wskit trên PATH" "command -v wskit"
check "4 hook đăng ký" "test \$(grep -c 'hooks/claude/' $HOME/.claude/settings.json) -eq 4"
check "hook SessionStart" "grep -q session_env.py $HOME/.claude/settings.json"
check "rule import" "grep -q '@$KIT/rules/agent-workspace.md' $HOME/.claude/CLAUDE.md"
check "gỡ rule Codex cũ" "! grep -q 'old codex rule' $HOME/.codex/AGENTS.md"
check "skill sync-secrets" "test -L $HOME/.claude/skills/wskit-sync-secrets"
check "global gitignore .workspace/" "grep -q '^.workspace/' $HOME/.config/git/ignore"
check "status line symlink, giữ bản cũ" "test -L $HOME/.claude/statusline.sh && grep -q 'echo mine' $HOME/.claude/statusline.sh.bak-wskit"
check "statusLine trong settings" "grep -q statusline.sh $HOME/.claude/settings.json"
check "keybindings: alt+z undo, ctrl+y gỡ, giữ ctrl+e, bỏ ctrl+z cũ" "python3 -c \"import json;b=json.load(open('$HOME/.claude/keybindings.json'))['bindings'][0]['bindings'];assert b['alt+z']=='chat:undo' and b['ctrl+y'] is None and b['ctrl+e'] and 'ctrl+z' not in b,b\""
check "statusLine có refreshInterval" "python3 -c \"import json;assert json.load(open('$HOME/.claude/settings.json'))['statusLine']['refreshInterval']==30\""
J='{"prompt_cache":{"ttl":"1h","caching_observed":true,"expires_at":'$(( $(date +%s) + 3000 ))'},"rate_limits":{"five_hour":{"used_percentage":23.4,"resets_at":'$(( $(date +%s) + 8100 ))'},"seven_day":{"used_percentage":41,"resets_at":'$(( $(date +%s) + 270000 ))'}}}'
check "status line: cache còn ~50m" "echo '$J' | bash $HOME/.claude/statusline.sh | sed 's/\\x1b\\[[0-9;]*m//g' | grep -q '◷ 50m'"
check "status line: 5h/7d dạng thanh kèm giờ reset" "echo '$J' | bash $HOME/.claude/statusline.sh | sed 's/\\x1b\\[[0-9;]*m//g' | grep -q 'Ctx ░░░░░░░░░░ 0% · ◷ 50m · 5h ██░░░░░░░░ 23% ↻ 2h1.m · 7d ████░░░░░░ 41% ↻ 3d0[23]h'"
sl() { echo "$1" | bash "$HOME/.claude/statusline.sh" | sed 's/\x1b\[[0-9;]*m//g'; }
ago() { date -u -d "-$1 seconds" +%Y-%m-%dT%H:%M:%S.000Z; }
tr_() { printf '{"type":"assistant","timestamp":"%s","message":{"usage":{"cache_read_input_tokens":100,"cache_creation_input_tokens":10,"cache_creation":{"ephemeral_1h_input_tokens":%s,"ephemeral_5m_input_tokens":%s}}}}\n' "$(ago "$1")" "$2" "$3" > "$T/tr-$4.jsonl"; }
tr_ 600 10 0 1h; tr_ 60 0 10 5m; tr_ 7200 10 0 old
J1='{"model":{"display_name":"Opus 5.5"},"effort":{"level":"medium"}}'
J2='{"context_window":{"used_percentage":38},"cost":{"total_cost_usd":7.65,"total_duration_ms":5264069}}'
check "status line: model kèm effort" 'sl "$J1" | grep -q "^Opus 5.5/Medium"'
check "status line: dòng 2 Ctx, dòng 3 cost và session" 'sl "$J2" | sed -n 2p | grep -q "^Ctx ███░░░░░░░ 38%$" && sl "$J2" | sed -n 3p | grep -q "^\$7.65 · session 1h27m"'
check "status line: cache từ transcript, tầng 1h (còn ~50m)" 'sl "{\"transcript_path\":\"$T/tr-1h.jsonl\"}" | grep -q "◷ 50m"'
check "status line: cache từ transcript, tầng 5m (còn ~4m)" 'sl "{\"transcript_path\":\"$T/tr-5m.jsonl\"}" | grep -q "◷ 4m"'
check "status line: cache từ transcript đã nguội" 'sl "{\"transcript_path\":\"$T/tr-old.jsonl\"}" | grep -q "◷ cold"'
check "status line: cache nguội" "echo '{\"prompt_cache\":{\"ttl\":\"5m\",\"caching_observed\":true}}' | bash $HOME/.claude/statusline.sh | grep -q 'cold'"
check "status line chạy được" "echo '{}' | bash $HOME/.claude/statusline.sh | grep -q Ctx"
command -v claude >/dev/null && check "mod tui-plus đã cài" "claude plugin list 2>&1 | grep -q tui-plus"
ln -s "$KIT/skills/khong-con" "$HOME/.claude/skills/wskit-secrets"
"$KIT/install.sh" >/dev/null
check "cài lại không nhân đôi hook" "test \$(grep -c guard_md.py $HOME/.claude/settings.json) -eq 1"
check "dọn symlink skill hỏng" "test ! -L $HOME/.claude/skills/wskit-secrets"
CMD=$(python3 -c "import json;print(json.load(open('$HOME/.claude/settings.json'))['hooks']['PreToolUse'][0]['hooks'][0]['command'])")
check "hook thiếu file không chặn (exit 0)" "echo '{}' | bash -c '${CMD//guard_md.py/khong-co.py}'"

echo "== profile nhiều account"
mkdir -p "$HOME/.claude/skills" "$HOME/.claude/plugins/cache"; echo '{}' > "$HOME/.claude/plugins/installed_plugins.json"
echo '{"oauthAccount":{"displayName":"nguyen"}}' > "$HOME/.claude.json"
echo secret > "$HOME/.claude/.credentials.json"
wskit profile add nguyen --dir "$HOME/.claude" >/dev/null
wskit profile add win >/dev/null
check "hub: lệnh claude-nguyen không đặt CLAUDE_CONFIG_DIR" "grep -q 'unset CLAUDE_CONFIG_DIR' $HOME/.local/bin/claude-nguyen"
check "claude-win đặt CLAUDE_CONFIG_DIR" "grep -q \"CLAUDE_CONFIG_DIR='\\?$HOME/.claude-win\" $HOME/.local/bin/claude-win && test -x $HOME/.local/bin/claude-win"
check "chia sẻ: settings, keybindings, statusline, skills, plugin" "for f in settings.json keybindings.json statusline.sh skills plugins/cache; do test -L $HOME/.claude-win/\$f || exit 1; done"
check "không chia sẻ: đăng nhập, lịch sử, installed_plugins" "test ! -e $HOME/.claude-win/.credentials.json && test ! -L $HOME/.claude-win/projects && test ! -L $HOME/.claude-win/plugins/data && test ! -L $HOME/.claude-win/plugins/installed_plugins.json"
check "list hiện cả hai và tên account" "wskit profile list | grep -q 'claude-nguyen *nguyen' && wskit profile list | grep -q claude-win"
rm "$HOME/.claude-win/settings.json"; echo '{"own":1}' > "$HOME/.claude-win/settings.json"
check "doctor cảnh báo symlink bị thay bằng file riêng" "wskit doctor | grep -q 'claude-win: settings.json'"
wskit profile sync >/dev/null
check "profile sync nối lại, giữ file riêng thành .bak-wskit" "test -L $HOME/.claude-win/settings.json && grep -q own $HOME/.claude-win/settings.json.bak-wskit"
rm "$HOME/.claude-win/settings.json" "$HOME/.claude-win/CLAUDE.md"; echo mine > "$HOME/.claude-win/CLAUDE.md"
wskit profile add win >/dev/null
check "add lại: nối lại symlink, giữ file riêng thành .bak-wskit" "test -L $HOME/.claude-win/settings.json && test -L $HOME/.claude-win/CLAUDE.md && grep -q mine $HOME/.claude-win/CLAUDE.md.bak-wskit"
rm "$HOME/.claude-win/keybindings.json"; rm "$HOME/.local/bin/claude-win"
"$KIT/install.sh" >/dev/null
check "install.sh khôi phục lệnh và symlink của profile" "test -L $HOME/.claude-win/keybindings.json && test -x $HOME/.local/bin/claude-win"
check "profile trùng thư mục bị từ chối" "! wskit profile add other --dir $HOME/.claude-win"
SID=11111111-1111-1111-1111-111111111111; OLD=22222222-2222-2222-2222-222222222222
SRC="$HOME/.claude/projects/-tmp-my-app"; DST="$HOME/.claude-win/projects/-tmp-my-app"; mkdir -p "$SRC/$SID/subagents" "$HOME/.claude/file-history/$SID"
printf '{"type":"user","cwd":"/tmp/my app","message":{"content":"hi"}}\n{"type":"ai-title","aiTitle":"Sua loi login"}\n' > "$SRC/$SID.jsonl"
printf '{"type":"user","cwd":"/tmp/my app"}\n{"type":"last-prompt","lastPrompt":"viec cu"}\n' > "$SRC/$OLD.jsonl"; touch -d '-1 day' "$SRC/$OLD.jsonl"
echo sub > "$SRC/$SID/subagents/a.jsonl"; echo ck > "$HOME/.claude/file-history/$SID/f"
check "session list: mới nhất trước, có id, thư mục, tiêu đề" "wskit session list nguyen | grep -m1 '[0-9a-f]\\{8\\}-' | grep -q $SID && wskit session list nguyen | grep -q 'Sua loi login' && wskit session list nguyen | grep -q 'viec cu' && wskit session list nguyen | grep -q '/tmp/my app'"
check "session list <n> giới hạn số phiên" "wskit session list nguyen 1 | grep -q $SID && ! wskit session list nguyen 1 | grep -q $OLD"
check "session list: profile lạ bị từ chối" "o=\$(wskit session list khong-co 2>&1); test \$? -eq 2 && echo \"\$o\" | grep -q 'Không có profile'"
check "session pull: chép transcript, subagent, file-history sang account đang chạy" "CLAUDE_CONFIG_DIR=$HOME/.claude-win wskit session pull $SID && cmp $SRC/$SID.jsonl $DST/$SID.jsonl && test -f $DST/$SID/subagents/a.jsonl && test -f $HOME/.claude-win/file-history/$SID/f && test ! -L $DST/$SID.jsonl"
check "session pull: in lệnh resume đúng account và thư mục" "wskit session pull $OLD --to win | grep -qF \"cd '/tmp/my app' && claude-win --resume $OLD --fork-session\""
echo '{"type":"user","note":"rieng cua win"}' >> "$DST/$SID.jsonl"
check "session pull: không ghi đè bản đã khác" "! wskit session pull $SID --to win && grep -q 'rieng cua win' $DST/$SID.jsonl"
check "session pull --force: ghi đè, giữ bản cũ .bak-wskit" "wskit session pull $SID --to win --force && cmp $SRC/$SID.jsonl $DST/$SID.jsonl && grep -q 'rieng cua win' $DST/$SID.jsonl.bak-wskit"
check "session pull: id lạ hoặc sai dạng bị từ chối" "! wskit session pull 33333333-3333-3333-3333-333333333333 --to win && ! wskit session pull '*' --to win"
wskit profile rm win >/dev/null
check "rm: gỡ lệnh và symlink, giữ thư mục" "test ! -e $HOME/.local/bin/claude-win && test ! -L $HOME/.claude-win/settings.json && test -d $HOME/.claude-win && test -f $HOME/.claude/.credentials.json"
check "rm: không còn trong list" "! wskit profile list | grep -q claude-win"

echo "== multi-repo"
W="$T/codementor"; mkdir -p "$W"; cd "$W"
for r in codementor-backend codementor-frontend; do mkdir $r; git -C $r init -q; echo x > $r/a.txt; git -C $r add .; git -C $r commit -qm init; done
touch codementor-ec2.pem
wskit init >/dev/null
SEC="$W/.workspace/secrets"
check "mode multi" "grep -q 'mode = \"multi\"' .workspace/wskit.toml"
check "kho secret 700" "test \$(stat -c %a $SEC) = 700"
check "có notes/plans/assets/scratch" "test -d .workspace/notes && test -d .workspace/plans && test -d .workspace/assets && test -d .workspace/scratch"
check "CLAUDE.md root có khối" "grep -q 'wskit:begin' CLAUDE.md && grep -q 'codementor-backend' CLAUDE.md"
check "không tạo AGENTS.md" "test ! -e AGENTS.md"
check "pre-commit + pre-push" "grep -q wskit codementor-backend/.git/hooks/pre-commit && grep -q wskit codementor-backend/.git/hooks/pre-push"
printf %s 'Sup3r-S3cret-Pass!' | wskit secret set TEST_ADMIN_PASS >/dev/null
printf %s "it's-prod-xyz-123456789" | wskit secret set AWS_SECRET --file prod/backend.env >/dev/null
check "secret set ghi agent.env 600" "grep -q '^TEST_ADMIN_PASS=' $SEC/agent.env && test \$(stat -c %a $SEC/agent.env) = 600"
check "secret set giữ giá trị có dấu nháy" "bash -c 'source $SEC/prod/backend.env && test \"\$AWS_SECRET\" = \"it'\\''s-prod-xyz-123456789\"'"
printf %s 'N3w-S3cret-Pass!' | wskit secret set TEST_ADMIN_PASS >/dev/null
check "secret set ghi đè, không nhân đôi" "test \$(grep -c '^TEST_ADMIN_PASS=' $SEC/agent.env) -eq 1"
check "secret list chỉ có tên" "wskit secret list | grep -q AWS_SECRET && ! wskit secret list | grep -q prod-xyz"
check "CLAUDE.md chỉ có tên biến" "grep -q 'TEST_ADMIN_PASS' CLAUDE.md && ! grep -q 'N3w' CLAUDE.md && grep -q 'prod/backend.env' CLAUDE.md"
ENVF="$T/claude-env"; : > "$ENVF"
echo "{\"cwd\":\"$W\"}" | CLAUDE_ENV_FILE="$ENVF" python3 "$KIT/hooks/claude/session_env.py"
check "SessionStart nạp agent.env" "bash -c 'source $ENVF && test \"\$TEST_ADMIN_PASS\" = N3w-S3cret-Pass!'"
printf %s 'tok-added-later-123' | wskit secret set LATE_TOKEN >/dev/null
check "biến thêm giữa phiên có ngay" "bash -c 'source $ENVF && test -n \"\$LATE_TOKEN\"'"

B="$W/codementor-backend"
check "md: hỏi khi tạo plan ở root repo" "asks guard_md.py '{\"tool_name\":\"Write\",\"cwd\":\"$B\",\"tool_input\":{\"file_path\":\"$B/PLAN-auth.md\"}}'"
check "md: không chặn cứng" "! hook guard_md.py '{\"tool_name\":\"Write\",\"cwd\":\"$B\",\"tool_input\":{\"file_path\":\"$B/PLAN-auth.md\"}}' | grep -q deny"
check "md: cho phép .workspace/plans" "silent guard_md.py '{\"tool_name\":\"Write\",\"cwd\":\"$W\",\"tool_input\":{\"file_path\":\"$W/.workspace/plans/x.md\"}}'"
check "md: cho phép docs/adr" "silent guard_md.py '{\"tool_name\":\"Write\",\"cwd\":\"$B\",\"tool_input\":{\"file_path\":\"$B/docs/adr/0001-kafka.md\"}}'"
echo old > "$B/OLD.md"
check "md: sửa file .md có sẵn" "silent guard_md.py '{\"tool_name\":\"Write\",\"cwd\":\"$B\",\"tool_input\":{\"file_path\":\"$B/OLD.md\"}}'"
check "md: ngoài workspace không can thiệp" "silent guard_md.py '{\"tool_name\":\"Write\",\"cwd\":\"/tmp\",\"tool_input\":{\"file_path\":\"/tmp/x.md\"}}'"

READ_ENV="{\"file_path\":\"$SEC/agent.env\"}"
check "secret: hỏi khi Read kho" "pre Read $W '$READ_ENV' | python3 $KIT/hooks/claude/guard_secrets.py | grep -q '\"ask\"'"
post Read "$W" "$READ_ENV" | python3 "$KIT/hooks/claude/guard_secrets.py"
check "secret: đã đồng ý thì không hỏi lại trong phiên" "test -z \"\$(pre Read $W '$READ_ENV' | python3 $KIT/hooks/claude/guard_secrets.py)\""
check "secret: file khác vẫn hỏi" "pre Read $W '{\"file_path\":\"$SEC/prod/backend.env\"}' | python3 $KIT/hooks/claude/guard_secrets.py | grep -q PRODUCTION"
check "secret: phiên khác vẫn hỏi" "pre Read $W '$READ_ENV' | sed s/s1/s2/ | python3 $KIT/hooks/claude/guard_secrets.py | grep -q '\"ask\"'"
check "secret: Read README kho không hỏi" "test -z \"\$(pre Read $W '{\"file_path\":\"$SEC/README.md\"}' | python3 $KIT/hooks/claude/guard_secrets.py)\""
check "secret: hỏi khi cat file prod" "pre Bash $B '{\"command\":\"cat ../.workspace/secrets/prod/backend.env\"}' | python3 $KIT/hooks/claude/guard_secrets.py | grep -q '\"ask\"'"
check "secret: cat file đã đồng ý không hỏi" "test -z \"\$(pre Bash $W '{\"command\":\"cat .workspace/secrets/agent.env\"}' | python3 $KIT/hooks/claude/guard_secrets.py)\""
check "secret: source + dùng biến không hỏi" "test -z \"\$(pre Bash $B '{\"command\":\"source ../.workspace/secrets/prod/backend.env && aws s3 ls | tail -5\"}' | python3 $KIT/hooks/claude/guard_secrets.py)\""
check "secret: echo/printenv không chặn" "test -z \"\$(pre Bash $B '{\"command\":\"printenv | sort; echo \$TEST_ADMIN_PASS\"}' | python3 $KIT/hooks/claude/guard_secrets.py)\""
check "secret: hỏi khi ghi giá trị vào test" "pre Write $B '{\"file_path\":\"$B/test/login.spec.ts\",\"content\":\"pass: N3w-S3cret-Pass!\"}' | python3 $KIT/hooks/claude/guard_secrets.py | grep -q '\"ask\"'"
check "secret: tên biến không hỏi" "test -z \"\$(pre Write $B '{\"file_path\":\"$B/t.ts\",\"content\":\"process.env.TEST_ADMIN_PASS\"}' | python3 $KIT/hooks/claude/guard_secrets.py)\""
check "secret: ghi vào kho không hỏi" "test -z \"\$(pre Write $W '{\"file_path\":\"$SEC/agent.env\",\"content\":\"N3w-S3cret-Pass!\"}' | python3 $KIT/hooks/claude/guard_secrets.py)\""

check "scan sạch" "wskit scan"
echo 'const p = "N3w-S3cret-Pass!"' > "$B/leak.ts"
check "scan phát hiện rò rỉ" "! wskit scan"
git -C "$B" add leak.ts
check "pre-commit chặn commit" "! git -C $B commit -qm leak"
git -C "$B" commit -qm leak --no-verify
R="$T/remote.git"; git init -q --bare "$R"; git -C "$B" remote add origin "$R"
check "pre-push chặn push có secret" "! git -C $B push -q origin main"
git -C "$B" reset -q --hard HEAD~1
check "pre-push cho push sạch" "git -C $B push -q origin main"
echo y >> "$B/a.txt"; git -C "$B" commit -qam ok
check "pre-push nhánh đã có trên remote" "git -C $B push -q origin main"
echo "# plan" > "$B/docs-plan-x.md"
check "wskit md liệt kê plan" "wskit md | grep -q docs-plan-x.md"
wskit doctor > "$T/doc.txt" 2>&1
check "doctor cảnh báo .pem rời ở root" "grep -q codementor-ec2.pem $T/doc.txt"
check "kho secret không bị git thấy" "test -z \"\$(git -C $B status --porcelain --ignored | grep secrets)\""

echo "== repo đơn"
S="$T/wgi-website"; mkdir -p "$S/apps/client"; cd "$S"; git init -q
echo "{}" > package.json; git add .; git commit -qm init
wskit init --name wgi-website >/dev/null
check "mode single, kho trong .workspace" "grep -q 'mode = \"single\"' .workspace/wskit.toml && test -d .workspace/secrets"
check "CLAUDE.local.md có khối" "grep -q 'wskit:begin' CLAUDE.local.md && test ! -e CLAUDE.md"
check "file cá nhân bị ignore" "test -z \"\$(git status --porcelain)\""
printf %s 'tok_live_abcdef123456' | wskit secret set CMS_TOKEN >/dev/null
check "secret: hỏi khi ghi token vào config" "pre Write $S '{\"file_path\":\"$S/apps/client/next.config.js\",\"content\":\"tok_live_abcdef123456\"}' | python3 $KIT/hooks/claude/guard_secrets.py | grep -q '\"ask\"'"
mkdir -p apps/client; echo NEXT_PUBLIC_X=1 > apps/client/.env.production; git add -f apps/client/.env.production; git commit -qm env --no-verify
check "doctor báo .env.production bị track" "! wskit doctor"
sed -i 's|^allow_tracked = \[\]|allow_tracked = ["apps/client/.env.production"]|' .workspace/wskit.toml
check "doctor không lỗi" "wskit doctor"
touch Dockerfile; git add Dockerfile; git commit -qm docker
check "doctor nhắc .dockerignore thiếu .workspace" "wskit doctor | grep -q dockerignore"
echo .workspace > .dockerignore
check "doctor hết nhắc khi đã ignore" "! wskit doctor | grep -q dockerignore"

echo "== migrate bố cục cũ"
L="$T/legacy"; mkdir -p "$L/.secrets/prod" "$L/.scratch" "$L/.claude"; cd "$L"; git init -q
echo x > a; git add .; git commit -qm init
cat > .wskit.toml <<'E'
[workspace]
name = "legacy"
mode = "single"
repos = []
[markdown]
scratch_dir = ".scratch"
allow = ["**/README.md", "content/**"]
[secrets]
dirs = [".secrets"]
agent_env = "agent.env"
E
echo 'OLD_PASS=0ld-S3cret-Pass' > .secrets/agent.env
echo 'DB=prod-db-pass-123' > .secrets/prod/db.env
echo '# note' > .scratch/n.md
echo "OLD_PASS" > .secrets/.wskit-synced-keys
echo '{"env":{"OLD_PASS":"0ld-S3cret-Pass","KEEP":"1"},"permissions":{}}' > .claude/settings.local.json
printf '# wskit:begin\n.scratch/\n.wskit.toml\n.secrets/\n# wskit:end\n' >> .git/info/exclude
check "doctor báo bố cục cũ" "! wskit doctor"
wskit migrate >/dev/null
check "config chuyển vào .workspace" "test -f .workspace/wskit.toml && test ! -e .wskit.toml"
check "giữ allowlist riêng" "grep -q 'content/\*\*' .workspace/wskit.toml"
check "kho chuyển sang .workspace/secrets" "grep -q 0ld-S3cret .workspace/secrets/agent.env && test -f .workspace/secrets/prod/db.env && test ! -e .secrets"
check "scratch chuyển" "test -f .workspace/scratch/n.md && test ! -e .scratch"
check "gỡ env đã chép khỏi settings.local" "! grep -q 0ld-S3cret .claude/settings.local.json && grep -q KEEP .claude/settings.local.json"
check "exclude mới" "grep -q '^.workspace/' .git/info/exclude"
check "doctor không lỗi sau migrate" "wskit doctor > $T/doc2.txt && ! grep -q 'rộng hơn 600' $T/doc2.txt"

echo "== gỡ cài đặt"
"$KIT/install.sh" --uninstall >/dev/null
check "gỡ hook" "! grep -q hooks/claude $HOME/.claude/settings.json"
check "gỡ phím tắt của kit, giữ phím người dùng" "python3 -c \"import json;b=json.load(open('$HOME/.claude/keybindings.json'))['bindings'][0]['bindings'];assert b=={'ctrl+e':'chat:externalEditor'},b\""
check "khôi phục statusline cũ" "test ! -L $HOME/.claude/statusline.sh && grep -q 'echo mine' $HOME/.claude/statusline.sh"
check "gỡ lệnh profile" "test ! -e $HOME/.local/bin/claude-nguyen"
check "gỡ symlink" "test ! -e $HOME/.local/bin/wskit && test ! -e $HOME/.claude/skills/wskit-sync-secrets"

echo; echo "Kết quả: $PASS pass, $FAIL fail"
[ "$FAIL" -eq 0 ]

#!/usr/bin/env bash
#
# repo.sh — repository integrity. No Docker, no WordPress, no network.
#
# Checks that nothing secret is tracked, that .gitignore keeps it that way,
# that every shell script parses, that the Compose file is valid, and that the
# versions in .env.example and docs/development.md have not drifted apart.
#
# Runs locally (./bin/test repo) and in CI.

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/lib.sh"

cd "$REPO_ROOT" || die "Cannot enter $REPO_ROOT"

# ===========================================================================
suite 'Repository — .gitignore'
# ===========================================================================

for pattern in '.env' '.secrets/' '*.sql' '.mcp.json' '.claude/settings.local.json' \
               '/wp-content/' 'logs/' 'node_modules/' 'vendor/' '.DS_Store'; do
    if grep -qxF "$pattern" .gitignore; then
        _record_pass ".gitignore excludes $pattern"
    else
        _record_fail ".gitignore excludes $pattern" 'pattern not found'
    fi
done

assert_ok '.env.example is exempted from the .env* rule' \
    grep -qxF '!.env.example' .gitignore

# ===========================================================================
suite 'Repository — nothing secret is tracked'
# ===========================================================================

tracked="$(git ls-files)"

for forbidden in '^\.env$' '^\.secrets/' '\.sql$' '\.sql\.gz$' '^\.mcp\.json$' \
                 '^\.claude/settings\.local\.json$' '^wp-config\.php$' \
                 '^wp-content/' '\.pem$' '\.key$' '\.p12$'; do
    if grep -qE "$forbidden" <<<"$tracked"; then
        _record_fail "no tracked file matches $forbidden" \
            "$(grep -E "$forbidden" <<<"$tracked" | head -5)"
    else
        _record_pass "no tracked file matches $forbidden"
    fi
done

# The generated WordPress install and uploads must never appear.
for forbidden in 'wp-admin/' 'wp-includes/' 'uploads/'; do
    if grep -qF "$forbidden" <<<"$tracked"; then
        _record_fail "no tracked path contains $forbidden" \
            "$(grep -F "$forbidden" <<<"$tracked" | head -5)"
    else
        _record_pass "no tracked path contains $forbidden"
    fi
done

# ===========================================================================
suite 'Repository — no credential material in tracked content'
# ===========================================================================

# Scan tracked text files only, and skip this file — it contains the patterns.
scan_files() {
    git ls-files -z \
        | while IFS= read -r -d '' f; do
            [[ "$f" == 'tests/repo.sh' ]] && continue
            [[ -f "$f" ]] || continue
            grep -Iq . "$f" 2>/dev/null && printf '%s\n' "$f"
        done
}

readarray -t TEXT_FILES < <(scan_files)

scan_for() {
    local label="$1" pattern="$2" hits
    hits="$(grep -nEI "$pattern" "${TEXT_FILES[@]}" 2>/dev/null | head -5 || true)"
    if [[ -z "$hits" ]]; then
        _record_pass "no $label"
    else
        _record_fail "no $label" "$hits"
    fi
}

scan_for 'PEM private key'          '-----BEGIN [A-Z ]*PRIVATE KEY-----'
scan_for 'AWS access key id'        'AKIA[0-9A-Z]{16}'
scan_for 'GitHub token'             'gh[pousr]_[A-Za-z0-9]{36}'
scan_for 'Anthropic API key'        'sk-ant-[A-Za-z0-9_-]{20,}'
scan_for 'hard-coded Basic auth header' 'Authorization:[[:space:]]*Basic[[:space:]]+[A-Za-z0-9+/]{16,}={0,2}'
# A WordPress Application Password is 24 characters, shown in 6 chunks of 4.
scan_for 'WordPress Application Password' '\b([A-Za-z0-9]{4} ){5}[A-Za-z0-9]{4}\b'

# ===========================================================================
suite 'Repository — .env.example holds no real secrets'
# ===========================================================================

for var in WP_ADMIN_PASSWORD MYSQL_PASSWORD MYSQL_ROOT_PASSWORD; do
    assert_eq "$var in .env.example is a CHANGE_ME placeholder" 'CHANGE_ME' \
        "$(grep -E "^${var}=" .env.example | cut -d= -f2- | tr -d '\r')"
done

# ===========================================================================
suite 'Repository — shell scripts'
# ===========================================================================

for script in bin/setup bin/start bin/stop bin/reset bin/status bin/logs \
              bin/test bin/connect bin/wp bin/audit bin/ability-gate bin/seed bin/lib.sh \
              tests/lib.sh tests/smoke.sh tests/integration.sh \
              tests/agent.sh tests/claude-code.sh tests/repo.sh \
              docker/wordpress/bin/wp docker/wordpress/bin/wp-provision \
              docker/wordpress/bin/wp-app-password docker/wordpress/bin/wp-agent-role; do
    if [[ -f "$script" ]]; then
        assert_ok "$script parses" bash -n "$script"
    else
        _record_fail "$script parses" 'file is missing'
    fi
done

for script in bin/setup bin/start bin/stop bin/reset bin/status bin/logs \
              bin/test bin/connect bin/wp bin/audit bin/ability-gate bin/seed; do
    if [[ "$(git ls-files -s "$script" | cut -d' ' -f1)" == '100755' ]]; then
        _record_pass "$script is tracked as executable"
    else
        _record_fail "$script is tracked as executable" \
            "mode $(git ls-files -s "$script" | cut -d' ' -f1); fix with git update-index --chmod=+x $script"
    fi
done

# ===========================================================================
suite 'Repository: write approval gate'
# ===========================================================================

# Pin the login file so a local ./bin/connect does not change the results.
export ABILITY_GATE_LOGIN_FILE=/nonexistent
unset ABILITY_GATE
gate() { printf '%s' "$2" | bash bin/ability-gate "$1" 2>/dev/null; }
execute() { printf '{"tool_name":"mcp__wordpress__mcp-adapter-execute-ability","tool_input":{"ability_name":"%s","parameters":{}}}' "$1"; }
execute_cursor() { printf '{"tool_name":"mcp-adapter-execute-ability","tool_input":"{\\"ability_name\\":\\"%s\\"}"}' "$1"; }
confirm() { printf '{"tool_name":"mcp__wordpress__execute-ability-with-confirmation","tool_input":{"ability_name":"%s","parameters":{}}}' "$1"; }
confirm_cursor() { printf '{"tool_name":"execute-ability-with-confirmation","tool_input":"{\\"ability_name\\":\\"%s\\"}"}' "$1"; }

for ability in "$ABILITY_NS/get-posts" "$ABILITY_NS/rest-get" "$ABILITY_NS/get-custom-css" "miriamschwab/get-posts" "miriamschwab/get-custom-css" "$ABILITY_NS/preview-post-update" core/get-site-info; do
    assert_eq "gate lets the read $ability through (Claude Code)" '' "$(gate claude "$(execute "$ability")")"
    assert_eq "gate lets the read $ability through (Cursor)" 'allow' \
        "$(gate cursor "$(execute_cursor "$ability")" | jq -r '.permission')"
done

for ability in "$ABILITY_NS/create-post" "$ABILITY_NS/apply-post-update" "$ABILITY_NS/trash-post" \
               "$ABILITY_NS/rest-write" "$ABILITY_NS/update-custom-css" "miriamschwab/update-custom-css" "miriamschwab/create-post" \
               "$ABILITY_NS/request-media-upload" "miriamschwab/request-media-upload" "$ABILITY_NS/install-plugin" other/get-anything \
               "$ABILITY_NS/get-unknown-write" core/get-unknown-write ''; do
    assert_eq "gate asks before ${ability:-an unnamed ability} (Claude Code)" 'ask' \
        "$(gate claude "$(execute "$ability")" | jq -r '.hookSpecificOutput.permissionDecision')"
    assert_eq "gate asks before ${ability:-an unnamed ability} (Cursor)" 'ask' \
        "$(gate cursor "$(execute_cursor "$ability")" | jq -r '.permission')"
done

# MS WP Abilities 1.17 runs eight abilities only through its confirmation tool.
# The gate asks before every call to it, whatever the ability.
for ability in "$ABILITY_NS/trash-post" "$ABILITY_NS/apply-post-update" "$ABILITY_NS/get-posts" ''; do
    assert_eq "gate asks before the confirmation tool runs ${ability:-an unnamed ability} (Claude Code)" 'ask' \
        "$(gate claude "$(confirm "$ability")" | jq -r '.hookSpecificOutput.permissionDecision')"
    assert_eq "gate asks before the confirmation tool runs ${ability:-an unnamed ability} (Cursor)" 'ask' \
        "$(gate cursor "$(confirm_cursor "$ability")" | jq -r '.permission')"
done

# ABILITY_GATE=off, exactly, turns the gate off; any other value keeps it on.
assert_eq 'ABILITY_GATE=off passes a write (Claude Code)' '' \
    "$(execute "$ABILITY_NS/create-post" | ABILITY_GATE=off bash bin/ability-gate claude 2>/dev/null)"
assert_eq 'ABILITY_GATE=off passes the confirmation tool (Claude Code)' '' \
    "$(confirm "$ABILITY_NS/trash-post" | ABILITY_GATE=off bash bin/ability-gate claude 2>/dev/null)"
assert_eq 'ABILITY_GATE=off allows a write (Cursor)' 'allow' \
    "$(execute_cursor "$ABILITY_NS/create-post" | ABILITY_GATE=off bash bin/ability-gate cursor 2>/dev/null | jq -r '.permission')"
for value in OFF Off 0 false ' off' 'off ' ''; do
    assert_eq "ABILITY_GATE='$value' keeps the gate on (Claude Code)" 'ask' \
        "$(execute "$ABILITY_NS/create-post" | ABILITY_GATE="$value" bash bin/ability-gate claude 2>/dev/null \
            | jq -r '.hookSpecificOutput.permissionDecision')"
    assert_eq "ABILITY_GATE='$value' keeps the gate on (Cursor)" 'ask' \
        "$(execute_cursor "$ABILITY_NS/create-post" | ABILITY_GATE="$value" bash bin/ability-gate cursor 2>/dev/null \
            | jq -r '.permission')"
done
assert_eq 'ABILITY_GATE=off still blocks with exit 2 when jq is missing' '2' \
    "$(execute "$ABILITY_NS/create-post" | ABILITY_GATE=off PATH="$REPO_ROOT/.no-such-dir" "$BASH" bin/ability-gate claude \
        >/dev/null 2>&1; echo $?)"

# Grok Build runs the same hook through its Claude compatibility: camelCase
# keys and server__tool names.
grok_payload() {
    jq -nc --arg t "$1" --arg a "$2" \
        '{hookEventName:"pre_tool_use",hook_event_name:"PreToolUse",toolName:$t,toolInput:{ability_name:$a,parameters:{}}}'
}
assert_eq 'gate lets a read through (Grok Build)' '' \
    "$(gate claude "$(grok_payload wordpress__mcp-adapter-execute-ability "$ABILITY_NS/get-posts")")"
assert_eq 'gate asks before a write (Grok Build)' 'ask' \
    "$(gate claude "$(grok_payload wordpress__mcp-adapter-execute-ability "$ABILITY_NS/create-post")" \
        | jq -r '.hookSpecificOutput.permissionDecision')"
assert_eq 'gate asks before the confirmation tool (Grok Build)' 'ask' \
    "$(gate claude "$(grok_payload wordpress__execute-ability-with-confirmation "$ABILITY_NS/trash-post")" \
        | jq -r '.hookSpecificOutput.permissionDecision')"
assert_eq 'gate ignores the discovery meta-tools (Grok Build)' '' \
    "$(gate claude "$(grok_payload wordpress__mcp-adapter-discover-abilities '')")"

for payload in '' '{invalid' '{}' 'null' '[]' '{"tool_name":42}' \
               '{"tool_name":""}' '{"tool_name":"discovery"} {}'; do
    assert_eq 'gate asks on a malformed hook payload (Claude Code)' 'ask' \
        "$(gate claude "$payload" | jq -r '.hookSpecificOutput.permissionDecision')"
    assert_eq 'gate asks on a malformed hook payload (Cursor)' 'ask' \
        "$(gate cursor "$payload" | jq -r '.permission')"
done

for ability in "$ABILITY_NS/get-posts"$'\r' "$ABILITY_NS/get-posts"$'\n'; do
    payload="$(jq -nc --arg ability "$ability" '{tool_name:"mcp-adapter-execute-ability",tool_input:{ability_name:$ability}}')"
    assert_eq 'gate rejects control characters in ability names (Claude Code)' 'ask' \
        "$(gate claude "$payload" | jq -r '.hookSpecificOutput.permissionDecision')"
    payload="$(jq -nc --arg ability "$ability" '{tool_name:"mcp-adapter-execute-ability",tool_input:({ability_name:$ability}|tojson)}')"
    assert_eq 'gate rejects control characters in ability names (Cursor)' 'ask' \
        "$(gate cursor "$payload" | jq -r '.permission')"
done

gate_env_file="$(mktemp)"
printf 'WP_ADMIN_USER=editor\n' > "$gate_env_file"
assert_eq 'gate names the action and the WP_ADMIN_USER login (Claude Code)' \
    'WordPress write: ms-wp-abilities/create-post, as editor. Approve only if this matches what you asked for.' \
    "$(execute "$ABILITY_NS/create-post" | ABILITY_GATE_ENV_FILE="$gate_env_file" bash bin/ability-gate claude \
        | jq -r '.hookSpecificOutput.permissionDecisionReason')"
assert_eq 'gate names the action and the WP_ADMIN_USER login (Cursor)' \
    'WordPress write: ms-wp-abilities/create-post, as editor. Approve only if this matches what you asked for.' \
    "$(execute_cursor "$ABILITY_NS/create-post" | ABILITY_GATE_ENV_FILE="$gate_env_file" bash bin/ability-gate cursor \
        | jq -r '.user_message')"
assert_eq 'gate falls back to admin without a .env' \
    'WordPress write: ms-wp-abilities/create-post, as admin. Approve only if this matches what you asked for.' \
    "$(execute "$ABILITY_NS/create-post" | ABILITY_GATE_ENV_FILE=/nonexistent bash bin/ability-gate claude \
        | jq -r '.hookSpecificOutput.permissionDecisionReason')"
gate_login_file="$(mktemp)"
printf 'agent-publisher\n' > "$gate_login_file"
assert_eq 'gate names the login ./bin/connect recorded (Claude Code)' \
    'WordPress write: ms-wp-abilities/create-post, as agent-publisher. Approve only if this matches what you asked for.' \
    "$(execute "$ABILITY_NS/create-post" \
        | ABILITY_GATE_ENV_FILE="$gate_env_file" ABILITY_GATE_LOGIN_FILE="$gate_login_file" bash bin/ability-gate claude \
        | jq -r '.hookSpecificOutput.permissionDecisionReason')"
assert_eq 'gate names the login ./bin/connect recorded (Cursor)' \
    'WordPress write: ms-wp-abilities/create-post, as agent-publisher. Approve only if this matches what you asked for.' \
    "$(execute_cursor "$ABILITY_NS/create-post" \
        | ABILITY_GATE_ENV_FILE="$gate_env_file" ABILITY_GATE_LOGIN_FILE="$gate_login_file" bash bin/ability-gate cursor \
        | jq -r '.user_message')"

# Each client reads its own record, so one client's connect does not relabel
# the other's prompts. A temp copy of the gate finds them in its own .secrets/.
gate_dir="$(mktemp -d)"
mkdir "$gate_dir/bin" "$gate_dir/.secrets"
cp bin/ability-gate "$gate_dir/bin/ability-gate"
printf 'claude-login\n' > "$gate_dir/.secrets/mcp-login"
printf 'cursor-login\n' > "$gate_dir/.secrets/mcp-login-print"
assert_eq 'gate reads .secrets/mcp-login for Claude Code' \
    'WordPress write: ms-wp-abilities/create-post, as claude-login. Approve only if this matches what you asked for.' \
    "$(execute "$ABILITY_NS/create-post" \
        | env -u ABILITY_GATE_LOGIN_FILE ABILITY_GATE_ENV_FILE="$gate_env_file" bash "$gate_dir/bin/ability-gate" claude \
        | jq -r '.hookSpecificOutput.permissionDecisionReason')"
assert_eq 'gate reads .secrets/mcp-login-print for Cursor' \
    'WordPress write: ms-wp-abilities/create-post, as cursor-login. Approve only if this matches what you asked for.' \
    "$(execute_cursor "$ABILITY_NS/create-post" \
        | env -u ABILITY_GATE_LOGIN_FILE ABILITY_GATE_ENV_FILE="$gate_env_file" bash "$gate_dir/bin/ability-gate" cursor \
        | jq -r '.user_message')"
rm -f "$gate_dir/bin/ability-gate" "$gate_dir/.secrets/mcp-login" "$gate_dir/.secrets/mcp-login-print"
rmdir "$gate_dir/bin" "$gate_dir/.secrets" "$gate_dir"
rm -f "$gate_env_file" "$gate_login_file"

# Without jq the gate must block (exit 2), never fail open. The empty PATH
# hides jq; the shell runs from its absolute path.
for client in claude cursor; do
    assert_eq "gate blocks with exit 2 when jq is missing ($client)" '2' \
        "$(execute "$ABILITY_NS/create-post" | PATH="$REPO_ROOT/.no-such-dir" "$BASH" bin/ability-gate "$client" \
            >/dev/null 2>&1; echo $?)"
done

assert_eq 'gate asks on an unreadable payload' 'ask' \
    "$(gate claude '{"tool_name":"mcp__wordpress__mcp-adapter-execute-ability"}' | jq -r '.hookSpecificOutput.permissionDecision')"
assert_eq 'gate ignores the discovery meta-tools' '' \
    "$(gate claude '{"tool_name":"mcp__wordpress__mcp-adapter-discover-abilities","tool_input":{}}')"
assert_eq 'Claude Code settings wire the gate to execute-ability and the confirmation tool' \
    '__(mcp-adapter-execute-ability|execute-ability-with-confirmation)$' \
    "$(jq -r '.hooks.PreToolUse[0].matcher' .claude/settings.json)"
assert_eq 'Cursor hooks run the gate fail-closed' 'true' \
    "$(jq -r '.hooks.beforeMCPExecution[0].failClosed' .cursor/hooks.json)"

# ===========================================================================
suite 'Repository — documented files exist'
# ===========================================================================

for f in README.md CLAUDE.md AGENTS.md llms.txt CHANGELOG.md LICENSE NOTICE Makefile docker-compose.yml \
         .env.example .gitignore .gitattributes netlify.toml \
         CONTRIBUTING.md SECURITY.md CODE_OF_CONDUCT.md \
         .github/workflows/test.yml .github/workflows/deploy.yml .github/dependabot.yml \
         .github/CODEOWNERS .github/PULL_REQUEST_TEMPLATE.md \
         .github/ISSUE_TEMPLATE/config.yml .github/ISSUE_TEMPLATE/1-bug.yml \
         .github/ISSUE_TEMPLATE/2-feature.yml .github/ISSUE_TEMPLATE/3-question.yml \
         .cursor/AGENTS.md .cursor/hooks.json .claude/settings.json .codex/config.toml \
         .claude/skills/wp-harness-mcp/SKILL.md \
         docs/README.md docs/AGENTS.md docs/abilities.md docs/approval-gate.md docs/agent-skills.md docs/architecture.md docs/claude-code.md docs/codex.md docs/cursor.md docs/development.md docs/grok.md \
         docs/remote-site.md docs/security.md docs/troubleshooting.md \
         docs/agents/README.md docs/agents/agent-contract.md docs/agents/runtime-policy.md \
         .github/brand/README.md .github/brand/brand.config.json .github/brand/render.mjs \
         .github/brand/readme-light.svg .github/brand/readme-light.png \
         .github/brand/readme-dark.svg .github/brand/readme-dark.png \
         .github/brand/social.svg .github/brand/social.png \
         .github/brand/og.svg .github/brand/og.jpg \
         site/index.html site/privacy.html site/404.html site/500.html \
         site/.well-known/security.txt site/.well-known/api-catalog \
         site/.htaccess site/js/matomo.js site/js/site.js \
         examples/README.md examples/inspect-site.md examples/create-content.md \
         examples/modify-content.md examples/media.md examples/theme.md \
         examples/plugins.md examples/site-development.md \
         docker/wordpress/Dockerfile docker/wordpress/wp-cli.yml \
         docker/wordpress/apache-wordpress.conf \
         docker/wordpress/ability-command-autoload.php \
         docker/wordpress/bin/wp docker/wordpress/bin/wp-provision \
         docker/wordpress/bin/wp-app-password docker/wordpress/bin/wp-agent-role; do
    # On disk and in the index: an over-broad .gitignore rule would otherwise
    # silently drop tracked infrastructure.
    if [[ ! -f "$f" ]]; then
        _record_fail "$f is tracked" 'file is missing'
    elif grep -qxF "$f" <<<"$tracked"; then
        _record_pass "$f is tracked"
    else
        _record_fail "$f is tracked" "$(git check-ignore -v "$f" 2>/dev/null || echo 'not in the index')"
    fi
done

assert_ok 'wp-harness-mcp discovery link is tracked' \
    git ls-files --error-unmatch .agents/skills/wp-harness-mcp
assert_ok 'wp-harness-mcp discovery link resolves to the canonical skill' \
    cmp .claude/skills/wp-harness-mcp/SKILL.md .agents/skills/wp-harness-mcp/SKILL.md

shopt -s nullglob
site_styles=(site/styles.*.css)
shopt -u nullglob
if (( ${#site_styles[@]} == 1 )) && grep -qxF "${site_styles[0]}" <<<"$tracked"; then
    _record_pass "site/styles.*.css is tracked (${site_styles[0]})"
elif (( ${#site_styles[@]} == 0 )); then
    _record_fail 'site/styles.*.css is tracked' 'no fingerprinted stylesheet'
elif (( ${#site_styles[@]} > 1 )); then
    _record_fail 'site/styles.*.css is tracked' "expected one file, found: ${site_styles[*]}"
else
    _record_fail 'site/styles.*.css is tracked' "$(git check-ignore -v "${site_styles[0]}" 2>/dev/null || echo 'not in the index')"
fi

# ===========================================================================
suite 'Repository: audit failure handling'
command_dir="$(mktemp -d)"
mkdir "$command_dir/bin"
cp bin/audit "$command_dir/bin/"
cat > "$command_dir/bin/lib.sh" <<'SH'
set -euo pipefail
require_docker() { :; }
require_env() { :; }
container_running() { return 0; }
step() { :; }
ok() { :; }
info() { printf '%s\n' "$*"; }
die() { printf '%s\n' "$*" >&2; exit 1; }
site_url() { printf 'http://localhost:8080'; }
mcp_endpoint() { printf 'http://localhost:8080/wp-json/mcp/mcp-adapter-default-server'; }
wp_cli() {
    case "${MOCK_AUDIT:-existing}" in
        existing) printf '[{"time":1,"user":2,"ability":"miriamschwab/create-post","values":{"post_id":3}}]' ;;
        missing) [[ "$1" == eval ]] || return 1; printf '[]' ;;
        failed) return 1 ;;
        partial) printf '[{"time":'; return 1 ;;
        invalid) printf '{"error":"not a log"}' ;;
    esac
}
SH
assert_eq 'absent audit option returns an empty array' '[]' "$(MOCK_AUDIT=missing bash "$command_dir/bin/audit" --json | jq -c .)"
assert_eq 'absent audit option reports an empty log' 'No writes recorded yet.' "$(MOCK_AUDIT=missing bash "$command_dir/bin/audit")"
assert_eq 'audit preserves existing JSON entries' '[{"time":1,"user":2,"ability":"miriamschwab/create-post","values":{"post_id":3}}]' "$(MOCK_AUDIT=existing bash "$command_dir/bin/audit" --json | jq -c .)"
for failure in failed partial invalid; do
    assert_fails "audit rejects $failure retrieval" env MOCK_AUDIT="$failure" bash "$command_dir/bin/audit" --json
done
rm -f "$command_dir/bin/audit" "$command_dir/bin/lib.sh"
rmdir "$command_dir/bin" "$command_dir"

suite 'Repository: website host and analytics'
# ===========================================================================

SITE_URL='https://wpagent.marcopontili.com'
MATOMO_URL='https://mt.marcopontili.com'

if grep -rqF 'netlify.app' site; then
    _record_fail 'no Netlify URL under site/' "$(grep -rnF 'netlify.app' site | head -5)"
else
    _record_pass 'no Netlify URL under site/'
fi

for f in site/index.html site/privacy.html; do
    page="${f#site/}"
    [[ "$page" == 'index.html' ]] && page=''
    assert_ok "$f canonical is $SITE_URL/$page" \
        grep -qF "<link rel=\"canonical\" href=\"$SITE_URL/$page\">" "$f"
done

for f in site/robots.txt site/sitemap.xml site/llms.txt site/index.md \
    site/.well-known/security.txt site/.well-known/api-catalog; do
    assert_ok "$f names $SITE_URL" grep -qF "$SITE_URL" "$f"
done

for f in site/*.html; do
    assert_ok "$f loads the self-hosted Matomo script" \
        grep -qF '<script src="/js/matomo.js" defer></script>' "$f"
    assert_fails "$f has no inline executable script" \
        grep -qE '<script>|<script (defer|async)?>' "$f"
done

assert_ok 'matomo.js loads the self-hosted Tag Manager container' \
    grep -qE "$MATOMO_URL/c/[A-Za-z0-9]{8}\.js" site/js/matomo.js

csp="$(grep -m1 'Content-Security-Policy' site/.htaccess)"
for directive in script-src connect-src img-src; do
    assert_ok "site/.htaccess CSP $directive allows $MATOMO_URL" \
        grep -qE "$directive [^;]*$MATOMO_URL" <<<"$csp"
done
assert_fails "site/.htaccess CSP has no unsafe-inline" grep -qF 'unsafe-inline' <<<"$csp"

# ===========================================================================
suite 'Repository: website metadata'
# ===========================================================================

# Lengths in characters, not bytes (jq counts code points): titles 30-65,
# descriptions 70-160, the bounds search results show without truncation.
check_length() {
    local label="$1" text="$2" min="$3" max="$4" len
    len="$(jq -Rr 'length' <<<"$text")"
    if [[ -n "$text" ]] && (( len >= min && len <= max )); then
        _record_pass "$label is $min-$max characters ($len)"
    else
        _record_fail "$label is $min-$max characters" "${len:-0}: $text"
    fi
}

for f in site/*.html; do
    check_length "$f title" \
        "$(sed -n 's|.*<title>\(.*\)</title>.*|\1|p' "$f" | head -1)" 30 65
    check_length "$f description" \
        "$(sed -n 's|.*<meta name="description" content="\([^"]*\)">.*|\1|p' "$f" | head -1)" 70 160
done

# Every JSON-LD block parses, and every bare {"@id": ...} reference points at
# a node some page defines.
ld_json() { sed -n '/<script type="application\/ld+json">/,/<\/script>/{/<script\|<\/script>/d;p}' "$1"; }
ld_defined=''
for f in site/*.html; do
    grep -qF 'application/ld+json' "$f" || continue
    if ld_json "$f" | jq -e . >/dev/null 2>&1; then
        _record_pass "$f JSON-LD parses"
        ld_defined+="$(ld_json "$f" | jq -r '.. | objects | select(has("@type") and has("@id")) | .["@id"]')"$'\n'
    else
        _record_fail "$f JSON-LD parses" "$(ld_json "$f" | jq . 2>&1 | head -3)"
    fi
done
assert_ok 'site/index.html has JSON-LD' grep -qF 'application/ld+json' site/index.html
for f in site/*.html; do
    grep -qF 'application/ld+json' "$f" || continue
    missing="$(ld_json "$f" | jq -r '.. | objects | select(keys == ["@id"]) | .["@id"]' 2>/dev/null \
        | sort -u | grep -vxF -f <(grep -v '^$' <<<"$ld_defined") || true)"
    if [[ -z "$missing" ]]; then
        _record_pass "$f JSON-LD @id references resolve"
    else
        _record_fail "$f JSON-LD @id references resolve" "$missing"
    fi
done

assert_ok 'deploy.yml uploads only ./site/' \
    bash -c "! grep -E 'local-dir:' .github/workflows/deploy.yml | grep -vqF './site/'"
assert_ok 'deploy.yml purges the wpagent host' \
    grep -qF '"hosts":["wpagent.marcopontili.com"]' .github/workflows/deploy.yml

# ===========================================================================
suite 'Repository — versions agree between .env.example and docs/development.md'
# ===========================================================================

versions_doc="$(cat docs/development.md)"
for var in MCP_ADAPTER_VERSION MS_WP_ABILITIES_VERSION WP_CLI_VERSION \
           WP_CLI_ABILITY_COMMAND_VERSION WORDPRESS_IMAGE MARIADB_IMAGE; do
    value="$(grep -E "^${var}=" .env.example | cut -d= -f2- | tr -d '\r')"
    if [[ -z "$value" ]]; then
        _record_fail "$var is set in .env.example" 'missing'
    else
        assert_contains "docs/development.md documents $var=$value" "$versions_doc" "$value"
    fi
done

# ===========================================================================
suite 'Repository: CLI help without runtime prerequisites'
help_dir="$(mktemp -d)"
mkdir "$help_dir/bin" "$help_dir/mock"
cp bin/connect bin/seed bin/lib.sh "$help_dir/bin/"
printf '#!/usr/bin/env bash\nexit 97\n' > "$help_dir/mock/docker"
chmod +x "$help_dir/mock/docker"
for command in connect seed; do
    for flag in --help -h; do
        assert_ok "$command $flag works without .env or Docker" \
            env PATH="$help_dir/mock:$PATH" bash "$help_dir/bin/$command" "$flag"
    done
    assert_contains "$command help prints usage" \
        "$(env PATH="$help_dir/mock:$PATH" bash "$help_dir/bin/$command" --help)" "./bin/$command"
    assert_contains "$command reports invalid options before runtime checks" \
        "$(env PATH="$help_dir/mock:$PATH" bash "$help_dir/bin/$command" --unknown 2>&1 || true)" \
        'Unknown option: --unknown'
done
rm -f "$help_dir/bin/connect" "$help_dir/bin/seed" "$help_dir/bin/lib.sh" "$help_dir/mock/docker"
rmdir "$help_dir/bin" "$help_dir/mock" "$help_dir"

suite 'Repository: startup failure handling'
command_dir="$(mktemp -d)"
mkdir "$command_dir/bin"
cp bin/start "$command_dir/bin/"
cat > "$command_dir/bin/lib.sh" <<'SH'
set -euo pipefail
require_docker() { :; }
require_env() { :; }
container_running() { return 0; }
step() { :; }
ok() { :; }
info() { printf '%s\n' "$*"; }
die() { printf '%s\n' "$*" >&2; exit 1; }
site_url() { printf 'http://localhost:8080'; }
mcp_endpoint() { printf 'http://localhost:8080/wp-json/mcp/mcp-adapter-default-server'; }
require_loopback_bindings() {
    [[ "${MOCK_BINDINGS:-safe}" == safe ]] || die 'Non-loopback publish refused.'
    printf 'checked\n' > "$MOCK_START_TRACE"
}
dc() { printf 'started\n' >> "$MOCK_START_TRACE"; }
SH
assert_fails 'start refuses unsafe bindings' env MOCK_BINDINGS=unsafe MOCK_START_TRACE="$command_dir/trace" bash "$command_dir/bin/start"
assert_fails 'refused start never invokes Compose up' test -e "$command_dir/trace"
assert_ok 'start accepts loopback bindings' env MOCK_BINDINGS=safe MOCK_START_TRACE="$command_dir/trace" bash "$command_dir/bin/start"
assert_eq 'bindings are checked before startup' $'checked\nstarted' "$(cat "$command_dir/trace")"
rm -f "$command_dir/trace"
rm -f "$command_dir/bin/start" "$command_dir/bin/lib.sh"
rmdir "$command_dir/bin" "$command_dir"

suite 'Repository — Docker Compose'
# ===========================================================================

if have docker && docker info >/dev/null 2>&1 && [[ -f "$ENV_FILE" ]]; then
    assert_ok 'docker-compose.yml is valid' dc config --quiet
    assert_ok 'Compose ports and network_mode stay loopback-safe' check_loopback_bindings
    binding="$(dc config --format json 2>/dev/null \
        | jq -r '.services.wordpress.ports[0].host_ip // empty' || true)"
    assert_eq 'the WordPress port binds to loopback' '127.0.0.1' "$binding"
    binding="$(dc config --format json 2>/dev/null \
        | jq -r '.services.db.ports[0].host_ip // empty' || true)"
    assert_eq 'the database port binds to loopback' '127.0.0.1' "$binding"
    host_modes="$(dc config --format json 2>/dev/null \
        | jq -r '[.services[]? | select((.network_mode // "") == "host") | .] | length' || true)"
    assert_eq 'no service uses network_mode: host' '0' "$host_modes"
else
    note 'Docker or .env unavailable — skipping Compose validation'
fi

# Guard against the bindings being widened in the source file itself.
assert_fails 'no service publishes on 0.0.0.0' \
    grep -qE '^\s*-\s*["'\'']?0\.0\.0\.0:' docker-compose.yml
assert_fails 'no service sets network_mode: host in the base file' \
    grep -qEi '^\s*network_mode:\s*["'\'']?host["'\'']?\s*$' docker-compose.yml

# ===========================================================================
suite 'Repository: resolved Compose environment'

check_resolved_environment() (
    local fixture
    fixture="$(mktemp -d "$REPO_ROOT/tmp/env-regression.XXXXXX")"
    trap 'rm -f "$fixture/.env" "$fixture/compose.yaml"; rmdir "$fixture"' EXIT
    printf '%s\n' 'WP_PORT="8080"' "WP_ADMIN_USER='local-admin'" \
        'MCP_SERVER_NAME="${WP_ADMIN_USER}-mcp"' > "$fixture/.env"
    printf '%s\n' 'name: env-regression' 'services:' '  wordpress:' \
        '    image: example' '    ports:' \
        '      - "127.0.0.1:${WP_PORT:-8080}:80"' > "$fixture/compose.yaml"
    unset WP_PORT WP_ADMIN_USER MCP_SERVER_NAME COMPOSE_FILE COMPOSE_ENV_FILES COMPOSE_PROJECT_NAME
    dc() { ( cd "$fixture" && docker compose "$@" ); }
    [[ "$(env_get WP_PORT 8080)" == '8080' ]] || die 'Quoted port was not resolved.'
    [[ "$(role_login admin)" == 'local-admin' ]] || die 'Quoted login was not resolved.'
    [[ "$(env_get MCP_SERVER_NAME wordpress)" == 'local-admin-mcp' ]] || die 'Interpolation was not resolved.'
    [[ "$(WP_PORT=9090 site_url)" == 'http://localhost:9090' ]] || die 'Shell override was ignored.'
    [[ "$(WP_PORT='' env_get WP_PORT 8080)" == '8080' ]] || die 'Empty port did not use the default.'
    [[ "$(env_get UNSET_HARNESS_TEST_KEY fallback)" == 'fallback' ]] || die 'Missing key did not use the default.'
    dc() { return 73; }
    if site_url >/dev/null 2>&1 || mcp_endpoint >/dev/null 2>&1; then
        die 'URL helpers hid a Compose configuration failure.'
    fi
)

if have docker; then
    mkdir -p "$REPO_ROOT/tmp"
    assert_ok 'environment reads match Compose quoting, interpolation, overrides and failures' check_resolved_environment
else
    note 'Docker CLI unavailable: skipping resolved environment checks'
fi



suite 'Repository — secret file modes (when the FS enforces them)'
# ===========================================================================

# Probe whether chmod sticks on this repo mount (WSL /mnt/c often does not).
mode_probe="$REPO_ROOT/.mode-probe.$$"
: >"$mode_probe"
chmod 600 "$mode_probe" 2>/dev/null || true
probe_mode="$(stat -c '%a' "$mode_probe" 2>/dev/null || stat -f '%OLp' "$mode_probe" 2>/dev/null || echo '')"
rm -f "$mode_probe"
probe_mode="${probe_mode#0}"

if [[ "$probe_mode" != '600' ]]; then
    note 'filesystem does not enforce Unix modes — skipping secret mode asserts'
else
    if [[ -d "$REPO_ROOT/.secrets" ]]; then
        dir_mode="$(stat -c '%a' "$REPO_ROOT/.secrets" 2>/dev/null || stat -f '%OLp' "$REPO_ROOT/.secrets")"
        dir_mode="${dir_mode#0}"
        if [[ "$dir_mode" == '700' ]]; then
            _record_pass '.secrets is mode 700'
        else
            _record_fail '.secrets is mode 700' "mode=$dir_mode"
        fi
    else
        note '.secrets/ absent — run ./bin/setup to create it'
    fi
    if [[ -f "$REPO_ROOT/.env" ]]; then
        env_mode="$(stat -c '%a' "$REPO_ROOT/.env" 2>/dev/null || stat -f '%OLp' "$REPO_ROOT/.env")"
        env_mode="${env_mode#0}"
        if [[ "$env_mode" == '600' ]]; then
            _record_pass '.env is mode 600'
        else
            _record_fail '.env is mode 600' "mode=$env_mode"
        fi
    fi
    if [[ -f "$REPO_ROOT/.secrets/application-password" ]]; then
        pw_mode="$(stat -c '%a' "$REPO_ROOT/.secrets/application-password" 2>/dev/null \
            || stat -f '%OLp' "$REPO_ROOT/.secrets/application-password")"
        pw_mode="${pw_mode#0}"
        if [[ "$pw_mode" == '600' ]]; then
            _record_pass 'application-password is mode 600'
        else
            _record_fail 'application-password is mode 600' "mode=$pw_mode"
        fi
    fi
fi

suite 'Repository: selected-agent test runner'

check_agent_runner() (
    local fixture expected actual
    fixture="$(mktemp -d)"
    trap 'rm -f "$fixture/bin/test" "$fixture/bin/lib.sh" "$fixture/tests/repo.sh" "$fixture/tests/smoke.sh" "$fixture/tests/integration.sh" "$fixture/tests/agent.sh" "$fixture/trace"; rmdir "$fixture/bin" "$fixture/tests" "$fixture"' EXIT
    mkdir "$fixture/bin" "$fixture/tests"
    cp bin/test "$fixture/bin/test"
    cat > "$fixture/bin/lib.sh" <<'SH'
set -euo pipefail
REPO_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
C_BOLD=''; C_RESET=''; C_GREEN=''; C_RED=''
die() { printf '%s\n' "$*" >&2; exit 1; }
require_docker() { :; }
require_env() { :; }
container_running() { return 0; }
have() { [[ "$1" != "${MOCK_MISSING_CLIENT:-}" ]]; }
SH
    for suite_name in repo smoke integration; do
        printf 'printf "%%s\\n" "%s" >> "$MOCK_RUN_TRACE"\n' "$suite_name" > "$fixture/tests/$suite_name.sh"
    done
    cat > "$fixture/tests/agent.sh" <<'SH'
printf 'agent:%s\n' "$1" >> "$MOCK_RUN_TRACE"
exit "${MOCK_AGENT_STATUS:-0}"
SH
    export MOCK_RUN_TRACE="$fixture/trace"
    bash "$fixture/bin/test" >/dev/null
    expected=$'repo\nsmoke\nintegration'
    actual="$(cat "$MOCK_RUN_TRACE")"
    [[ "$actual" == "$expected" ]] || die 'Default tests invoked an agent CLI.'
    for agent_client in claude-code cursor codex; do
        : > "$MOCK_RUN_TRACE"
        bash "$fixture/bin/test" --agent "$agent_client" >/dev/null
        actual="$(cat "$MOCK_RUN_TRACE")"
        [[ "$actual" == "$expected"$'\n'"agent:$agent_client" ]] || die 'Selected CLI was not used.'
    done
    : > "$MOCK_RUN_TRACE"
    bash "$fixture/bin/test" agent --agent codex >/dev/null
    [[ "$(cat "$MOCK_RUN_TRACE")" == agent:codex ]] || die 'Agent-only selection ran other suites.'
    if MOCK_MISSING_CLIENT=codex bash "$fixture/bin/test" --agent codex >/dev/null 2>&1; then
        die 'Missing selected client passed.'
    fi
    if MOCK_AGENT_STATUS=7 bash "$fixture/bin/test" agent --agent codex >/dev/null 2>&1; then
        die 'A failed selected client passed.'
    fi
    if bash "$fixture/bin/test" --agent codex --skip-agent >/dev/null 2>&1; then
        die 'Contradictory agent selection passed.'
    fi
    if bash "$fixture/bin/test" agent >/dev/null 2>&1; then
        die 'Agent selection was implicit.'
    fi
    : > "$MOCK_RUN_TRACE"
    bash "$fixture/bin/test" --skip-claude >/dev/null
    [[ "$(cat "$MOCK_RUN_TRACE")" == "$expected" ]] || die 'Legacy neutral-test alias changed.'
)
assert_ok 'runner selects each client explicitly and propagates missing or failed clients' check_agent_runner

check_agent_events() (
    source "$REPO_ROOT/tests/agent.sh"
    local fixture
    fixture="$(mktemp)"
    trap 'rm -f "$fixture"' EXIT
    printf '%s\n' '{"item":{"type":"mcp_tool_call","server":"wordpress","tool":"mcp-adapter-execute-ability","status":"completed"}}' \
        '{"item":{"type":"agent_message","text":"verified"}}' > "$fixture"
    [[ "$(agent_events_reply codex "$fixture")" == verified ]] || return 1
    printf '%s\n' '{"item":{"type":"mcp_tool_call","server":"wordpress","tool":"mcp-adapter-execute-ability","status":"failed"}}' \
        '{"item":{"type":"agent_message","text":"verified"}}' > "$fixture"
    ! agent_events_reply codex "$fixture" >/dev/null || return 1
    printf '%s\n' '{"type":"assistant","message":{"content":[{"type":"tool_use","id":"call1","name":"mcp__wordpress__mcp-adapter-execute-ability"}]}}' \
        '{"type":"user","message":{"content":[{"type":"tool_result","tool_use_id":"call1","is_error":false,"content":"ok"}]}}' \
        '{"type":"result","subtype":"success","result":"verified"}' > "$fixture"
    [[ "$(agent_events_reply claude-code "$fixture")" == verified ]] || return 1
    sed 's/"is_error":false/"is_error":true/' "$fixture" > "$fixture.failed"
    if agent_events_reply claude-code "$fixture.failed" >/dev/null; then
        rm -f "$fixture.failed"; return 1
    fi
    rm -f "$fixture.failed"
    printf '%s\n' '{"type":"assistant","message":{"content":[{"type":"tool_use","id":"call1","name":"mcp__wordpress__mcp-adapter-execute-ability"}]}}' \
        '{"type":"result","subtype":"success","result":"verified"}' > "$fixture"
    ! agent_events_reply claude-code "$fixture" >/dev/null || return 1
    printf '%s\n' '{"type":"tool_call","subtype":"completed","tool_call":{"mcpToolCall":{"args":{"serverName":"wordpress","name":"mcp-adapter-execute-ability"},"result":{"success":{"content":[]}}}}}' \
        '{"type":"result","subtype":"success","result":"verified"}' > "$fixture"
    [[ "$(agent_events_reply cursor "$fixture")" == verified ]] || return 1
    sed 's/"completed"/"started"/' "$fixture" > "$fixture.failed"
    if agent_events_reply cursor "$fixture.failed" >/dev/null; then
        rm -f "$fixture.failed"; return 1
    fi
    rm -f "$fixture.failed"
    printf '%s\n' '{"type":"tool_call","subtype":"completed","tool_call":{"shellToolCall":{"result":{"success":{}}}}}' >> "$fixture"
    ! agent_events_reply cursor "$fixture" >/dev/null || return 1
    head -n 2 "$fixture" > "$fixture.failed"
    mv "$fixture.failed" "$fixture"
    printf '%s\n' '{"type":"tool_call","subtype":"completed","tool_call":{"mcpToolCall":{"args":{"serverName":"other","name":"get-data"},"result":{"success":{"content":[]}}}}}' >> "$fixture"
    ! agent_events_reply cursor "$fixture" >/dev/null || return 1
)
assert_ok 'agent evidence requires successful matched MCP completion and rejects other tools' check_agent_events

suite 'Repository: debug-log read failures'

check_debug_log_failures() (
    local fixture output
    fixture="$(mktemp -d)"
    trap 'rm -f "$fixture/bin/logs" "$fixture/bin/lib.sh" "$fixture/debug.log" "$fixture/output"; rmdir "$fixture/bin" "$fixture"' EXIT
    mkdir "$fixture/bin"
    cp bin/logs "$fixture/bin/logs"
    cat > "$fixture/bin/lib.sh" <<'SH'
set -euo pipefail
require_docker() { :; }
require_env() { :; }
step() { :; }
info() { printf '%s\n' "$*"; }
die() { printf '%s\n' "$*" >&2; exit 1; }
wpx() {
    [[ "${MOCK_EXEC_STATUS:-0}" == 0 ]] || return "$MOCK_EXEC_STATUS"
    [[ "$1" == sh && "$2" == -c && "$5" == /var/www/html/wp-content/debug.log ]] || return 64
    sh -c "$3" "$4" "$MOCK_DEBUG_FILE" "$6"
}
SH
    export MOCK_DEBUG_FILE="$fixture/debug.log" MOCK_EXEC_STATUS=0
    if MOCK_EXEC_STATUS=42 bash "$fixture/bin/logs" --debug > "$fixture/output" 2>&1; then
        die 'A failed container command passed.'
    fi
    ! grep -qF 'No debug.log yet.' "$fixture/output" || die 'A failed container command claimed the log was missing.'
    grep -qF 'Could not read wp-content/debug.log.' "$fixture/output" || die 'A failed read had no diagnostic.'
    output="$(bash "$fixture/bin/logs" --debug)"
    [[ "$output" == 'No debug.log yet.' ]] || die 'A missing debug log was not reported accurately.'
    printf 'first\nsecond\nthird\n' > "$MOCK_DEBUG_FILE"
    output="$(bash "$fixture/bin/logs" --debug)"
    [[ "$output" == $'first\nsecond\nthird' ]] || die 'Default debug-log output changed.'
    output="$(bash "$fixture/bin/logs" --debug 2)"
    [[ "$output" == $'second\nthird' ]] || die 'The requested tail count was ignored.'
    if bash "$fixture/bin/logs" --debug invalid > "$fixture/output" 2>&1; then
        die 'A tail failure passed.'
    fi
)
assert_ok 'debug logs distinguish absent files from container and tail failures' check_debug_log_failures

suite 'Repository: Application Password command failures'

check_password_failures() (
    local fixture action output expected
    fixture="$(mktemp -d)"
    trap 'rm -f "$fixture/trace" "$fixture/stderr"; rmdir "$fixture"' EXIT
    export MOCK_PASSWORD_TRACE="$fixture/trace"
    wp() {
        case "$3" in
            list)
                printf '%s' "${MOCK_PASSWORD_IDS:-}"
                if [[ "${MOCK_LIST_STATUS:-0}" != 0 ]]; then
                    printf 'Password list failed.\n' >&2
                    return "$MOCK_LIST_STATUS"
                fi
                ;;
            delete)
                printf 'delete:%s\n' "$5" >> "$MOCK_PASSWORD_TRACE"
                return "${MOCK_DELETE_STATUS:-0}"
                ;;
            create)
                printf 'create\n' >> "$MOCK_PASSWORD_TRACE"
                printf 'new-password\n'
                ;;
            *) return 64 ;;
        esac
    }
    export -f wp
    export MOCK_LIST_STATUS=0 MOCK_DELETE_STATUS=0 MOCK_PASSWORD_IDS=''
    for action in exists delete create; do
        : > "$MOCK_PASSWORD_TRACE"
        if MOCK_PASSWORD_IDS=partial-id MOCK_LIST_STATUS=42 \
            bash docker/wordpress/bin/wp-app-password "$action" > /dev/null 2> "$fixture/stderr"; then
            die "$action hid a password-list failure."
        fi
        [[ ! -s "$MOCK_PASSWORD_TRACE" ]] || die "$action changed passwords after a list failure."
        grep -qF 'Password list failed.' "$fixture/stderr" || die "$action hid the underlying diagnostic."
    done
    if bash docker/wordpress/bin/wp-app-password exists >/dev/null; then
        die 'An empty password list counted as an existing password.'
    fi
    bash docker/wordpress/bin/wp-app-password delete || die 'Deleting an empty list failed.'
    output="$(bash docker/wordpress/bin/wp-app-password create)"
    [[ "$output" == new-password ]] || die 'Create did not print only the new password.'
    export MOCK_PASSWORD_IDS=$'first-id\nsecond-id'
    bash docker/wordpress/bin/wp-app-password exists || die 'Existing passwords were not found.'
    for action in delete create; do
        : > "$MOCK_PASSWORD_TRACE"
        bash docker/wordpress/bin/wp-app-password "$action" >/dev/null
        expected=$'delete:first-id\ndelete:second-id'
        [[ "$action" != create ]] || expected+=$'\ncreate'
        [[ "$(cat "$MOCK_PASSWORD_TRACE")" == "$expected" ]] || die "$action did not process every existing password."
        : > "$MOCK_PASSWORD_TRACE"
        if MOCK_DELETE_STATUS=43 bash docker/wordpress/bin/wp-app-password "$action" >/dev/null 2>&1; then
            die "$action hid a password-deletion failure."
        fi
        [[ "$(cat "$MOCK_PASSWORD_TRACE")" == delete:first-id ]] || die "$action continued after a deletion failure."
    done
)
assert_ok 'password commands preserve failures and stop before further mutations' check_password_failures

suite 'Repository: loopback validation failures'

check_loopback_failures() (
    local fixture safe cfg
    fixture="$(mktemp -d)"
    trap 'rm -f "$fixture/bin/lib.sh" "$fixture/.env" "$fixture/check.sh"; rmdir "$fixture/bin" "$fixture"' EXIT
    mkdir "$fixture/bin"
    cp bin/lib.sh "$fixture/bin/lib.sh"
    : > "$fixture/.env"
    cat > "$fixture/check.sh" <<'SH'
source "$1"
have() { [[ "$1" != "${MOCK_MISSING:-}" ]]; }
docker() { return 42; }
dc() {
    [[ "${MOCK_CONFIG_STATUS:-0}" == 0 ]] || return "$MOCK_CONFIG_STATUS"
    printf '%s' "$MOCK_CONFIG"
}
check_loopback_bindings
SH
    safe='{"services":{"wordpress":{"ports":[{"host_ip":"127.0.0.1"}]}}}'
    export MOCK_CONFIG="$safe" MOCK_CONFIG_STATUS=0 MOCK_MISSING=''
    bash "$fixture/check.sh" "$fixture/bin/lib.sh" || die 'Safe configuration failed without a Docker daemon.'
    for cfg in invalid-json null '{}' '{"services":{}}' \
        '{"services":{"wordpress":{"ports":"invalid"}}}' \
        '{"services":{"wordpress":{"ports":[{"host_ip":"0.0.0.0"}]}}}' \
        '{"services":{"wordpress":{"network_mode":"host"}}}'; do
        if MOCK_CONFIG="$cfg" bash "$fixture/check.sh" "$fixture/bin/lib.sh" >/dev/null 2>&1; then
            die "Invalid or unsafe configuration passed: $cfg"
        fi
    done
    if MOCK_CONFIG_STATUS=73 bash "$fixture/check.sh" "$fixture/bin/lib.sh" >/dev/null 2>&1; then
        die 'A failed Compose command passed validation.'
    fi
    for tool in docker jq; do
        if MOCK_MISSING="$tool" bash "$fixture/check.sh" "$fixture/bin/lib.sh" >/dev/null 2>&1; then
            die "Validation passed without $tool."
        fi
    done
    rm -f "$fixture/.env"
    if bash "$fixture/check.sh" "$fixture/bin/lib.sh" >/dev/null 2>&1; then
        die 'Validation passed without .env.'
    fi
)
assert_ok 'loopback validation rejects command, parsing and prerequisite failures' check_loopback_failures

test_summary

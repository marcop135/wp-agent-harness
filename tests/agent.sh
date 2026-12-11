#!/usr/bin/env bash
# Selected agent -> MCP -> WordPress, independently checked with WP-CLI.

agent_events_reply() {
    local client="$1" events="$2" result
    jq -e -s 'all(.[] | .. | objects; .is_error != true and .isError != true)' "$events" >/dev/null || return 1
    case "$client" in
        codex)
            jq -e -s 'any(.[]; .item.type == "mcp_tool_call" and .item.server == "wordpress"
                and .item.tool == "mcp-adapter-execute-ability" and .item.status == "completed")
                and all(.[]; .type != "turn.failed" and .item.type != "command_execution"
                    and .item.type != "file_change" and .item.status != "failed"
                    and (.item.type != "mcp_tool_call" or .item.server == "wordpress"))' "$events" >/dev/null || return 1
            result="$(jq -rs '[.[] | select(.item.type == "agent_message") | .item.text] | last // empty' "$events")"
            ;;
        claude-code)
            jq -e -s '([.[] | .message.content[]? | select(.type == "tool_use"
                and .name == "mcp__wordpress__mcp-adapter-execute-ability") | .id]) as $ids
                | . as $events | ($ids | length) > 0
                and all($ids[]; . as $id | any($events[] | .message.content[]?;
                    .type == "tool_result" and .tool_use_id == $id and .is_error != true))
                and all(.[] | .message.content[]? | select(.type == "tool_use");
                    .name | startswith("mcp__wordpress__"))' "$events" >/dev/null || return 1
            result="$(jq -rs '[.[] | select(.type == "result" and .subtype == "success" and .is_error != true) | .result] | last // empty' "$events")"
            ;;
        cursor)
            jq -e -s 'def toolname: (.args.name // .args.toolName // .name // .toolName // "");
                def wordpress:
                    (.args.serverName // .args.server // .serverName // .server // "") as $server
                    | if $server != "" then $server == "wordpress"
                      else (toolname | startswith("mcp__wordpress__") or startswith("wordpress:")) end;
                any(.[] | select(.type == "tool_call" and .subtype == "completed")
                    | .tool_call.mcpToolCall? // empty;
                (toolname | . == "mcp-adapter-execute-ability"
                    or . == "mcp__wordpress__mcp-adapter-execute-ability"
                    or . == "wordpress:mcp-adapter-execute-ability")
                and wordpress
                and (.result != null and .result.error? == null)
                and (.result.success? != null or (.result.content? | type) == "array"))
                and all(.[] | select(.type == "tool_call"); .tool_call
                    | has("mcpToolCall") and (.mcpToolCall | wordpress))' "$events" >/dev/null || return 1
            result="$(jq -rs '[.[] | select(.type == "result" and .subtype == "success" and .is_error != true) | .result] | last // empty' "$events")"
            ;;
        *) return 1 ;;
    esac
    [[ -n "$result" ]] || return 1
    printf '%s' "$result"
}

run_agent_suite() (
    set -euo pipefail
    local client="${1:-}" binary label endpoint scratch mcp_config output errors reply
    case "$client" in
        claude-code) binary=claude; label='Claude Code' ;;
        cursor) binary=agent; label=Cursor ;;
        codex) binary=codex; label=Codex ;;
        *) die 'Select an agent: claude-code, cursor, or codex.' ;;
    esac
    have "$binary" || die "$label CLI is not on PATH. The selected agent test cannot pass."
    require_docker
    require_env
    container_running wordpress || die 'The wordpress container is not running. Run ./bin/start.'
    endpoint="$(mcp_endpoint)"
    [[ "$endpoint" =~ ^http://(localhost|127\.0\.0\.1):[0-9]+/ ]] || die 'Agent tests require the local harness.'
    umask 077
    mkdir -p "$REPO_ROOT/tmp"
    scratch="$(mktemp -d "$REPO_ROOT/tmp/agent-e2e.XXXXXX")"
    mcp_config="$scratch/mcp.json"; output="$scratch/events.jsonl"; errors="$scratch/stderr.log"
    local title post_id='' content version theme site_title
    title="MCP Agent Test $(date +%Y%m%d-%H%M%S)-$$"
    find_agent_post() {
        wp_cli post list --post_type=page --post_status=any,trash --title="$title" --field=ID --format=csv | tr -d '\r' | head -1
    }
    cleanup_agent_test() {
        local id
        id="${post_id:-$(find_agent_post 2>/dev/null || true)}"
        if [[ "$id" =~ ^[0-9]+$ ]]; then
            wp_cli post delete "$id" --force >/dev/null 2>&1 \
                && note "Removed test content (post $id)" || warn "Could not remove test post $id."
        fi
        rm -f "$mcp_config" "$output" "$errors" "$scratch/cursor/.cursor/mcp.json"
        if [[ -d "$scratch/cursor/.cursor" ]]; then
            rmdir "$scratch/cursor/.cursor" "$scratch/cursor" 2>/dev/null || true
        fi
        rmdir "$scratch" 2>/dev/null || true
    }
    trap cleanup_agent_test EXIT
    WORDPRESS_MCP_BASIC_AUTH="Basic $(mcp_basic_auth | base64 | tr -d '\r\n')"
    export WORDPRESS_MCP_BASIC_AUTH
    jq -cn --arg url "$endpoint" '{mcpServers:{wordpress:{type:"http",url:$url,
        headers:{Authorization:env.WORDPRESS_MCP_BASIC_AUTH}}}}' > "$mcp_config"
    if [[ "$client" == cursor ]]; then
        mkdir -p "$scratch/cursor/.cursor"
        jq 'del(.mcpServers.wordpress.type)' "$mcp_config" > "$scratch/cursor/.cursor/mcp.json"
    fi

    agent_turn() {
        local prompt="Use only the wordpress MCP server, never shell commands, files, web tools, or other servers.
Discover abilities and inspect their schemas before executing them. Work only on the uniquely named test page.
If an MCP call fails or is refused, report failure; never invent a successful result.
$1"
        case "$client" in
            codex)
                printf '%s' "$prompt" | codex exec --ignore-user-config --ephemeral --sandbox read-only \
                    -c features.shell_tool=false -c features.unified_exec=false \
                    -c "mcp_servers.wordpress.url=\"$endpoint\"" \
                    -c 'mcp_servers.wordpress.required=true' \
                    -c 'mcp_servers.wordpress.env_http_headers={ Authorization="WORDPRESS_MCP_BASIC_AUTH" }' \
                    -c 'mcp_servers.wordpress.tools.mcp-adapter-execute-ability.approval_mode="approve"' \
                    --json - > "$output" 2> "$errors" || return 1
                ;;
            claude-code)
                # Tool search would add a ToolSearch call; the check allows only mcp__wordpress__ tools.
                ENABLE_TOOL_SEARCH=false claude -p "$prompt" --setting-sources user,local --mcp-config "$mcp_config" --strict-mcp-config \
                    --output-format stream-json --verbose --allowedTools mcp__wordpress \
                    --disallowedTools Bash Edit Write Read Glob Grep WebFetch WebSearch Agent Task \
                    --permission-prompts none --no-session-persistence > "$output" 2> "$errors" </dev/null || return 1
                ;;
            cursor)
                agent --workspace "$scratch/cursor" --sandbox enabled --print --output-format stream-json --approve-mcps \
                    "$prompt" > "$output" 2> "$errors" </dev/null || return 1
                ;;
        esac
        agent_events_reply "$client" "$output"
    }
    checked_turn() {
        if ! reply="$(agent_turn "$2")" || [[ -z "$reply" ]]; then
            _record_fail "$label completed $1 over MCP" \
                'CLI execution or MCP evidence failed. Check the selected CLI authentication, quota, and MCP access.'
            test_summary
            return 1
        fi
        _record_pass "$label completed $1 over MCP"
    }

    suite "Layer 4: $label reads the site"
    checked_turn inspection 'Report the WordPress version, active theme slug, active plugin slugs, and site title. Do not write anything.' || return 1
    version="$(wp_cli core version | tr -d '\r')"
    theme="$(wp_cli theme list --status=active --field=name | tr -d '\r')"
    site_title="$(wp_cli option get blogname | tr -d '\r')"
    assert_contains 'agent reported the real WordPress version' "$reply" "$version"
    assert_contains 'agent reported the real active theme' "$reply" "$theme"
    assert_contains 'agent reported the MCP Adapter plugin' "$reply" mcp-adapter
    assert_contains 'agent reported the abilities plugin' "$reply" ms-wp-abilities
    assert_contains 'agent reported the real site title' "$reply" "$site_title"

    suite "Layer 4: $label creates a draft"
    checked_turn creation "Create exactly one draft page titled \"$title\". Do not publish it.
Use this markdown body:
## Written over MCP

This page was created through the Model Context Protocol.

This test explicitly approves creating only this draft. Reply with its numeric ID." || return 1
    post_id="$(find_agent_post)"
    [[ "$post_id" =~ ^[0-9]+$ ]] || { _record_fail 'the database has the created page' 'No matching test page.'; test_summary; return 1; }
    assert_eq 'the created page is a draft' draft "$(wp_cli post get "$post_id" --field=post_status | tr -d '\r')"
    assert_eq 'the created item is a page' page "$(wp_cli post get "$post_id" --field=post_type | tr -d '\r')"
    content="$(wp_cli post get "$post_id" --field=content | tr -d '\r')"
    assert_contains 'the page body reached the database' "$content" 'created through the Model Context Protocol'
    assert_contains 'the body is Gutenberg block markup' "$content" '<!-- wp:'

    suite "Layer 4: $label reads the draft"
    checked_turn read-back "Find the draft page titled \"$title\". Report its ID, status, and heading text. Do not change it." || return 1
    assert_contains 'agent read back the correct post ID' "$reply" "$post_id"
    assert_contains 'agent read back the draft status' "$reply" draft
    assert_contains 'agent read back the heading' "$reply" 'Written over MCP'

    suite "Layer 4: $label modifies the draft"
    checked_turn modification "On test page ID $post_id, replace only \"Written over MCP\" with \"Verified over MCP\". This test explicitly approves that change. Change nothing else." || return 1
    content="$(wp_cli post get "$post_id" --field=content | tr -d '\r')"
    assert_contains 'the modification is in the database' "$content" 'Verified over MCP'
    assert_not_contains 'the original heading is gone' "$content" 'Written over MCP'

    suite "Layer 4: $label trashes the draft"
    checked_turn trashing "Trash only test page ID $post_id. This test explicitly approves trashing that test page. Report its resulting status." || return 1
    assert_eq 'the database confirms the page was trashed' trash "$(wp_cli post get "$post_id" --field=post_status | tr -d '\r')"
    test_summary
)

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/lib.sh"
    run_agent_suite "${1:-}"
fi

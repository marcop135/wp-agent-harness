#!/usr/bin/env bash
#
# integration.sh — test layer 3: the MCP protocol itself.
#
# Speaks MCP Streamable HTTP to /wp-json/mcp/mcp-adapter-default-server exactly
# as an MCP client does — initialize, session header, notifications/initialized,
# tools/list, tools/call — and drives a full create / read / modify / verify /
# trash cycle through the abilities. HTTP 200 alone is never treated as a pass.
#
# Test content is uniquely named and removed again before the script exits.

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/lib.sh"

require_docker
require_env

RUN_ID="$(date +%Y%m%d-%H%M%S)-$$"
TEST_TITLE="MCP Integration Test $RUN_ID"
TEST_POST_ID=''
PUBLISHER_POST_ID=''
UPLOAD_ID=''

cleanup() {
    mcp_terminate
    local id
    for id in "$TEST_POST_ID" "$PUBLISHER_POST_ID" "$UPLOAD_ID"; do
        [[ -n "$id" ]] || continue
        wp_cli post get "$id" --field=ID >/dev/null 2>&1 || continue
        if wp_cli post delete "$id" --force >/dev/null 2>&1; then
            note "Removed test content (post $id)"
        else
            warn "Could not remove test post $id — delete it from wp-admin."
        fi
    done
}
trap cleanup EXIT

# ===========================================================================
suite 'Layer 3 — MCP transport and authentication'
# ===========================================================================

assert_eq 'unauthenticated initialize is refused with HTTP 401' '401' \
    "$(http_status "$(mcp_endpoint)" -X POST \
        -H 'Content-Type: application/json' \
        -d '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{}}')"

assert_eq 'a wrong Application Password is refused with HTTP 401' '401' \
    "$(http_status "$(mcp_endpoint)" -X POST \
        --user "$(env_get WP_ADMIN_USER admin):definitely not the application password" \
        -H 'Content-Type: application/json' \
        -d '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{}}')"

# ===========================================================================
suite 'Layer 3 — MCP initialization handshake'
# ===========================================================================

mcp_initialize
assert_eq 'initialize returns HTTP 200' '200' "$MCP_LAST_STATUS"
assert_ok 'initialize returns a JSON-RPC result' jq -e '.result' <<<"$MCP_LAST_BODY"

if [[ -n "$MCP_SESSION_ID" ]]; then
    _record_pass "server issued an Mcp-Session-Id (${MCP_SESSION_ID:0:8}…)"
else
    _record_fail 'server issued an Mcp-Session-Id' "headers: $MCP_LAST_HEADERS"
fi

assert_eq 'server negotiated the requested protocol version' \
    "$MCP_PROTOCOL_VERSION" "$MCP_NEGOTIATED_VERSION"

assert_contains 'initialize advertises the MCP Adapter default server' \
    "$(jq -r '.name // "none"' <<<"$MCP_SERVER_INFO")" 'MCP Adapter'

assert_eq 'server advertises the tools capability' 'true' \
    "$(jq -r '.result.capabilities.tools != null' <<<"$MCP_LAST_BODY")"

# A request without the session header must be rejected — this proves the
# session really is enforced rather than ignored.
no_session="$(curl -sS -X POST "$(mcp_endpoint)" \
    --user "$(mcp_creds)" \
    -H 'Content-Type: application/json' \
    -H 'Accept: application/json, text/event-stream' \
    -d '{"jsonrpc":"2.0","id":99,"method":"tools/list","params":{}}' 2>/dev/null || true)"
assert_contains 'tools/list without Mcp-Session-Id is rejected' "$no_session" 'error'

mcp_notify_initialized
assert_eq 'notifications/initialized is accepted with HTTP 202' '202' "$MCP_LAST_STATUS"

# ===========================================================================
suite 'Layer 3 — tool discovery'
# ===========================================================================

mcp_tools_list
assert_eq 'tools/list returns HTTP 200' '200' "$MCP_LAST_STATUS"

# The default server exposes the adapter's three meta-tools plus the direct
# confirmation tool MS WP Abilities 1.17 adds. bin/ability-gate gates the two
# execution tools by name: review the gate before this list grows.
assert_eq 'tools/list exposes the three meta-tools and the confirmation tool' \
    'execute-ability-with-confirmation mcp-adapter-discover-abilities mcp-adapter-execute-ability mcp-adapter-get-ability-info ' \
    "$(jq -r '.result.tools[].name' <<<"$MCP_LAST_BODY" 2>/dev/null | sort | tr '\n' ' ')"

mcp_tool_call 'mcp-adapter-discover-abilities' '{}'
assert_eq 'discover-abilities returns HTTP 200' '200' "$MCP_LAST_STATUS"
ability_names="$(mcp_payload | jq -r '(.abilities // [])[].name' 2>/dev/null || true)"
assert_ge 'discover-abilities returns the public abilities' \
    "$(grep -c . <<<"$ability_names" || echo 0)" 20

for ability in "$ABILITY_NS/create-post" "$ABILITY_NS/get-pages" \
               "$ABILITY_NS/patch-post-content" "$ABILITY_NS/trash-post" \
               core/get-site-info; do
    if grep -qx "$ability" <<<"$ability_names"; then
        _record_pass "discover-abilities lists $ability"
    else
        _record_fail "discover-abilities lists $ability" 'not returned'
    fi
done

mcp_tool_call 'mcp-adapter-get-ability-info' "{\"ability_name\":\"$ABILITY_NS/create-post\"}"
info_payload="$(mcp_payload)"
assert_eq 'get-ability-info returns the requested ability' \
    "$ABILITY_NS/create-post" "$(jq -r '.name // empty' <<<"$info_payload")"
assert_eq 'get-ability-info returns an input schema with a required title' 'true' \
    "$(jq -r '[(.input_schema.required // [])[]] | index("title") != null' <<<"$info_payload")"

# The adapter's own meta-abilities are excluded from the public set.
mcp_tool_call 'mcp-adapter-get-ability-info' '{"ability_name":"mcp-adapter/execute-ability"}'
assert_eq 'abilities outside the public set are not exposed' 'true' "$(mcp_is_error)"
assert_contains 'hidden abilities receive a not-found response' \
    "$MCP_LAST_BODY" 'not found on this WordPress site'
assert_contains 'the refusal directs clients to discovery' \
    "$MCP_LAST_BODY" 'mcp-adapter-discover-abilities'

# ===========================================================================
suite 'Layer 3 — ability execution (read)'
# ===========================================================================

mcp_execute_ability 'core/get-site-info' '{}'
site_info="$(mcp_payload)"
assert_eq 'execute-ability reports success for core/get-site-info' 'true' \
    "$(jq -r '.success // false' <<<"$site_info")"
assert_contains 'core/get-site-info returns this site' \
    "$site_info" "localhost:$(env_get WP_PORT 8080)"

mcp_execute_ability "$ABILITY_NS/get-post-types" '{}'
assert_contains 'get-post-types returns the built-in page type' "$(mcp_payload)" 'page'

mcp_execute_ability "$ABILITY_NS/get-plugins" '{}'
plugins="$(mcp_payload)"
assert_contains 'get-plugins reports the MCP Adapter' "$plugins" 'mcp-adapter'
assert_contains 'get-plugins reports MS WP Abilities' "$plugins" 'ms-wp-abilities'

mcp_execute_ability "$ABILITY_NS/get-themes" '{}'
assert_contains 'get-themes reports the active theme' \
    "$(mcp_payload)" "$(env_get WP_THEME twentytwentyfive)"

# ===========================================================================
suite 'Layer 3 — ability execution (create, modify, verify, trash)'
# ===========================================================================

mcp_execute_ability "$ABILITY_NS/create-post" "$(jq -cn --arg t "$TEST_TITLE" '{
    title: $t,
    post_type: "page",
    status: "draft",
    markdown: "## Created over MCP\n\nThis page was created by tests/integration.sh and is removed again when the run finishes.\n\n- first item\n- second item\n"
}')"
created="$(mcp_payload)"

assert_eq 'create-post reports success' 'true' "$(jq -r '.success // false' <<<"$created")"
TEST_POST_ID="$(jq -r '.data.ID // empty' <<<"$created")"

if [[ "$TEST_POST_ID" =~ ^[0-9]+$ ]]; then
    _record_pass "create-post returned post ID $TEST_POST_ID"
else
    _record_fail 'create-post returned a post ID' "payload: $(head -c 400 <<<"$created")"
    test_summary
    exit 1
fi

assert_eq 'the new page is a draft, not published' 'draft' \
    "$(jq -r '.data.status // empty' <<<"$created")"

# Read it back over MCP.
mcp_execute_ability "$ABILITY_NS/get-pages" \
    "$(jq -cn --arg s "$TEST_TITLE" '{search:$s,status:"draft"}')"
assert_eq 'get-pages finds the page just created' "$TEST_POST_ID" \
    "$(mcp_payload | jq -r --argjson id "$TEST_POST_ID" \
        '(.data // [])[] | select(.ID == $id) | .ID | tostring' | head -1)"

# Markdown really was converted to Gutenberg blocks server-side.
stored_content="$(wp_cli post get "$TEST_POST_ID" --field=content 2>/dev/null | tr -d '\r' || true)"
assert_contains 'markdown was converted to Gutenberg blocks' "$stored_content" '<!-- wp:heading'
assert_contains 'the block content contains the list' "$stored_content" '<!-- wp:list'

# Modify it.
mcp_execute_ability "$ABILITY_NS/patch-post-content" "$(jq -cn --argjson id "$TEST_POST_ID" '{
    post_id: $id, find: "Created over MCP", replace: "Modified over MCP"
}')"
patched="$(mcp_payload)"
assert_eq 'patch-post-content reports success' 'true' "$(jq -r '.success // false' <<<"$patched")"
assert_eq 'patch-post-content made exactly one replacement' '1' \
    "$(jq -r '.data.replacements_made // empty' <<<"$patched")"

# Verify the modification independently of the tool that made it.
modified_content="$(wp_cli post get "$TEST_POST_ID" --field=content 2>/dev/null | tr -d '\r' || true)"
assert_contains 'the modification is present in the database' "$modified_content" 'Modified over MCP'
assert_not_contains 'the original text is gone' "$modified_content" 'Created over MCP'

# A patch whose find string is absent must fail rather than silently succeed.
mcp_execute_ability "$ABILITY_NS/patch-post-content" "$(jq -cn --argjson id "$TEST_POST_ID" '{
    post_id: $id, find: "this string is not in the content", replace: "x"
}')"
assert_eq 'patch-post-content fails when the find string is absent' 'true' "$(mcp_is_error)"
assert_contains 'the failure explains why' "$MCP_LAST_BODY" 'find string was not found'

# Trash it. execute-ability refuses trash-post with confirmation_required; the
# confirmation tool runs it. This client declares no form elicitation, so the
# plugin runs it without a form and logs it as unconfirmed.
mcp_execute_ability "$ABILITY_NS/trash-post" "$(jq -cn --argjson id "$TEST_POST_ID" '{post_id:$id}')"
assert_eq 'execute-ability refuses trash-post' 'true' \
    "$(jq -r '(.result.isError // false) or (.error != null)' <<<"$MCP_LAST_BODY" 2>/dev/null)"
assert_contains 'the refusal names the confirmation tool' "$MCP_LAST_BODY" 'execute-ability-with-confirmation'
assert_eq 'the refused call left the page a draft' 'draft' \
    "$(wp_cli post get "$TEST_POST_ID" --field=post_status 2>/dev/null | tr -d '\r' || true)"

mcp_tool_call 'execute-ability-with-confirmation' "$(jq -cn --arg n "$ABILITY_NS/trash-post" \
    --argjson id "$TEST_POST_ID" '{ability_name:$n,parameters:{post_id:$id}}')"
trashed="$(mcp_payload)"
assert_eq 'the confirmation tool runs trash-post' 'false' \
    "$(jq -r '(.result.isError // false) or (.error != null)' <<<"$MCP_LAST_BODY" 2>/dev/null)"
assert_eq 'trash-post reports the page as trashed' 'trashed' \
    "$(jq -r '(.data // .).status // empty' <<<"$trashed")"

assert_eq 'the database confirms the page is in the trash' 'trash' \
    "$(wp_cli post get "$TEST_POST_ID" --field=post_status 2>/dev/null | tr -d '\r' || true)"

mcp_execute_ability "$ABILITY_NS/get-pages" \
    "$(jq -cn --arg s "$TEST_TITLE" '{search:$s,status:"any"}')"
assert_eq 'the trashed page no longer appears in get-pages' '' \
    "$(mcp_payload | jq -r --argjson id "$TEST_POST_ID" \
        '(.data // [])[] | select(.ID == $id) | .ID | tostring' | head -1)"

# ===========================================================================
suite 'Layer 3: write approval gate and audit log'
# ===========================================================================

# The gate keeps its own read pattern; MS WP Abilities' policy table is the
# authority on what writes. Every ability in the table must agree.
policy="$(wp_cli eval 'echo wp_json_encode( mswpa_ability_policy() );' 2>/dev/null | tr -d '\r' || true)"
policy_size="$(jq 'length' <<<"$policy" 2>/dev/null || echo 0)"
assert_ok 'MS WP Abilities exposes its policy table' test "$policy_size" -gt 0
while IFS=$'\t' read -r ability write; do
    [[ -n "$ability" ]] || continue
    expected='read'
    [[ "$write" == 'true' ]] && expected='write'
    assert_eq "gate classifies $ability as $expected" "$expected" \
        "$("$REPO_ROOT/bin/ability-gate" classify "$ability")"
    legacy="miriamschwab/${ability#*/}"
    assert_eq "gate classifies legacy $legacy as $expected" "$expected" \
        "$("$REPO_ROOT/bin/ability-gate" classify "$legacy")"
done < <(jq -r 'to_entries[] | [.key, (.value.write | tostring)] | @tsv' <<<"$policy" 2>/dev/null || true)

write_log="$(wp_cli option get mswpa_write_log --format=json 2>/dev/null | tr -d '\r' || printf '[]')"
for ability in patch-post-content trash-post; do
    assert_eq "the audit log recorded $ability on post $TEST_POST_ID" "$ABILITY_NS/$ability" \
        "$(jq -r --arg a "$ABILITY_NS/$ability" --arg id "$TEST_POST_ID" \
            '[.[] | select(.ability == $a and (.values.post_id // "") == $id)][0].ability // empty' <<<"$write_log")"
done
assert_eq 'the audit log marks the trash as unconfirmed' 'unconfirmed' \
    "$(jq -r --arg a "$ABILITY_NS/trash-post" --arg id "$TEST_POST_ID" \
        '[.[] | select(.ability == $a and (.values.post_id // "") == $id and .confirmation == "unconfirmed")][0].confirmation // empty' \
        <<<"$write_log")"

# ===========================================================================
suite 'Layer 3: image upload round trip'
# ===========================================================================

# request-media-upload issues a one-time link; the client spends it with curl.
# A 1x1 PNG goes over stdin so no file path has to survive Git Bash.
png_b64='iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg=='
mcp_execute_ability "$ABILITY_NS/request-media-upload" '{"count":1}'
upload_link="$(mcp_payload)"
upload_url="$(jq -r '(.data // .).upload_url // empty' <<<"$upload_link")"
upload_token="$(jq -r '(.data // .).uploads[0].token // empty' <<<"$upload_link")"
assert_contains 'request-media-upload issues the upload URL' "$upload_url" '/ms-wp-abilities/v1/upload'
assert_ok 'request-media-upload issues a one-time token' test -n "$upload_token"

upload_response="$(base64 -d <<<"$png_b64" | curl -sS -w $'\n%{http_code}' -X POST "$upload_url" \
    -H "X-MSWPA-Upload-Token: $upload_token" \
    -H "X-MSWPA-Filename: mcp-upload-$RUN_ID.png" \
    -H "X-MSWPA-Title: MCP Upload Test $RUN_ID" \
    -H 'Content-Type: application/octet-stream' --data-binary @- 2>/dev/null || true)"
UPLOAD_ID="$(jq -r '.attachment_id // empty' <<<"${upload_response%$'\n'*}" 2>/dev/null || true)"
assert_eq 'the one-time link accepts a PNG upload' '201' "${upload_response##*$'\n'}"
assert_ok 'the upload response carries an attachment_id' test -n "$UPLOAD_ID"
assert_eq 'the uploaded item has the requested title' "MCP Upload Test $RUN_ID" \
    "$(wp_cli post get "${UPLOAD_ID:-0}" --field=post_title 2>/dev/null | tr -d '\r' || true)"

assert_eq 'the spent token is refused with HTTP 401' '401' \
    "$(base64 -d <<<"$png_b64" | http_status "$upload_url" -X POST \
        -H "X-MSWPA-Upload-Token: $upload_token" \
        -H "X-MSWPA-Filename: mcp-upload-$RUN_ID.png" \
        -H 'Content-Type: application/octet-stream' --data-binary @-)"

write_log="$(wp_cli option get mswpa_write_log --format=json 2>/dev/null | tr -d '\r' || printf '[]')"
assert_eq 'the audit log recorded request-media-upload' "$ABILITY_NS/request-media-upload" \
    "$(jq -r --arg a "$ABILITY_NS/request-media-upload" '[.[] | select(.ability == $a)][0].ability // empty' <<<"$write_log")"
assert_eq 'the audit log recorded the upload with its attachment ID' 'rest:ms-wp-abilities/v1/upload' \
    "$(jq -r --arg id "$UPLOAD_ID" \
        '[.[] | select(.ability == "rest:ms-wp-abilities/v1/upload" and ((.values.ID // "") | tostring) == $id)][0].ability // empty' <<<"$write_log")"

# ===========================================================================
suite 'Layer 3 — session termination'
# ===========================================================================

terminated_session="$MCP_SESSION_ID"
mcp_terminate
after="$(curl -sS -X POST "$(mcp_endpoint)" \
    --user "$(mcp_creds)" \
    -H 'Content-Type: application/json' \
    -H 'Accept: application/json, text/event-stream' \
    -H "Mcp-Session-Id: $terminated_session" \
    -d '{"jsonrpc":"2.0","id":500,"method":"tools/list","params":{}}' 2>/dev/null || true)"
assert_contains 'a terminated session is no longer accepted' "$after" 'error'

# ===========================================================================
suite 'Layer 3: agent role (publisher)'
# ===========================================================================

# ./bin/setup does not create the publisher; provision it the way
# ./bin/connect --role publisher does.
publisher_login="$(role_login publisher)"
assert_fails 'wp-agent-role refuses the WP_ADMIN_USER login' \
    wpx wp-agent-role "$(env_get WP_ADMIN_USER admin)"
ensure_publisher >/dev/null
assert_eq 'wp-agent-role gives the publisher the agent_publisher role' 'agent_publisher' \
    "$(wp_cli user get "$publisher_login" --field=roles 2>/dev/null | tr -d '\r' || true)"
assert_eq 'the agent_publisher role has no delete_* capability' '0' \
    "$(wp_cli eval 'echo count( array_filter( array_keys( get_role( "agent_publisher" )->capabilities ), fn( $c ) => str_starts_with( $c, "delete_" ) ) );' 2>/dev/null | tr -d '\r' || true)"

# WordPress itself must refuse what the publisher is not meant to do. can-run
# asks the abilities' own permission callbacks.

for ability in get-pages create-post patch-post-content apply-post-update rest-get request-media-upload; do
    assert_ok "the publisher may run $ability" \
        wp_cli ability can-run "$ABILITY_NS/$ability" --user="$publisher_login"
done
for ability in trash-post install-plugin activate-plugin update-plugin update-theme get-site-settings get-plugins; do
    assert_fails "the publisher may not run $ability" \
        wp_cli ability can-run "$ABILITY_NS/$ability" --user="$publisher_login"
done

# Over MCP, as the publisher: create a page and publish it.
MCP_TEST_ROLE='publisher'
mcp_initialize
assert_eq 'the publisher authenticates over MCP' '200' "$MCP_LAST_STATUS"
mcp_notify_initialized

mcp_execute_ability "$ABILITY_NS/create-post" "$(jq -cn --arg t "$TEST_TITLE (publisher)" '{
    title: $t, post_type: "page", status: "publish",
    markdown: "Created by tests/integration.sh as the publisher role and removed when the run finishes."
}')"
published="$(mcp_payload)"
PUBLISHER_POST_ID="$(jq -r '.data.ID // empty' <<<"$published")"
assert_eq 'the publisher can publish a page' 'publish' "$(jq -r '.data.status // empty' <<<"$published")"
author_id="$(wp_cli post get "${PUBLISHER_POST_ID:-0}" --field=post_author 2>/dev/null | tr -d '\r' || true)"
assert_eq 'the page is credited to the publisher login' "$publisher_login" \
    "$(wp_cli user get "${author_id:-0}" --field=user_login 2>/dev/null | tr -d '\r' || true)"

mcp_tool_call 'execute-ability-with-confirmation' "$(jq -cn --arg n "$ABILITY_NS/trash-post" \
    --argjson id "${PUBLISHER_POST_ID:-0}" '{ability_name:$n,parameters:{post_id:$id}}')"
assert_eq 'the publisher is refused trash-post over MCP' 'true' \
    "$(jq -r '(.result.isError // false) or (.error != null)' <<<"$MCP_LAST_BODY" 2>/dev/null)"
mcp_terminate

# rest-write reaches any REST route, so check the publisher cannot trash the
# page there either: a DELETE, or a status change to trash.
publisher_rest_status() {
    wp_cli eval "wp_set_current_user( get_user_by( 'login', '$publisher_login' )->ID );
        \$r = new WP_REST_Request( '$1', '/wp/v2/pages/${PUBLISHER_POST_ID:-0}' );
        if ( '$1' === 'POST' ) { \$r->set_param( 'status', 'trash' ); }
        echo rest_do_request( \$r )->get_status();" 2>/dev/null | tr -d '\r' || true
}
assert_eq 'the publisher is refused a REST DELETE of its page' '403' "$(publisher_rest_status DELETE)"
assert_eq 'a REST status change to trash is rejected as an invalid status' '400' "$(publisher_rest_status POST)"
assert_eq 'the page is still published' 'publish' \
    "$(wp_cli post get "${PUBLISHER_POST_ID:-0}" --field=post_status 2>/dev/null | tr -d '\r' || true)"
# shellcheck disable=SC2034  # read by mcp_creds in tests/lib.sh
MCP_TEST_ROLE='admin'

test_summary

# Connecting an agent to a live site

Connect an agent to a separate WordPress site using the same MCP plugins,
Application Password authentication, and the same MCP tools.

The harness scripts and tests do not manage remote sites. This setup has no
reset or pinned stack. Writes change the live site, and its MCP endpoint is
internet-accessible. Review the [security model](security.md).

## What the site needs

| Requirement | Why |
|-------------|-----|
| WordPress 6.9 or later | Abilities API in core |
| [MCP Adapter](https://github.com/WordPress/mcp-adapter) active | the MCP endpoint |
| [MS WordPress Abilities](https://github.com/miriamschwab/ms-wp-abilities) active, or another abilities plugin | the abilities |
| Pretty permalinks (anything but Plain) | with Plain, `/wp-json/` does not resolve, REST answers only on `?rest_route=`, and MCP clients do not find the server |
| HTTPS | core offers Application Passwords only over HTTPS, or on plain HTTP when `WP_ENVIRONMENT_TYPE` is `local`; do not set `local` on a live site to get around this |

## Authentication

1. Create a dedicated WordPress user for the agent with the lowest role the work
   needs: Editor for content, Administrator only for plugins or settings.
   Abilities run with that user's capabilities.
2. Under **Users → Profile**, create an Application Password for it. Revoke it
   when the work is done.
3. Build the header value, `Basic <base64 of username:application-password>`,
   without putting it in shell history on a shared machine:

   ```bash
   read -rs -p 'username:application-password: ' creds; echo
   printf 'Basic %s\n' "$(printf '%s' "$creds" | base64 | tr -d '\r\n')"; unset creds
   ```

The endpoint is:

```text
https://<site>/wp-json/mcp/mcp-adapter-default-server
```

| Host setup that breaks auth | Fix |
|-----------------------------|-----|
| Host-level HTTP Basic Auth (directory protection, staging password). It uses the same `Authorization` header, so WordPress reports Application Passwords as unavailable and the client cannot pass the host gate. | Turn host auth off for the site, or exempt `/wp-json/` from it. |
| Apache with PHP as CGI/FastCGI drops the `Authorization` header. WordPress's `.htaccess` block (5.6 and later) restores it with `RewriteRule .* - [E=HTTP_AUTHORIZATION:%{HTTP:Authorization}]`; without that line every authenticated request returns 401. | Restore the WordPress block, or add `SetEnvIf Authorization "(.*)" HTTP_AUTHORIZATION=$1` above it. |
| Security plugin or host WAF blocking REST or Application Passwords | Check their logs when a correct header still returns 401 or 403. |

## Wire the client

Register the live site as `wordpress-live`, never as `wordpress` and never from
this directory: this repository's agent instructions describe `wordpress` as a
disposable local site.

Claude Code, from a directory other than this repository:

```bash
claude mcp add --transport http --scope local wordpress-live \
  'https://<site>/wp-json/mcp/mcp-adapter-default-server' \
  --header "Authorization: Basic <base64>"
```

Cursor, in `~/.cursor/mcp.json`, reading the secrets from user environment
variables (restart Cursor after setting them):

```json
{
  "mcpServers": {
    "wordpress-live": {
      "url": "${env:WORDPRESS_LIVE_MCP_URL}",
      "headers": { "Authorization": "${env:WORDPRESS_LIVE_MCP_BASIC_AUTH}" }
    }
  }
}
```

Codex, in `~/.codex/config.toml` (this repository's `.codex/config.toml` is the
local server):

```toml
[mcp_servers.wordpress-live]
url = "https://<site>/wp-json/mcp/mcp-adapter-default-server"
env_http_headers = { Authorization = "WORDPRESS_LIVE_MCP_BASIC_AUTH" }
```

`./bin/connect --print` shows the same shape for the local site.

## Check the connection

1. `GET https://<site>/wp-json/` returns JSON with `mcp` in `namespaces`. A
   site that limits REST to logged-in users answers 401 `rest_cannot_access`
   without auth; send the auth header for this check.
2. MCP `initialize` without auth returns 401, so the endpoint is protected.
3. `initialize` with auth returns an `Mcp-Session-Id` header. Send it and the
   negotiated `MCP-Protocol-Version` on later requests. Adapter 0.7.3 also
   accepts clients that omit the version header. Handshake: [architecture.md](architecture.md#mcp-transport);
   curl sequence: [development.md](development.md).
4. `tools/list` returns the adapter's three meta-tools and, with MS WP Abilities 1.17+, `execute-ability-with-confirmation`.
5. `mcp-adapter-execute-ability` with `core/get-site-info` returns the live site
   name and version.

If the ability works in wp-admin or server-side WP-CLI, check MCP transport
and credentials.

## Ask before every write

Every write here is a real change. Wire `bin/ability-gate` into the client you
use for the live site: [approval-gate.md](approval-gate.md#on-a-live-site) has
the Claude Code and Cursor snippets. On a site with MS WP Abilities 1.17 or
later, eight hard-to-undo abilities also ask in the plugin's own form in
clients that show it.

## Working on a live site

- Read first, then change. Drafts by default.
- Nothing that resets, bulk-deletes or reinstalls.
- Back the site up before plugin or theme work.
- A `robots.txt` that disallows crawlers is a request, not access control. To
  keep a site private, use a login gate inside WordPress (a plugin such as
  Password Protected) rather than host-level Basic Auth: Application Password
  requests count as logged in, so MCP keeps working.

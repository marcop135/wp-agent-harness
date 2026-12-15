# Abilities

The local site exposes 35 distinct abilities over MCP: 29 from
[MS WordPress Abilities](https://github.com/miriamschwab/ms-wp-abilities) 1.17.2
under `ms-wp-abilities/`, plus 6 from WordPress core under `core/`.
Legacy `miriamschwab/` aliases remain callable through 1.x; they are not counted twice.

**Gate** shows what the [approval gate](approval-gate.md) does in Claude Code, Grok Build and
Cursor by default: `read` runs without asking, `ask` waits for your approval. Codex uses
its own approval settings. `apply-post-update`, `trash-post`,
`update-custom-css`, `install-plugin`, `activate-plugin`, `update-plugin`,
`update-theme` and `rest-write` require `execute-ability-with-confirmation`.
The plugin shows a form only in clients that support it.

MCP discovery lists public abilities. `./bin/wp ability list` also includes
internal registrations and legacy aliases.

## Posts and pages

| Ability | What it does | Gate |
|---------|--------------|------|
| `get-posts` | List posts, filtered by status, post type, category, tag, or search | read |
| `get-pages` | List pages with parent/child hierarchy and menu order | read |
| `get-post-meta` | Read a post's meta, all keys or the ones asked for | read |
| `get-post-types` | List public post types | read |
| `create-post` | Create a post or page, as a draft by default; Markdown becomes native blocks | ask |
| `patch-post-content` | Find and replace inside post content, no preview step | ask |
| `preview-post-update` | Stage an update and return a before/after diff; changes nothing | read |
| `apply-post-update` | Apply an update staged by `preview-post-update` | ask |
| `trash-post` | Move a post or page to the trash, reversible from wp-admin | ask |

## Categories and tags

| Ability | What it does | Gate |
|---------|--------------|------|
| `get-categories` | List categories with slugs, counts, and parents | read |
| `get-tags` | List tags with slugs and counts | read |
| `create-term` | Create a category or tag | ask |

## Media

| Ability | What it does | Gate |
|---------|--------------|------|
| `get-media` | List media items, filtered by MIME type or search | read |
| `update-media-meta` | Set alt text, title, caption, or description | ask |
| `request-media-upload` | Issue one-time links to upload local images without passing them through the conversation | ask |

Each link lasts 10 minutes, works once, and a call issues at most 10. It accepts
JPEG, PNG, GIF, WebP and AVIF. The agent sends the file with `curl`, so the
client needs a shell.

## Site, users, and menus

| Ability | What it does | Gate |
|---------|--------------|------|
| `get-custom-css` | Read the active theme's Additional CSS and stylesheet identifier | read |
| `update-custom-css` | Replace Additional CSS after approval; pass the stylesheet from the read | ask |
| `get-site-settings` | Read name, tagline, URL, timezone, date format, language, active theme | read |
| `get-users` | List users, optionally by role | read |
| `get-menus` | List navigation menus and their items | read |

## Plugins, themes, and updates

| Ability | What it does | Gate |
|---------|--------------|------|
| `get-plugins` | List installed plugins, active state, and available updates | read |
| `install-plugin` | Install a plugin from WordPress.org by slug; activates only on request | ask |
| `activate-plugin` | Activate an installed plugin | ask |
| `update-plugin` | Update a plugin to its latest version | ask |
| `get-themes` | List installed themes, active state, and available updates | read |
| `update-theme` | Update a theme to its latest version | ask |
| `get-available-updates` | Report plugin, theme, and core updates from cached data | read |

## REST bridge

| Ability | What it does | Gate |
|---------|--------------|------|
| `rest-get` | GET any registered REST route, core or plugin | read |
| `rest-write` | POST, PUT, PATCH, or DELETE any registered REST route | ask |

`rest-write` is hard-blocked, approval or not, on any write to `/wp/v2/users`
or `/wp/v2/settings`, DELETE on `/wp/v2/plugins`, and any `force=true`
permanent delete. See [Security](security.md#capability-checks-and-the-hard-block-list).

## WordPress core

| Ability | What it does | Gate |
|---------|--------------|------|
| `core/get-site-info` | Site name, URL, and other configured site details | read |
| `core/get-user-info` | Profile of the connected user | read |
| `core/get-environment-info` | Environment type, PHP, database, and WordPress versions | read |
| `core/settings-get` | Read site settings with the manage options capability | ask |
| `core/users-query` | Find users the connected account can see | ask |
| `core/content-query` | Filter readable posts by ID, slug, status, author, or parent | ask |

These last three calls only read data. The gate asks because they are not on its read list.

Every call runs as the user behind the Application Password, with the same
capability checks as wp-admin. Writes are recorded in the audit log that
`./bin/audit` prints.

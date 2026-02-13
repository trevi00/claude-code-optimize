# Claude Code Optimize

One-script setup to optimize your Claude Code environment. Cross-platform (Windows / macOS / Linux).

## What's included

| # | Optimization | Description |
|---|---|---|
| 1 | **Status line** | Model, directory, git branch, uncommitted files, context usage bar |
| 2 | **Always thinking** | Extended thinking enabled by default |
| 3 | **Deferred tool loading** | `ENABLE_TOOL_SEARCH` saves tokens by lazy-loading MCP tools |
| 4 | **Attribution removed** | No `Co-Authored-By` in commits and PRs |
| 5 | **dx plugin** | `/dx:gha`, `/dx:handoff`, `/dx:clone`, `/dx:review-claudemd` |
| 6 | **Security audit** | Scans `settings.local.json` for dangerous wildcard permissions |
| 7 | **MCP cmd wrapper** | Windows-only: wraps `npx` MCP servers with `cmd /c` |

## Quick Start

```bash
git clone https://github.com/YOUR_USERNAME/claude-code-optimize.git
cd claude-code-optimize
bash setup.sh
```

Then restart Claude Code.

## Prerequisites

| Tool | Required | Install |
|---|---|---|
| Node.js >= 18 | Yes | [nodejs.org](https://nodejs.org/) |
| Claude Code | Yes | `npm i -g @anthropic-ai/claude-code` |
| jq | Yes | `winget install jqlang.jq` / `brew install jq` / `apt install jq` |
| GitHub CLI | No | `winget install GitHub.cli` / `brew install gh` / `apt install gh` |

## Status Line Preview

```
Opus 4.6 | 📁my-project | 🔀main (2 files uncommitted, synced 5m ago) | █████░░░░░ 48% of 200k tokens
💬 Add error handling to the login flow
```

## Settings Applied

`~/.claude/settings.json`:

```json
{
  "alwaysThinkingEnabled": true,
  "statusLine": {
    "type": "command",
    "command": "bash ~/.claude/scripts/context-bar.sh"
  },
  "env": {
    "ENABLE_TOOL_SEARCH": "true"
  },
  "attribution": {
    "commit": "",
    "pr": ""
  }
}
```

> **Note:** `statusLine` must be an **object** with `type` and `command`, not a plain string.

## Windows Notes

- `$HOME` in Git Bash can point to unexpected paths (e.g. `SPB_Data`). The scripts use `$USERPROFILE` instead.
- MCP servers using `npx` directly will fail — the setup script wraps them with `cmd /c` automatically.
- `stat -c %Y` works in Git Bash; macOS `stat -f %m` is used as fallback.

## Credits

- Status line based on [claude-code-tips](https://github.com/ykdojo/claude-code-tips) by [@ykdojo](https://github.com/ykdojo)
- dx plugin from [claude-code-tips marketplace](https://github.com/ykdojo/claude-code-tips)
- Security audit by [cc-safe](https://github.com/ykdojo/cc-safe)

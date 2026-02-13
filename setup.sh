#!/bin/bash
set -euo pipefail

# Claude Code Optimize - Cross-platform setup script
# Supports: Windows (Git Bash), macOS, Linux

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# ─── Colors ───
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
BLUE='\033[0;34m'
RESET='\033[0m'

info()  { echo -e "${BLUE}[INFO]${RESET} $1"; }
ok()    { echo -e "${GREEN}[OK]${RESET} $1"; }
warn()  { echo -e "${YELLOW}[WARN]${RESET} $1"; }
err()   { echo -e "${RED}[ERROR]${RESET} $1"; }

# ─── OS Detection ───
detect_os() {
    case "$(uname -s)" in
        MINGW*|MSYS*|CYGWIN*) echo "windows" ;;
        Darwin*)               echo "macos" ;;
        Linux*)                echo "linux" ;;
        *)                     echo "unknown" ;;
    esac
}

OS=$(detect_os)
info "Detected OS: $OS"

# On Windows Git Bash, $HOME can be wrong; use USERPROFILE
if [[ "$OS" == "windows" ]]; then
    REAL_HOME="${USERPROFILE:-${HOMEDRIVE}${HOMEPATH}}"
    REAL_HOME="${REAL_HOME//\\//}"
else
    REAL_HOME="$HOME"
fi

CLAUDE_DIR="${REAL_HOME}/.claude"
CLAUDE_JSON="${REAL_HOME}/.claude.json"
SETTINGS_JSON="${CLAUDE_DIR}/settings.json"
SCRIPTS_DIR="${CLAUDE_DIR}/scripts"

# ─── Step 1: Check prerequisites ───
echo ""
info "=== Step 1: Checking prerequisites ==="

# Node.js
if command -v node &>/dev/null; then
    NODE_VER=$(node -v | sed 's/v//' | cut -d. -f1)
    if [[ "$NODE_VER" -ge 18 ]]; then
        ok "Node.js $(node -v)"
    else
        err "Node.js >= 18 required (found $(node -v))"
        exit 1
    fi
else
    err "Node.js not found. Install from https://nodejs.org/"
    exit 1
fi

# Claude Code
if command -v claude &>/dev/null; then
    ok "Claude Code $(claude --version 2>/dev/null || echo 'installed')"
else
    err "Claude Code not found. Install: npm install -g @anthropic-ai/claude-code"
    exit 1
fi

# jq
JQ_CMD="jq"
if ! command -v jq &>/dev/null; then
    # Windows: check winget install location
    if [[ "$OS" == "windows" ]]; then
        JQ_WINGET="${REAL_HOME}/AppData/Local/Microsoft/WinGet/Packages/jqlang.jq_Microsoft.Winget.Source_8wekyb3d8bbwe/jq.exe"
        if [[ -x "$JQ_WINGET" ]]; then
            JQ_CMD="$JQ_WINGET"
            ok "jq found at winget location"
        else
            warn "jq not found. Install:"
            echo "    winget install jqlang.jq"
            echo ""
            echo "After installing, restart your terminal and run this script again."
            exit 1
        fi
    else
        warn "jq not found. Install:"
        case "$OS" in
            macos) echo "    brew install jq" ;;
            linux) echo "    sudo apt install jq  # or: sudo dnf install jq" ;;
        esac
        exit 1
    fi
else
    ok "jq $($JQ_CMD --version 2>/dev/null)"
fi

# gh (optional)
if command -v gh &>/dev/null; then
    ok "GitHub CLI $(gh --version 2>/dev/null | head -1)"
else
    warn "GitHub CLI not found (optional). Install for PR/issue workflows:"
    case "$OS" in
        windows) echo "    winget install GitHub.cli" ;;
        macos)   echo "    brew install gh" ;;
        linux)   echo "    sudo apt install gh  # or: https://cli.github.com/" ;;
    esac
fi

# ─── Step 2: Install status line script ───
echo ""
info "=== Step 2: Installing status line script ==="

mkdir -p "$SCRIPTS_DIR"
cp "$SCRIPT_DIR/scripts/context-bar.sh" "$SCRIPTS_DIR/context-bar.sh"
chmod +x "$SCRIPTS_DIR/context-bar.sh"
ok "Copied context-bar.sh → $SCRIPTS_DIR/"

# ─── Step 3: Merge settings.json ───
echo ""
info "=== Step 3: Configuring settings.json ==="

# Determine the statusLine command path
if [[ "$OS" == "windows" ]]; then
    # Windows: use absolute path (~ doesn't expand reliably in all contexts)
    STATUS_CMD="bash ${REAL_HOME}/.claude/scripts/context-bar.sh"
else
    STATUS_CMD="bash ~/.claude/scripts/context-bar.sh"
fi

TEMPLATE=$($JQ_CMD -n \
    --arg cmd "$STATUS_CMD" \
    '{
        alwaysThinkingEnabled: true,
        statusLine: { type: "command", command: $cmd },
        env: { ENABLE_TOOL_SEARCH: "true" },
        attribution: { commit: "", pr: "" }
    }')

if [[ -f "$SETTINGS_JSON" ]]; then
    # Merge: existing settings take priority for non-optimization keys
    MERGED=$(echo "$TEMPLATE" | $JQ_CMD -s --slurpfile existing "$SETTINGS_JSON" '
        $existing[0] * .[0]
    ')
    echo "$MERGED" > "$SETTINGS_JSON"
    ok "Merged optimization settings into existing settings.json"
else
    echo "$TEMPLATE" > "$SETTINGS_JSON"
    ok "Created new settings.json"
fi

# ─── Step 4: Fix MCP cmd /c wrapper (Windows only) ───
if [[ "$OS" == "windows" && -f "$CLAUDE_JSON" ]]; then
    echo ""
    info "=== Step 4: Fixing MCP servers for Windows ==="

    # Check if any MCP server uses npx directly (needs cmd /c wrapper)
    NPX_SERVERS=$($JQ_CMD -r '.mcpServers // {} | to_entries[] | select(.value.command == "npx") | .key' "$CLAUDE_JSON" 2>/dev/null || true)

    if [[ -n "$NPX_SERVERS" ]]; then
        while IFS= read -r server; do
            $JQ_CMD --arg s "$server" '
                .mcpServers[$s].args = ["/c", "npx"] + (.mcpServers[$s].args // []) |
                .mcpServers[$s].command = "cmd"
            ' "$CLAUDE_JSON" > "${CLAUDE_JSON}.tmp" && mv "${CLAUDE_JSON}.tmp" "$CLAUDE_JSON"
            ok "Wrapped MCP server '$server' with cmd /c"
        done <<< "$NPX_SERVERS"
    else
        ok "MCP servers already properly configured"
    fi
else
    if [[ "$OS" != "windows" ]]; then
        echo ""
        info "=== Step 4: MCP wrapper (skipped - not Windows) ==="
    fi
fi

# ─── Step 5: Install dx plugin ───
echo ""
info "=== Step 5: Installing dx plugin ==="

if CLAUDECODE= claude plugin marketplace add ykdojo/claude-code-tips 2>/dev/null; then
    ok "Added ykdojo marketplace"
else
    warn "Marketplace already added or failed (non-critical)"
fi

if CLAUDECODE= claude plugin install dx@ykdojo 2>/dev/null; then
    ok "Installed dx@ykdojo plugin"
else
    warn "Plugin already installed or failed (non-critical)"
fi

# ─── Step 6: Security audit ───
echo ""
info "=== Step 6: Running security audit ==="

if npx -y cc-safe . 2>/dev/null; then
    ok "Security audit complete"
else
    warn "cc-safe failed (known Windows compatibility issue). Review settings.local.json manually."
fi

# ─── Done ───
echo ""
echo -e "${GREEN}════════════════════════════════════════${RESET}"
echo -e "${GREEN}  Claude Code Optimize - Setup Complete ${RESET}"
echo -e "${GREEN}════════════════════════════════════════${RESET}"
echo ""
echo "Restart Claude Code to apply changes."
echo ""
echo "What was configured:"
echo "  1. Status line with context bar, git info, model name"
echo "  2. Always-on thinking mode"
echo "  3. Deferred MCP tool loading (ENABLE_TOOL_SEARCH)"
echo "  4. Co-Authored-By attribution removed"
echo "  5. dx plugin (/dx:gha, /dx:handoff, etc.)"
echo "  6. Security audit on approved commands"
if [[ "$OS" == "windows" ]]; then
echo "  7. MCP servers wrapped with cmd /c (Windows fix)"
fi
echo ""
echo "Verify after restart:"
echo "  - Status bar visible at bottom of Claude Code"
echo "  - /doctor shows no warnings"

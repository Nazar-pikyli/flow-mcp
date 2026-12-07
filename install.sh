#!/usr/bin/env bash
# flow-mcp installer for macOS and Linux. Installs or updates flow-mcp and connects it to Claude.
#
#   curl -fsSL https://raw.githubusercontent.com/Nazar-pikyli/flow-mcp/main/install.sh | bash
#
# Run it again at any time to update. It never touches your Google sign-in: that stays in ~/.flow-mcp on this
# computer only, and you sign in yourself with `npm run login`.
#
# FLOW_MCP_DIR   where to put it (default ~/flow-mcp; keep it out of Desktop, Documents and Downloads on a Mac)
# FLOW_MCP_REPO  git address to install from (default the public GitHub repository)
# FLOW_MCP_BRANCH branch to install (default main)
set -euo pipefail

REPO="${FLOW_MCP_REPO:-https://github.com/Nazar-pikyli/flow-mcp.git}"
BRANCH="${FLOW_MCP_BRANCH:-main}"
DIR="${FLOW_MCP_DIR:-$HOME/flow-mcp}"
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"

say() { printf '\n\033[1m%s\033[0m\n' "$*"; }
fail() { printf '\n\033[31m%s\033[0m\n' "$*" >&2; exit 1; }

say "1/5  Checking what this computer has"
command -v git >/dev/null || fail "git is missing. Mac: run 'xcode-select --install'. Linux: install git with your package manager."
command -v node >/dev/null || fail "Node.js is missing. Install Node.js 22 or newer from https://nodejs.org (Mac with Homebrew: 'brew install node')."
NODE_MAJOR="$(node -p 'process.versions.node.split(".")[0]')"
[ "$NODE_MAJOR" -ge 22 ] || fail "Node.js $(node -v) is too old; flow-mcp needs 22 or newer (https://nodejs.org)."
if [ "$(uname)" = "Darwin" ]; then
  [ -d "/Applications/Google Chrome.app" ] || echo "   ! Google Chrome was not found in /Applications. Install it from https://www.google.com/chrome before using flow-mcp."
  case "$DIR" in "$HOME/Desktop"*|"$HOME/Documents"*|"$HOME/Downloads"*)
    fail "Please install outside Desktop, Documents and Downloads: macOS blocks apps from reading there. Try FLOW_MCP_DIR=\$HOME/flow-mcp." ;;
  esac
fi
command -v ffmpeg >/dev/null || echo "   (optional) FFmpeg is not installed; it is only needed to join clips or add sound. Mac: 'brew install ffmpeg'."

say "2/5  Getting flow-mcp into $DIR"
if [ -d "$DIR/.git" ]; then
  git -C "$DIR" fetch --quiet origin "$BRANCH"
  if [ -n "$(git -C "$DIR" status --porcelain --untracked-files=no)" ]; then
    fail "$DIR has local changes, so it was not updated. Commit or stash them, then run this again."
  fi
  git -C "$DIR" checkout --quiet "$BRANCH"
  git -C "$DIR" merge --ff-only --quiet "origin/$BRANCH"
else
  [ -e "$DIR" ] && fail "$DIR already exists and is not a flow-mcp checkout. Move it away or set FLOW_MCP_DIR."
  git clone --quiet --branch "$BRANCH" "$REPO" "$DIR"
fi
echo "   version $(git -C "$DIR" log -1 --format='%h %s' | cut -c1-90)"

say "3/5  Installing and building"
(cd "$DIR" && npm ci --no-audit --no-fund --loglevel=error && npm run --silent build)
ENTRY="$DIR/dist/index.js"
NODE_BIN="$(command -v node)"

say "4/5  Connecting it to Claude"
if command -v claude >/dev/null; then
  claude mcp remove --scope user flow >/dev/null 2>&1 || true
  claude mcp add --scope user flow -- "$NODE_BIN" "$ENTRY" >/dev/null && echo "   Claude Code: connected (every folder)"
else
  echo "   Claude Code CLI not found; skipped. Later: claude mcp add --scope user flow -- node \"$ENTRY\""
fi
if [ "$(uname)" = "Darwin" ]; then DESKTOP_CFG="$HOME/Library/Application Support/Claude/claude_desktop_config.json"
else DESKTOP_CFG="$HOME/.config/Claude/claude_desktop_config.json"; fi
if [ -d "$(dirname "$DESKTOP_CFG")" ]; then
  # Adds or replaces only the "flow" entry; every other server and setting is kept. A backup is written first.
  [ -f "$DESKTOP_CFG" ] && cp "$DESKTOP_CFG" "$DESKTOP_CFG.bak"
  CFG="$DESKTOP_CFG" NODE_BIN="$NODE_BIN" ENTRY="$ENTRY" node -e '
    const fs = require("fs"); const f = process.env.CFG;
    const cfg = fs.existsSync(f) && fs.readFileSync(f, "utf8").trim() ? JSON.parse(fs.readFileSync(f, "utf8")) : {};
    cfg.mcpServers = { ...(cfg.mcpServers || {}), flow: { command: process.env.NODE_BIN, args: [process.env.ENTRY] } };
    fs.writeFileSync(f, JSON.stringify(cfg, null, 2) + "\n");'
  echo "   Claude Desktop: connected (restart Claude to load it)"
else
  echo "   Claude Desktop not found; skipped."
fi

say "5/5  Google sign-in"
if [ -d "$HOME/.flow-mcp/chrome-profile" ]; then
  echo "   Already set up on this computer. To sign in again: cd \"$DIR\" && npm run login"
else
  echo "   Once per computer: run  cd \"$DIR\" && npm run login"
  echo "   A separate Chrome window opens; sign in to Google there yourself and open Flow."
fi

say "Done. Restart Claude and ask it: \"check my Flow session\"."

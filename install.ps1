# flow-mcp installer for Windows 10/11. Installs or updates flow-mcp and connects it to Claude.
#
#   irm https://raw.githubusercontent.com/Nazar-pikyli/flow-mcp/main/install.ps1 | iex
#
# Run it again at any time to update. It never touches your Google sign-in: that stays in %USERPROFILE%\.flow-mcp
# on this computer only, and you sign in yourself with `npm run login`.
# $env:FLOW_MCP_DIR / FLOW_MCP_REPO / FLOW_MCP_BRANCH override the folder, repository and branch.
$ErrorActionPreference = "Stop"

$Repo = if ($env:FLOW_MCP_REPO) { $env:FLOW_MCP_REPO } else { "https://github.com/Nazar-pikyli/flow-mcp.git" }
$Branch = if ($env:FLOW_MCP_BRANCH) { $env:FLOW_MCP_BRANCH } else { "main" }
$Dir = if ($env:FLOW_MCP_DIR) { $env:FLOW_MCP_DIR } else { Join-Path $env:USERPROFILE "flow-mcp" }

function Say($t) { Write-Host "`n$t" -ForegroundColor White }
function Fail($t) { Write-Host "`n$t" -ForegroundColor Red; exit 1 }

Say "1/5  Checking what this computer has"
if (-not (Get-Command git -ErrorAction SilentlyContinue)) { Fail "git is missing. Install it with: winget install Git.Git   (then open a new PowerShell window)" }
if (-not (Get-Command node -ErrorAction SilentlyContinue)) { Fail "Node.js is missing. Install it with: winget install OpenJS.NodeJS.LTS   (then open a new PowerShell window)" }
$major = [int](node -p "process.versions.node.split('.')[0]")
if ($major -lt 22) { Fail "Node.js $(node -v) is too old; flow-mcp needs 22 or newer: winget install OpenJS.NodeJS.LTS" }
$chrome = @("$env:ProgramFiles\Google\Chrome\Application\chrome.exe", "${env:ProgramFiles(x86)}\Google\Chrome\Application\chrome.exe", "$env:LOCALAPPDATA\Google\Chrome\Application\chrome.exe") | Where-Object { Test-Path $_ }
if (-not $chrome) { Write-Host "   ! Google Chrome was not found. Install it from https://www.google.com/chrome before using flow-mcp." }
if ($Dir -match "OneDrive") { Fail "Please install outside OneDrive folders (files there can be online-only). Try: `$env:FLOW_MCP_DIR = `"$env:USERPROFILE\flow-mcp`"" }
if (-not (Get-Command ffmpeg -ErrorAction SilentlyContinue)) { Write-Host "   (optional) FFmpeg is not installed; only needed to join clips or add sound: winget install Gyan.FFmpeg" }

Say "2/5  Getting flow-mcp into $Dir"
if (Test-Path (Join-Path $Dir ".git")) {
  git -C $Dir fetch --quiet origin $Branch
  if (git -C $Dir status --porcelain --untracked-files=no) { Fail "$Dir has local changes, so it was not updated. Commit or stash them, then run this again." }
  git -C $Dir checkout --quiet $Branch
  git -C $Dir merge --ff-only --quiet "origin/$Branch"
} else {
  if (Test-Path $Dir) { Fail "$Dir already exists and is not a flow-mcp checkout. Move it away or set FLOW_MCP_DIR." }
  git clone --quiet --branch $Branch $Repo $Dir
}
if ($LASTEXITCODE -ne 0) { Fail "Getting the code failed (see above)." }

Say "3/5  Installing and building"
Push-Location $Dir
try {
  npm ci --no-audit --no-fund --loglevel=error; if ($LASTEXITCODE -ne 0) { Fail "npm ci failed (see above)." }
  npm run --silent build; if ($LASTEXITCODE -ne 0) { Fail "Build failed (see above)." }
} finally { Pop-Location }
$Entry = Join-Path $Dir "dist\index.js"
$NodeBin = (Get-Command node).Source

Say "4/5  Connecting it to Claude"
if (Get-Command claude -ErrorAction SilentlyContinue) {
  claude mcp remove --scope user flow 2>$null | Out-Null
  claude mcp add --scope user flow -- "$NodeBin" "$Entry" | Out-Null
  Write-Host "   Claude Code: connected (every folder)"
} else {
  Write-Host "   Claude Code CLI not found; skipped. Later: claude mcp add --scope user flow -- node `"$Entry`""
}
$cfgDir = Join-Path $env:APPDATA "Claude"
if (Test-Path $cfgDir) {
  # Adds or replaces only the "flow" entry; every other server and setting is kept. A backup is written first.
  $cfg = Join-Path $cfgDir "claude_desktop_config.json"
  if (Test-Path $cfg) { Copy-Item $cfg "$cfg.bak" -Force }
  $env:CFG = $cfg; $env:NODE_BIN = $NodeBin; $env:ENTRY = $Entry
  node -e 'const fs=require("fs");const f=process.env.CFG;const cfg=fs.existsSync(f)&&fs.readFileSync(f,"utf8").trim()?JSON.parse(fs.readFileSync(f,"utf8")):{};cfg.mcpServers={...(cfg.mcpServers||{}),flow:{command:process.env.NODE_BIN,args:[process.env.ENTRY]}};fs.writeFileSync(f,JSON.stringify(cfg,null,2)+"\n");'
  Write-Host "   Claude Desktop: connected (restart Claude to load it)"
} else {
  Write-Host "   Claude Desktop not found; skipped."
}

Say "5/5  Google sign-in"
if (Test-Path (Join-Path $env:USERPROFILE ".flow-mcp\chrome-profile")) {
  Write-Host "   Already set up on this computer. To sign in again: cd `"$Dir`"; npm run login"
} else {
  Write-Host "   Once per computer: run  cd `"$Dir`"; npm run login"
  Write-Host "   A separate Chrome window opens; sign in to Google there yourself and open Flow."
}

Say "Done. Restart Claude and ask it: `"check my Flow session`"."

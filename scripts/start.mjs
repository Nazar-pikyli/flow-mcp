// Starts the MCP server from a fresh copy (the Claude Code plugin, or a checkout nobody has built yet): installs the
// dependencies and builds once, then runs dist/index.js. Everything it prints goes to stderr, because stdout carries
// the MCP conversation.
import { execSync } from "node:child_process";
import { existsSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const npm = (args) => execSync(`npm ${args}`, { cwd: root, stdio: ["ignore", 2, 2], shell: true });
if (!existsSync(join(root, "node_modules", "playwright-core"))) npm("ci --no-audit --no-fund --loglevel=error");
if (!existsSync(join(root, "dist", "index.js"))) npm("run --silent build");
await import(pathToFileURL(join(root, "dist", "index.js")).href);

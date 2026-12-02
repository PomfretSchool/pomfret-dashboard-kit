#!/bin/bash
# Pomfret Dashboards: one-time setup for a staff Mac. Safe to run again; it skips what's done.
#   From GitHub:      bash <(curl -fsSL https://raw.githubusercontent.com/PomfretSchool/pomfret-dashboard-kit/main/setup/mac-setup.sh)
#   From a USB stick: bash /Volumes/<stick>/mac-setup.sh
#   Report only:      add --check (changes nothing, opens nothing)
# Installs only for this user: no admin password, no Homebrew, no sudo.
set -u
CHECK=0; [ "${1:-}" = "--check" ] && CHECK=1
KIT="$HOME/Documents/Dashboards"
REPO="https://github.com/PomfretSchool/pomfret-dashboard-kit.git"
NODE_HOME="$HOME/.local/node"
export PATH="$NODE_HOME/bin:$PATH"

ok()   { printf '  \033[32m✓\033[0m %s\n' "$1"; }
todo() { printf '  \033[33m•\033[0m %s\n' "$1"; }
step() { printf '\n\033[1m%s\033[0m\n' "$1"; }
pause(){ [ $CHECK = 1 ] && return; printf '    %s  [Enter] ' "$1"; read -r _ </dev/tty; }

step "1. Claude desktop app"
if [ -d /Applications/Claude.app ] || [ -d "$HOME/Applications/Claude.app" ]; then ok "installed"
else todo "not installed"; [ $CHECK = 0 ] && open "https://claude.ai/download" && pause "Install Claude, open it once, sign in with the Pomfret account, then press Enter."; fi

step "2. Apple developer tools (for git)"
if xcode-select -p >/dev/null 2>&1; then ok "installed"
else
  todo "missing"
  if [ $CHECK = 0 ]; then
    xcode-select --install 2>/dev/null
    pause "Click Install in the box that appeared (may need an admin password). When it finishes, press Enter."
    xcode-select -p >/dev/null 2>&1 || { echo "  Developer tools still missing. Run this script again once they're installed."; exit 1; }
    ok "installed"
  fi
fi

step "3. Node (just for this user)"
if command -v node >/dev/null 2>&1; then ok "node $(node -v)"
elif [ $CHECK = 1 ]; then todo "missing"
else
  ARCH=$(uname -m | sed 's/x86_64/x64/')
  VER=$(curl -fsSL https://nodejs.org/dist/index.json 2>/dev/null | grep -o '"version":"v[0-9.]*"[^}]*"lts":"' | head -1 | cut -d'"' -f4)
  mkdir -p "$NODE_HOME" && curl -fsSL "https://nodejs.org/dist/$VER/node-$VER-darwin-$ARCH.tar.gz" | tar -xz -C "$NODE_HOME" --strip-components=1
  grep -q '.local/node/bin' ~/.zprofile 2>/dev/null || echo 'export PATH="$HOME/.local/node/bin:$PATH"' >> ~/.zprofile
  command -v node >/dev/null && ok "node $(node -v)" || { echo "  Node install failed (network?). Run again."; exit 1; }
fi

step "4. clasp (sends dashboards to Google)"
if command -v clasp >/dev/null 2>&1; then ok "clasp $(clasp --version 2>/dev/null)"
elif [ $CHECK = 1 ]; then todo "missing"
else npm install -g --silent @google/clasp >/dev/null 2>&1 && ok "clasp $(clasp --version)" || { echo "  clasp install failed. Run again."; exit 1; }; fi

step "5. Dashboard kit in Documents/Dashboards"
if [ -f "$KIT/CLAUDE.md" ]; then [ $CHECK = 0 ] && git -C "$KIT" pull --ff-only -q 2>/dev/null; ok "present"
elif [ -e "$KIT" ] && [ -n "$(ls -A "$KIT" 2>/dev/null)" ]; then todo "$KIT exists but isn't the kit; move it aside and run again"; exit 1
elif [ $CHECK = 1 ]; then todo "missing"
else git clone -q "$REPO" "$KIT" && ok "downloaded"; fi

step "6. Dashboard plugin for Claude"
SETTINGS="$HOME/.claude/settings.json"
if [ -f "$SETTINGS" ] && grep -q '"pomfret-dashboards@pomfret": *true' "$SETTINGS"; then ok "turned on"
elif [ $CHECK = 1 ]; then todo "not turned on"
else
  mkdir -p "$HOME/.claude"
  # Merge into the user's Claude settings, keeping everything already there.
  node -e '
    const fs = require("fs"), p = process.argv[1];
    let s = {}; try { s = JSON.parse(fs.readFileSync(p, "utf8")); } catch (e) { if (fs.existsSync(p)) { console.error("  settings.json is not valid JSON; left it alone"); process.exit(1); } }
    s.extraKnownMarketplaces = Object.assign({}, s.extraKnownMarketplaces, { pomfret: { source: { source: "github", repo: "PomfretSchool/pomfret-dashboard-kit" } } });
    s.enabledPlugins = Object.assign({}, s.enabledPlugins, { "pomfret-dashboards@pomfret": true });
    if (fs.existsSync(p)) fs.copyFileSync(p, p + ".before-pomfret");
    fs.writeFileSync(p, JSON.stringify(s, null, 2) + "\n");
  ' "$SETTINGS" && ok "turned on (takes effect in a new Claude conversation)"
fi

step "7. Google sign-in for dashboards"
if clasp show-authorized-user 2>/dev/null | grep -q "logged in as"; then ok "$(clasp show-authorized-user 2>/dev/null | head -1)"
elif [ $CHECK = 1 ]; then todo "not signed in"
else
  echo "    A Google page will open. Choose the @pomfret.org account (not personal Gmail) and click Allow."
  clasp login >/dev/null 2>&1
  clasp show-authorized-user 2>/dev/null | grep -q "logged in as" && ok "$(clasp show-authorized-user | head -1)" || todo "sign-in didn't finish; run again"
fi

step "8. Things only a person can click"
todo "Apps Script switch: turn 'Google Apps Script API' On"
todo "Claude: Settings → Connectors → connect Google Drive and Google Sheets (pomfret account)"
if [ $CHECK = 0 ]; then
  pause "Press Enter to open the Apps Script switch page."
  open "https://script.google.com/home/usersettings"
  pause "Turn it On, then press Enter."
fi

step "Done"
echo "  Open Claude → Code tab → new conversation, then type:"
echo "    /pomfret-dashboards:dashboards"
echo "  followed by a Google Sheet link and what you'd like to see."

#!/usr/bin/env bash
# Installs nebo for the current user (no sudo needed).
#   - removes the old 'nebo-shrink' install, if there is one
#   - creates an isolated Python environment in ~/.local/share/nebo-cli
#   - installs pikepdf (required) and pypdfium2 + numpy (for --verify)
#   - puts the command in ~/.local/bin/nebo
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
VENV="$HOME/.local/share/nebo-cli/venv"
BIN="$HOME/.local/bin"

if ! command -v python3 >/dev/null; then
  echo "✗ Python 3 is required. On Ubuntu/Debian: sudo apt install python3 python3-venv" >&2
  exit 1
fi
if [ ! -f "$HERE/nebo" ]; then
  echo "✗ Can't find 'nebo' next to this installer ($HERE)" >&2
  exit 1
fi

# --- remove the old version (it was called nebo-shrink) ---
OLD_BIN="$BIN/nebo-shrink"
OLD_DIR="$HOME/.local/share/nebo-shrink"
if [ -e "$OLD_BIN" ] || [ -e "$OLD_DIR" ]; then
  echo "→ Removing the old nebo-shrink install"
  rm -f "$OLD_BIN"
  rm -rf "$OLD_DIR"
fi
if command -v crontab >/dev/null && crontab -l 2>/dev/null | grep -q "nebo-shrink"; then
  echo "⚠ Your crontab still calls 'nebo-shrink'. Run 'crontab -e' and change it to 'nebo'." >&2
fi

echo "→ Creating Python environment in $VENV"
if ! python3 -m venv "$VENV" 2>/dev/null; then
  echo "✗ Couldn't create the environment. On Ubuntu/Debian: sudo apt install python3-venv" >&2
  exit 1
fi

echo "→ Installing dependencies (pikepdf, pypdfium2, numpy)"
"$VENV/bin/pip" install --quiet --upgrade pip
"$VENV/bin/pip" install --quiet pikepdf pypdfium2 numpy

echo "→ Installing the command in $BIN"
mkdir -p "$BIN"
{ echo "#!$VENV/bin/python"; tail -n +2 "$HERE/nebo"; } > "$BIN/nebo"
chmod 755 "$BIN/nebo"

echo "✓ Done. Try:  nebo --help"
case ":$PATH:" in
  *":$BIN:"*) ;;
  *) echo "⚠ $BIN is not in your PATH. Add this line to ~/.bashrc and open a new terminal:"
     echo "    export PATH=\"\$HOME/.local/bin:\$PATH\"" ;;
esac

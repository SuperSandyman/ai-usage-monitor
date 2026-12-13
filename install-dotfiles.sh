#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
target="${1:-$HOME/develop/dotfiles}/local/ai-usage-monitor"
mkdir -p "$target"
install -m644 default.nix panel.nix usage.py "$target/"
for file in plasmoid/metadata.json plasmoid/contents/ui/*.qml; do
  install -Dm644 "$file" "$target/$file"
done

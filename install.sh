#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

data="${XDG_DATA_HOME:-$HOME/.local/share}"
bin="$HOME/.local/bin"
app="$data/ai-usage"
plasmoid="$data/plasma/plasmoids/dev.sandyman.aiusage"

mkdir -p "$bin" "$app" "$plasmoid/contents/ui"
install -m644 usage.py "$app/usage.py"

cat > "$bin/ai-usage" <<EOF
#!/bin/sh
exec python3 -I "$app/usage.py" "\$@"
EOF
chmod 755 "$bin/ai-usage"

cp -r plasmoid/. "$plasmoid/"
sed -i "s|@collector@|$bin/ai-usage|g" "$plasmoid/contents/ui/main.qml"

printf '%s\n' "Installed ai-usage and AI Usage Monitor."

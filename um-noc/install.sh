#!/usr/bin/env bash
set -euo pipefail

DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"

"$DIR/1-base.sh"
"$DIR/2-desktop.sh"
"$DIR/fix-nemo-terminal.sh"
"$DIR/3-work-apps.sh"
"$DIR/4-config.sh"

echo
echo "All phases completed."
echo "Log out/reboot when ready: sudo reboot"

#!/usr/bin/env bash
set -euo pipefail

DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"

"$DIR/1-base.sh"
"$DIR/2-desktop.sh"

echo
echo "All phases completed."
echo "Log out/reboot when ready: sudo reboot"

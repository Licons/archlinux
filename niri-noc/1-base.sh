#!/usr/bin/env bash
set -euo pipefail
DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
exec "$DIR/../scripts/shared/1-base-niri.sh" sound-theme-freedesktop libheif xdg-user-dirs

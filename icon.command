#!/bin/zsh
# Copyright (C) 2026 egepmr
# SPDX-License-Identifier: GPL-3.0-or-later
set -eu
cd "${0:A:h}"
dir=$(mktemp -d)
icons="$dir/WindowDismiss.iconset"
mkdir "$icons"
xcrun swift -module-cache-path "${TMPDIR:-/tmp}/WindowDismiss-cache" Icon.swift "$dir/master.png"
for n in 16 32 128 256 512; do
  sips -z $n $n "$dir/master.png" --out "$icons/icon_${n}x${n}.png" >/dev/null
  sips -z $((2*n)) $((2*n)) "$dir/master.png" --out "$icons/icon_${n}x${n}@2x.png" >/dev/null
done
xcrun swift -module-cache-path "${TMPDIR:-/tmp}/WindowDismiss-cache" Pack.swift "$icons"

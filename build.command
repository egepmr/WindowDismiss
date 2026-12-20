#!/bin/zsh
# Copyright (C) 2026 egepmr
# SPDX-License-Identifier: GPL-3.0-or-later
set -eu
cd "${0:A:h}"
stage=$(mktemp -d)
app="$stage/WindowDismiss.app"
mkdir -p "$app/Contents/MacOS"
mkdir -p "$app/Contents/Resources"
cp LICENSE NOTICE.txt "$app/Contents/Resources/"
cp WindowDismiss.icns "$app/Contents/Resources/"
cp Info.plist "$app/Contents/"
minimum=$(plutil -extract LSMinimumSystemVersion raw Info.plist)
xcrun swiftc -target "arm64-apple-macosx${minimum}" -swift-version 5 -module-cache-path "${TMPDIR:-/tmp}/WindowDismiss-cache" main.swift -o "$app/Contents/MacOS/WindowDismiss"
# Use a consistent signing identity across releases when available.
codesign --force --sign "${WINDOWDISMISS_SIGN_IDENTITY:--}" "$app"
codesign --verify --strict "$app"
mkdir -p build
ditto --noextattr "$app" build/WindowDismiss.app
codesign --verify build/WindowDismiss.app

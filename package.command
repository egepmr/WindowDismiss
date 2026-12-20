#!/bin/zsh
# SPDX-License-Identifier: GPL-3.0-or-later
# Requires dmgbuild 1.6.5 on PATH. Only used when packaging a release.
set -eu
cd "${0:A:h}"
version=$(plutil -extract CFBundleShortVersionString raw Info.plist)
stage=$(mktemp -d)
mkdir -p releases "$stage/source"
cp main.swift Info.plist WindowDismiss.icns Icon.swift Pack.swift build.command icon.command NOTICE.txt LICENSE package.command "$stage/source/"
mkdir "$stage/source/packaging"
cp packaging/{Background.swift,layout.py} "$stage/source/packaging/"
(cd "$stage/source" && zip -qr "$stage/Source.zip" . && zsh build.command)
ditto "$stage/source/build/WindowDismiss.app" "$stage/WindowDismiss.app"
cp LICENSE "$stage/LICENSE.txt"
xcrun swift -module-cache-path "${TMPDIR:-/tmp}/WindowDismiss-cache" packaging/Background.swift "$stage"
name="WindowDismiss-$version-arm64.dmg"
dmgbuild -s packaging/layout.py -D stage="$stage" "WindowDismiss $version" "$stage/$name"
hdiutil verify -quiet "$stage/$name"
mkdir "$stage/check"
hdiutil attach -quiet -readonly -nobrowse -mountpoint "$stage/check" "$stage/$name"
trap 'hdiutil detach -quiet "$stage/check"' EXIT
codesign --verify --strict "$stage/check/WindowDismiss.app"
test "$(readlink "$stage/check/Applications")" = /Applications
unzip -tq "$stage/check/Source.zip"
mv "$stage/$name" "releases/$name"
shasum -a 256 "releases/$name"

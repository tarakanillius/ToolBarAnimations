#!/bin/zsh
# Measures scenes and writes pictures of them, without starting the app.
#   Tools/preview.sh snow          first theme
#   Tools/preview.sh snow all      every theme
#   Tools/preview.sh snow 0 card   as shown in the panel
# Output goes to $PREVIEW_DIR, or build/previews.
set -e
root=${0:A:h:h}
out=${PREVIEW_DIR:-$root/build/previews}
mkdir -p $out
app=$root/ToolBarAnimations
work=$out/.work
mkdir -p $work
# Shaders and Swift compile side by side.
(cd $app && for file in **/*.metal; do
  xcrun metal -std=metal3.1 -c $file -o $work/${${file:t}%.metal}.air &
done; wait) &
swiftc -O -wmo -swift-version 6 -module-name Preview -o $work/preview \
  $root/Tools/Preview/main.swift $app/{Engine,Rendering,Audio,Settings,UI,Animations}/**/*.swift
wait
xcrun metallib $work/*.air -o $work/default.metallib
$work/preview $out "$@"

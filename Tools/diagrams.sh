#!/bin/zsh
# Turns docs/diagrams into pictures. Needs Node, Google Chrome and `brew install webp`.
# Pictures keep their colors in every browser and theme.
set -e
root=${0:A:h:h}
out=$root/build/diagrams
mkdir -p $out
export PUPPETEER_SKIP_DOWNLOAD=1
export PUPPETEER_EXECUTABLE_PATH=${PUPPETEER_EXECUTABLE_PATH:-/Applications/Google Chrome.app/Contents/MacOS/Google Chrome}
for source in $root/docs/diagrams/*.mmd; do
  name=${source:t:r}
  npx --yes @mermaid-js/mermaid-cli@11 --quiet -i $source -o $out/$name.png -c $root/docs/diagrams/theme.json -C $root/docs/diagrams/style.css -b '#12161d' -s 2
  cwebp -quiet -lossless $out/$name.png -o $root/docs/images/diagram-$name.webp
done

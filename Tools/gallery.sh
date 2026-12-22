#!/bin/zsh
# Renews the pictures in docs/images. Needs `brew install webp` for the moving header.
set -e
root=${0:A:h:h}
out=$root/build/gallery
images=$root/docs/images
mkdir -p $out $images
PREVIEW_DIR=$out $root/Tools/preview.sh gallery
for picture in $out/*.png; do
  cwebp -quiet -q 86 $picture -o $images/${picture:t:r}.webp
done
# Smaller, so the page loads quickly.
sips --resampleWidth 1100 $out/.frames/*.png > /dev/null
img2webp -loop 0 -lossy -q 55 -m 6 -d 67 $out/.frames/*.png -o $images/header.webp
rm -r $out/.frames

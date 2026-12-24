#!/bin/zsh
# Builds dist/Brim.app. Needs only Apple's command line tools.
#   ./build.sh          build
#   ./build.sh install  build, copy to /Applications and open
set -e
cd "${0:A:h}"
app=dist/Brim.app; res=$app/Contents/Resources
mkdir -p .build/support
(
  [[ .build/support/brimmedia.dylib -nt Support/media.m ]] || clang -dynamiclib -fobjc-arc -O2 -arch arm64 -arch arm64e -arch x86_64 -mmacosx-version-min=15.0 \
    -framework Foundation -framework ImageIO -framework CoreGraphics Support/media.m -o .build/support/brimmedia.dylib
) & media=$!
(
  [[ .build/support/Brim.icns -nt Support/icon.swift ]] || { swift Support/icon.swift .build/support/Brim.iconset && iconutil -c icns .build/support/Brim.iconset -o .build/support/Brim.icns }
) & icon=$!
swift build -c release --product Brim
wait $media; wait $icon
rm -rf $app; mkdir -p $app/Contents/MacOS $res
cp "$(swift build -c release --show-bin-path)/Brim" $app/Contents/MacOS/Brim
cp Support/Info.plist $app/Contents/Info.plist
cp Support/media.pl .build/support/brimmedia.dylib .build/support/Brim.icns $res/
codesign --force --sign "${BRIM_IDENTITY:--}" $res/brimmedia.dylib
codesign --force --sign "${BRIM_IDENTITY:--}" $app
echo "Built $PWD/$app"
if [[ $1 == install ]]; then
  pkill -x Brim || true
  rm -rf /Applications/Brim.app; cp -R $app /Applications/; open /Applications/Brim.app
fi

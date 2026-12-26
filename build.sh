#!/bin/zsh
# Builds dist/Brim.app. Needs only Apple's command line tools.
#   ./build.sh          build
#   ./build.sh install  build, copy to /Applications and open
set -e
cd "${0:A:h}"
app=dist/Brim.app; res=$app/Contents/Resources
mkdir -p .build/support
(
  [[ .build/support/Brim.icns -nt Support/icon.swift && .build/support/Brim.icns -nt Support/icon.jpg ]] || { swift Support/icon.swift .build/support/Brim.iconset && iconutil -c icns .build/support/Brim.iconset -o .build/support/Brim.icns }
  # What is playing may only be asked by macOS's own programs, so this small part is run by one of them.
  [[ .build/support/nowplaying.dylib -nt Support/nowplaying.m ]] || clang -fobjc-arc -dynamiclib -O2 -arch arm64e -arch arm64 -arch x86_64 -mmacosx-version-min=15.0 -framework Foundation Support/nowplaying.m -o .build/support/nowplaying.dylib
) & parts=$!
swift build -c release --product Brim
wait $parts
rm -rf $app; mkdir -p $app/Contents/MacOS $res
cp "$(swift build -c release --show-bin-path)/Brim" $app/Contents/MacOS/Brim
cp Support/Info.plist $app/Contents/Info.plist
cp Support/Figtree.ttf Support/Figtree-OFL.txt $res/
cp .build/support/Brim.icns .build/support/nowplaying.dylib $res/
codesign --force --sign "${BRIM_IDENTITY:--}" $res/nowplaying.dylib 2>/dev/null
# Without a developer certificate each build looks like a new app to macOS, and its permissions are lost. Naming the app
# in the requirement keeps them. Set BRIM_IDENTITY to sign properly instead.
if [[ -n $BRIM_IDENTITY ]]; then codesign --force --sign "$BRIM_IDENTITY" $app
else codesign --force --sign - -r='designated => identifier "app.brim.Brim"' $app; fi
echo "Built $PWD/$app"
if [[ $1 == install ]]; then
  pkill -x Brim || true
  rm -rf /Applications/Brim.app; cp -R $app /Applications/; open /Applications/Brim.app
fi

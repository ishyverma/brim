#!/bin/zsh
# Runs the tests. Without Xcode, Swift needs telling where its test framework and macros are.
set -e
cd "${0:A:h}"
T=/Library/Developer/CommandLineTools
flags=()
if [[ "$(xcode-select -p)" == "$T" ]]; then
  F=$T/Library/Developer/Frameworks
  flags=(-Xswiftc -F$F -Xswiftc -plugin-path -Xswiftc $T/usr/lib/swift/host/plugins/testing -Xlinker -F$F -Xlinker -rpath -Xlinker $F -Xlinker -rpath -Xlinker $T/Library/Developer/usr/lib)
fi
swift test --scratch-path .build/tests "${flags[@]}" "$@"

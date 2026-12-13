#!/bin/zsh
# Chạy kiểm thử đơn vị. Máy có Xcode thì `swift test` là đủ; máy chỉ có Command Line Tools
# phải chỉ thêm chỗ để thư viện Swift Testing.
set -euo pipefail
cd "${0:A:h}"

CLT=/Library/Developer/CommandLineTools
if [[ "$(xcode-select -p)" == "$CLT" ]]; then
  F="$CLT/Library/Developer/Frameworks"
  L="$CLT/Library/Developer/usr/lib"
  swift test \
    -Xswiftc -F -Xswiftc "$F" \
    -Xswiftc -plugin-path -Xswiftc "$CLT/usr/lib/swift/host/plugins/testing" \
    -Xlinker -F -Xlinker "$F" \
    -Xlinker -rpath -Xlinker "$F" \
    -Xlinker -rpath -Xlinker "$L" "$@"
else
  swift test "$@"
fi

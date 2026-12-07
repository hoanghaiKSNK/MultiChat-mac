#!/bin/zsh
# Build bản release và đóng gói thành "MultiChat.app" trong thư mục này.
set -euo pipefail
cd "${0:A:h}"

swift build -c release
APP="MultiChat.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/HopTinNhan "$APP/Contents/MacOS/HopTinNhan"
cp Info.plist "$APP/Contents/Info.plist"
# Ký bằng chứng chỉ tự ký "Hop Tin Nhan Local" trong Keychain: danh tính cố định nên macOS giữ
# quyền Trợ năng, camera, micro qua các lần build. Chưa có chứng chỉ thì ký ad-hoc (mỗi lần build
# phải cấp lại quyền).
DANH_TINH=$(security find-identity -p codesigning | awk '/"Hop Tin Nhan Local"/ {print $2; exit}')
if [[ -n "$DANH_TINH" ]]; then
  codesign --force --sign "$DANH_TINH" --identifier local.hoptinnhan "$APP"
else
  echo "Không thấy chứng chỉ Hop Tin Nhan Local, ký ad-hoc."
  codesign --force --sign - "$APP"
fi
echo "Đã build: $PWD/$APP"

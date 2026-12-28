#!/bin/sh
# 빌드 → ~/Applications 에 설치 → 시스템 단축키 설정 → 로그인 시 자동 실행 등록.
# 다시 실행해도 된다(업데이트). 단, 다시 서명되므로 권한을 다시 허용해야 할 수 있다.
set -eu
cd "$(dirname "$0")/.."

LABEL=local.hhkb-hangul
APP="$HOME/Applications/HHKBHangul.app"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"

mkdir -p build
swiftc -O -o build/HHKBHangul Sources/main.swift
build/HHKBHangul --selftest

mkdir -p "$APP/Contents/MacOS"
cp Resources/Info.plist "$APP/Contents/Info.plist"
# 실행 중인 바이너리를 덮어쓰지 않도록 옮겨서 교체한다.
cp build/HHKBHangul "$APP/Contents/MacOS/HHKBHangul.new"
mv "$APP/Contents/MacOS/HHKBHangul.new" "$APP/Contents/MacOS/HHKBHangul"
codesign --force --sign - --identifier "$LABEL" "$APP"

# "이전 입력 소스 선택"(60번)을 ⌃⌥⌘F19 로 바꾼다. 앱이 이 단축키를 대신 누른다.
# 값: 65535(문자 없음), 80(F19), 10223616(⌃⌥⌘ + fn)
defaults write com.apple.symbolichotkeys AppleSymbolicHotKeys -dict-add 60 \
  '<dict><key>enabled</key><true/><key>value</key><dict><key>type</key><string>standard</string><key>parameters</key><array><integer>65535</integer><integer>80</integer><integer>10223616</integer></array></dict></dict>'
/System/Library/PrivateFrameworks/SystemAdministration.framework/Resources/activateSettings -u

mkdir -p "$HOME/Library/LaunchAgents" "$HOME/Library/Logs"
sed "s|__HOME__|$HOME|g" "launchd/$LABEL.plist" > "$PLIST"
launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
launchctl bootstrap "gui/$(id -u)" "$PLIST"

cat <<'EOF'

설치 완료. 시스템 설정 → 개인정보 보호 및 보안에서 HHKBHangul 을 허용하세요:
  1. 입력 모니터링
  2. 시스템 및 앱 보호 기능 오버라이드 (예전 이름: 손쉬운 사용)
이미 목록에 있으면 − 로 지우고 + 로 ~/Applications/HHKBHangul.app 을 다시 추가하세요.
허용한 뒤 다시 시작:  launchctl kickstart -k gui/$(id -u)/local.hhkb-hangul
로그:  ~/Library/Logs/hhkb-hangul.log
EOF

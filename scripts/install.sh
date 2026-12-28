#!/bin/sh
# 빌드 → ~/Applications 에 설치 → 시스템 단축키 설정 → 앱 실행.
#   ./scripts/install.sh        토글 방식(왼쪽 Control). "이전 입력 소스 선택"을 ⌃⌥⌘F19 로 바꾼다.
#   ./scripts/install.sh kana   英数/かな 방식(왼쪽·오른쪽 ◇). 시스템 단축키는 건드리지 않는다.
# 다시 실행해도 된다(업데이트). 단, 다시 서명되므로 권한을 다시 허용해야 할 수 있다.
set -eu
cd "$(dirname "$0")/.."

ID=io.github.kor-mark.hhkb-tap-switch
APP="$HOME/Applications/HHKBTapSwitch.app"
# 예전 이름(1.x LaunchAgent, 2.0 HHKBTapSwitch.app)에서 옮겨 온다.
OLD_ID=local.hhkb-hangul
OLD_APP="$HOME/Applications/HHKBHangul.app"
OLD_PLIST="$HOME/Library/LaunchAgents/$OLD_ID.plist"
MODE=${1:-toggle}
case "$MODE" in toggle|kana) ;; *) echo "사용법: $0 [toggle|kana]"; exit 1 ;; esac

mkdir -p build
swiftc -O -o build/HHKBTapSwitch Sources/main.swift
build/HHKBTapSwitch --selftest

# 1.x 의 LaunchAgent 방식에서 옮겨 온다. 자동 실행은 이제 메뉴의 "로그인 시 자동 실행"으로 켠다.
if [ -f "$OLD_PLIST" ]; then
  launchctl bootout "gui/$(id -u)/$OLD_ID" 2>/dev/null || true
  rm -f "$OLD_PLIST"
fi
pkill -x HHKBHangul 2>/dev/null || true
if [ -d "$OLD_APP" ]; then
  "$OLD_APP/Contents/MacOS/HHKBHangul" --unregister 2>/dev/null || true
  rm -rf "$OLD_APP"
fi
pkill -x HHKBTapSwitch 2>/dev/null || true

mkdir -p "$APP/Contents/MacOS" "$HOME/Library/Logs"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp build/HHKBTapSwitch "$APP/Contents/MacOS/HHKBTapSwitch"
# 키체인에 "hhkb-tap-switch Local Signing" 인증서가 있으면 그것으로 서명한다(scripts/make-cert.sh).
# 서명 요건을 "이 식별자 + 이 인증서"로 고정해, 다시 빌드해도 권한이 풀리지 않게 한다.
# 없으면 ad-hoc 서명 → 다시 빌드할 때마다 권한을 다시 허용해야 한다.
CERT=$(security find-identity -p codesigning | awk '/"hhkb-tap-switch Local Signing"/ {print $2; exit}')
if [ -n "$CERT" ]; then
  codesign --force --sign "$CERT" --identifier "$ID" \
    -r="designated => identifier \"$ID\" and certificate leaf = H\"$CERT\"" "$APP"
else
  codesign --force --sign - --identifier "$ID" "$APP"
fi

if [ "$MODE" = kana ]; then
  defaults write "$ID" mode eisuKana
else
  defaults write "$ID" mode toggle
  # "이전 입력 소스 선택"(60번)을 ⌃⌥⌘F19 로 바꾼다. 앱이 이 단축키를 대신 누른다.
  # 값: 65535(문자 없음), 80(F19), 10223616(⌃⌥⌘ + fn)
  defaults write com.apple.symbolichotkeys AppleSymbolicHotKeys -dict-add 60 \
    '<dict><key>enabled</key><true/><key>value</key><dict><key>type</key><string>standard</string><key>parameters</key><array><integer>65535</integer><integer>80</integer><integer>10223616</integer></array></dict></dict>'
  /System/Library/PrivateFrameworks/SystemAdministration.framework/Resources/activateSettings -u
fi

open "$APP"

# 안내 문구는 macOS 언어를 따른다(앱 메뉴와 같은 규칙).
LANG_CODE=$(defaults read -g AppleLanguages 2>/dev/null | sed -n '2p' | tr -d ' ",' | cut -c1-2)
case "$LANG_CODE" in
ko) cat <<'EOF'

설치 완료. 메뉴 막대에 ⌨ 아이콘이 생깁니다.
시스템 설정 → 개인정보 보호 및 보안에서 HHKBTapSwitch 를 허용하세요:
  1. 입력 모니터링
  2. 시스템 및 앱 보호 기능 오버라이드 (예전 이름: 손쉬운 사용)
이미 목록에 있으면 − 로 지우고 + 로 ~/Applications/HHKBTapSwitch.app 을 다시 추가하세요.
허용한 뒤 아이콘 메뉴 → "권한 허용 후 다시 시작", 그리고 "로그인 시 자동 실행"을 켜세요.
EOF
;;
ja) cat <<'EOF'

インストール完了。メニューバーに ⌨ アイコンが表示されます。
システム設定 → プライバシーとセキュリティ で HHKBTapSwitch を許可してください:
  1. 入力監視
  2. アクセシビリティ（macOS 27 では項目名が変わっています）
すでにリストにある場合は − で削除し、+ で ~/Applications/HHKBTapSwitch.app を追加し直してください。
許可したら、アイコンのメニュー →「権限を許可したら再起動」、そして「ログイン時に起動」をオンにしてください。
EOF
;;
*) cat <<'EOF'

Installed. A ⌨ icon appears in the menu bar.
In System Settings → Privacy & Security, allow HHKBTapSwitch under:
  1. Input Monitoring
  2. Accessibility (renamed in macOS 27)
If it is already listed, remove it with − and add ~/Applications/HHKBTapSwitch.app again with +.
Then use the icon menu → "Restart After Granting Permissions" and turn on "Launch at Login".
EOF
;;
esac

#!/bin/sh
# 앱 종료·로그인 항목 해제 → 앱 삭제 → "이전 입력 소스 선택" 단축키를 기본값(⌃Space)으로 되돌린다.
set -eu

OLD_ID=local.hhkb-hangul

# 예전 이름(2.0 HHKBHangul)으로 설치된 것도 함께 지운다.
for NAME in HHKBTapSwitch HHKBHangul; do
  APP="$HOME/Applications/$NAME.app"
  pkill -x "$NAME" 2>/dev/null || true
  [ -x "$APP/Contents/MacOS/$NAME" ] && "$APP/Contents/MacOS/$NAME" --unregister || true
  rm -rf "$APP"
done
# 1.x 의 LaunchAgent 가 남아 있으면 함께 지운다.
launchctl bootout "gui/$(id -u)/$OLD_ID" 2>/dev/null || true
rm -f "$HOME/Library/LaunchAgents/$OLD_ID.plist"

# 값: 32(스페이스 문자), 49(Space), 262144(⌃)
defaults write com.apple.symbolichotkeys AppleSymbolicHotKeys -dict-add 60 \
  '<dict><key>enabled</key><true/><key>value</key><dict><key>type</key><string>standard</string><key>parameters</key><array><integer>32</integer><integer>49</integer><integer>262144</integer></array></dict></dict>'
/System/Library/PrivateFrameworks/SystemAdministration.framework/Resources/activateSettings -u

echo "삭제 완료. 시스템 설정의 권한 목록에 남은 HHKBTapSwitch(예전 이름 HHKBHangul) 항목은 직접 지우세요."

#!/bin/sh
# 자동 실행 해제 → 앱 삭제 → "이전 입력 소스 선택" 단축키를 기본값(⌃Space)으로 되돌린다.
set -eu

LABEL=local.hhkb-hangul
launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
rm -f "$HOME/Library/LaunchAgents/$LABEL.plist"
rm -rf "$HOME/Applications/HHKBHangul.app"

# 값: 32(스페이스 문자), 49(Space), 262144(⌃)
defaults write com.apple.symbolichotkeys AppleSymbolicHotKeys -dict-add 60 \
  '<dict><key>enabled</key><true/><key>value</key><dict><key>type</key><string>standard</string><key>parameters</key><array><integer>32</integer><integer>49</integer><integer>262144</integer></array></dict></dict>'
/System/Library/PrivateFrameworks/SystemAdministration.framework/Resources/activateSettings -u

echo "삭제 완료. 시스템 설정의 권한 목록에 남은 HHKBHangul 항목은 직접 지우세요."

# hhkb-hangul

해피해킹(HHKB)의 왼쪽 **Control 을 혼자 짧게 누르면 한/영 전환**, 다른 키와 함께 누르면 그대로 **Control** 로 쓰게 해 주는 macOS 백그라운드 앱입니다.

> **English:** A tiny macOS background agent for HHKB users. Tap left Control alone to toggle Korean/English input; hold it with another key and it stays Control. No driver, listen-only, ~150 lines of Swift.

## 특징

- **드라이버 없음.** Karabiner 같은 가상 키보드 없이 키 입력을 **듣기만** 합니다. 키를 바꾸거나 저장·전송하지 않습니다.
- **해피해킹에만 적용.** 제조사 ID `0x04FE`(PFU)인 키보드만 봅니다. 맥북 내장 키보드는 그대로입니다.
- **앱·웹페이지에도 확실히 반영.** 입력 소스를 직접 바꾸지 않고 시스템 단축키를 대신 누르는 방식이라, 메뉴 막대만 바뀌고 입력창에는 반영이 안 되는 문제가 없습니다.
- 화면이 없습니다. Dock·메뉴 막대 아이콘 없이 로그인하면 자동으로 실행됩니다.

## 동작

| 누르는 방법 | 결과 |
|---|---|
| Control 만 0.3초 안에 눌렀다 뗌 | 한/영 전환 |
| Control + 다른 키 (예: ⌃C) | 평소처럼 Control |
| Control 만 0.3초 넘게 누름 | 아무 일 없음 |
| Control 을 누른 채 클릭·스크롤 | 아무 일 없음 |

전환은 시스템 단축키 "이전 입력 소스 선택"을 `⌃⌥⌘F19` 로 바꿔 두고, 앱이 그 단축키를 대신 누르는 방식입니다. 그래서 `⌃Space` 는 앱(예: VS Code 자동완성)에서 자유롭게 쓸 수 있게 됩니다.

## 요구 사항

- macOS (macOS 27 에서 사용 중)
- Xcode Command Line Tools (`xcode-select --install`) — `swiftc` 로 빌드합니다
- 입력 소스: **ABC** 와 **두벌식** 두 개만 쓰는 구성을 기준으로 합니다

## 설치

```sh
git clone https://github.com/kor-mark/hhkb-hangul.git
cd hhkb-hangul
./scripts/install.sh
```

설치 후 **시스템 설정 → 개인정보 보호 및 보안**에서 `HHKBHangul` 을 허용하세요.

1. **입력 모니터링** — 키 입력을 듣기 위해
2. **시스템 및 앱 보호 기능 오버라이드** — 전환 단축키를 보내기 위해 (macOS 27 이전에는 "손쉬운 사용")

허용한 뒤 다시 시작합니다.

```sh
launchctl kickstart -k gui/$(id -u)/local.hhkb-hangul
```

2번 권한이 없어도 동작은 하지만, 입력 소스를 직접 바꾸는 예전 방식으로 전환되어 일부 앱에서 반영이 안 될 수 있습니다.

## 삭제

```sh
./scripts/uninstall.sh
```

"이전 입력 소스 선택" 단축키도 기본값(`⌃Space`)으로 되돌립니다. 권한 목록의 항목은 직접 지워 주세요.

## 설정 바꾸기

`Sources/main.swift` 맨 위 상수를 고친 뒤 `./scripts/install.sh` 를 다시 실행합니다.

- `vendorPFU` — 다른 키보드에 쓰려면 그 키보드의 제조사 ID (`ioreg -r -c IOHIDDevice -l | grep VendorID`)
- `tapLimit` — 탭으로 인정하는 최대 시간(초)

## 문제 해결

로그: `~/Library/Logs/hhkb-hangul.log`

| 증상 | 원인·해결 |
|---|---|
| 로그에 "입력 모니터링 권한 대기 중" 반복 | 입력 모니터링 권한을 허용하세요 |
| 로그에 "키 보내기 권한 없음" | 2번 권한을 허용하고 다시 시작하세요 |
| 다시 설치한 뒤 동작 안 함 | 다시 서명되면서 권한이 풀립니다. 목록에서 지우고 다시 추가하세요 |
| 전환이 느림 | LaunchAgent 의 `ProcessType=Interactive` 가 빠졌는지 확인하세요. 없으면 macOS 가 백그라운드 작업으로 보고 우선순위를 낮춥니다 |

### 알려진 문제

- 일부 터미널 앱에서 한글을 **조합하는 중에** `⌘A` 같은 단축키가 무시될 수 있습니다. 앱의 한글 조합 처리 문제로, 이 앱과는 관계없습니다. 화살표 키나 `Esc` 로 조합을 끝낸 뒤 누르면 됩니다.
- ad-hoc 서명이라 다시 빌드할 때마다 권한을 다시 허용해야 합니다.

## 왜 이렇게 만들었나

- **macOS 27 의 권한 이름 변경.** 예전 "손쉬운 사용" 권한이 "시스템 및 앱 보호 기능 오버라이드"로 바뀌어, Karabiner-Elements 16 이상을 허용할 곳을 찾기 어려웠습니다. 그래서 권한이 덜 필요한 방식으로 직접 만들었습니다.
- **`TISSelectInputSource` 의 한계.** 백그라운드에서 입력 소스를 직접 바꾸면 메뉴 막대는 바뀌어도 앞에 있는 앱의 입력창에는 반영이 안 되는 경우가 있습니다. 사람이 단축키를 누른 것과 같은 경로를 타도록 바꿨습니다.
- **보조 키까지 보내는 이유.** 입력 소스 전환은 `⌘Tab` 처럼 보조 키를 뗄 때 확정됩니다. F19 만 보내면 전환이 늦거나 누락되어서, ⌃⌥⌘ 누름·뗌까지 실제 키보드처럼 보냅니다.

## 라이선스

[MIT](LICENSE)

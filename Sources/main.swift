// 해피해킹의 키를 단독으로 짧게 누르면 입력 소스를 전환하는 메뉴 막대 앱. 전환 방식은 두 가지:
//  - 토글: 왼쪽 Control 단독 → "이전 입력 소스 선택" (한/영 등 마지막 두 입력 소스를 오감)
//  - 英数/かな: 왼쪽 ◇(⌘) 단독 → 英数, 오른쪽 ◇(⌘) 단독 → かな (일본에서 흔히 쓰는 고정 방식)
// 키 이벤트를 듣기만 하고 바꾸거나 저장·전송하지 않는다 → 입력 모니터링 권한 필요.
// 전환은 시스템 단축키 "이전 입력 소스 선택"(⌃⌥⌘F19)을 대신 눌러서 한다 → 키 보내기 권한
// (시스템 및 앱 보호 기능 오버라이드) 필요. TISSelectInputSource 는 메뉴 막대만 바뀌고
// 앞의 앱·웹페이지에 반영 안 되는 경우가 있어서다. 권한이 없으면 그 방식으로 대신 전환한다.
import AppKit
import Carbon
import IOKit.hid
import ServiceManagement

let vendorPFU = 0x04FE  // 해피해킹 제조사 ID (블루투스·USB 공통)
let leftControl: UInt32 = 0xE0
let leftCommand: UInt32 = 0xE3  // HHKB 왼쪽 ◇
let rightCommand: UInt32 = 0xE7  // HHKB 오른쪽 ◇
let tapKeys: Set<UInt32> = [leftControl, leftCommand, rightCommand]
let tapLimits = [0.2, 0.3, 0.4]  // 메뉴에서 고르는 탭 인정 시간(초)
let defaults = UserDefaults.standard
defaults.register(defaults: ["tapLimit": 0.3, "enabled": true, "mode": "toggle"])
let logPath = NSHomeDirectory() + "/Library/Logs/hhkb-tap-switch.log"

// 메뉴 문구는 macOS 언어를 따른다: 한국어 / 일본어 / 그 밖은 영어. 로그는 한국어로 둔다.
let languages = ["ko", "ja", "en"]
let language = languages.first { (Locale.preferredLanguages.first ?? "en").hasPrefix($0) } ?? "en"
let strings: [String: [String]] = [  // [ko, ja, en]
    "enabled": ["사용 중", "有効", "Enabled"],
    "keyboard": ["해피해킹: %@", "HHKB: %@", "HHKB: %@"],
    "connected": ["연결됨", "接続中", "Connected"],
    "disconnected": ["연결 안 됨", "未接続", "Not connected"],
    "listenPermission": ["입력 모니터링 권한: %@", "入力監視: %@", "Input Monitoring: %@"],
    "postPermission": ["키 보내기 권한: %@", "キー送信（アクセシビリティ）: %@", "Send Keys (Accessibility): %@"],
    "granted": ["허용됨", "許可済み", "Allowed"],
    "required": ["필요 — 설정 열기", "必要 — 設定を開く", "Required — Open Settings"],
    "restart": ["권한 허용 후 다시 시작", "権限を許可したら再起動", "Restart After Granting Permissions"],
    "tapLimit": ["탭 인정 시간", "タップ判定時間", "Tap Time Limit"],
    "seconds": ["%.1f초", "%.1f秒", "%.1f s"],
    "mode": ["전환 방식", "切り替え方式", "Switch Mode"],
    "modeToggle": ["토글 — 왼쪽 Control (한/영 등)", "トグル — 左 Control（直前の入力ソース）", "Toggle — Left Control (previous input source)"],
    "modeEisuKana": ["英数/かな — 왼쪽 ◇ / 오른쪽 ◇ (일본어)", "英数/かな — 左 ◇ / 右 ◇", "英数/かな — Left ◇ / Right ◇ (Japanese)"],
    "login": ["로그인 시 자동 실행", "ログイン時に起動", "Launch at Login"],
    "log": ["로그 보기", "ログを表示", "Show Log"],
    "quit": ["종료", "終了", "Quit"],
]
func t(_ key: String, _ args: CVarArg...) -> String {
    let text = strings[key]![languages.firstIndex(of: language)!]
    return args.isEmpty ? text : String(format: text, arguments: args)
}

struct TapDetector {
    var down: (key: UInt32, at: Double)?
    var held: Set<UInt32> = []  // 지금 눌려 있는 탭 후보 키 (⌃⌘ 처럼 둘을 함께 누르면 탭이 아니다)

    /// 단독 탭이 완성된 순간에만 그 키와 누르고 있던 시간을 돌려준다.
    mutating func handle(usage: UInt32, pressed: Bool, at time: Double, limit: Double) -> (key: UInt32, held: Double)? {
        guard tapKeys.contains(usage) else { down = nil; return nil }
        if pressed {
            down = held.isEmpty ? (usage, time) : nil
            held.insert(usage)
            return nil
        }
        held.remove(usage)
        defer { down = nil }
        guard let d = down, d.key == usage, time - d.at < limit else { return nil }
        return (usage, time - d.at)
    }
}

func currentID() -> String {
    let source = TISCopyCurrentKeyboardInputSource().takeRetainedValue()
    return Unmanaged<CFString>.fromOpaque(TISGetInputSourceProperty(source, kTISPropertyInputSourceID))
        .takeUnretainedValue() as String
}

func toggleInputSource() {
    let abc = "com.apple.keylayout.ABC"
    let target = currentID() == abc ? "com.apple.inputmethod.Korean.2SetKorean" : abc
    let filter = [kTISPropertyInputSourceID as String: target] as CFDictionary
    guard let source = (TISCreateInputSourceList(filter, false)?.takeRetainedValue() as? [TISInputSource])?.first
    else { NSLog("입력 소스를 찾을 수 없음: \(target)"); return }
    let status = TISSelectInputSource(source)
    if status != noErr { NSLog("입력 소스 전환 실패: \(status)") }
}

/// 시스템 단축키 ⌃⌥⌘F19 를 한 번 누른다. privateState 라 실제 키보드의 보조 키 상태와 섞이지 않는다.
/// 입력 소스 전환은 ⌘Tab 처럼 보조 키를 뗄 때 확정되므로, 보조 키 누름·뗌까지 실제 키보드처럼 보낸다.
func pressSwitchHotkey() {
    let source = CGEventSource(stateID: .privateState)
    let mods: [(Int, CGEventFlags)] = [(kVK_Control, .maskControl), (kVK_Option, .maskAlternate), (kVK_Command, .maskCommand)]
    var flags: CGEventFlags = []
    var events: [CGEvent?] = []
    func modifier(_ key: Int) -> CGEvent? {
        let event = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(key), keyDown: true)
        event?.type = .flagsChanged
        event?.flags = flags
        return event
    }
    for (key, flag) in mods { flags.insert(flag); events.append(modifier(key)) }
    for down in [true, false] {
        let event = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_F19), keyDown: down)
        event?.flags = flags.union(.maskSecondaryFn)
        events.append(event)
    }
    for (key, flag) in mods.reversed() { flags.remove(flag); events.append(modifier(key)) }
    guard events.allSatisfy({ $0 != nil }) else { NSLog("단축키 이벤트 생성 실패"); return }
    events.forEach { $0!.post(tap: .cghidEventTap) }
}

/// 키 하나(英数·かな)를 눌렀다 뗀다. 보조 키 없이 보낸다.
func pressKey(_ key: Int) {
    let source = CGEventSource(stateID: .privateState)
    for down in [true, false] {
        guard let event = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(key), keyDown: down)
        else { NSLog("키 이벤트 생성 실패: \(key)"); return }
        event.flags = []
        event.post(tap: .cghidEventTap)
    }
}

func switchInputSource() {
    if CGPreflightPostEventAccess() { pressSwitchHotkey() } else { toggleInputSource() }
}

/// Control+클릭·스크롤은 단독 탭이 아니다.
func usedMouse(within seconds: Double) -> Bool {
    [CGEventType.leftMouseDown, .rightMouseDown, .scrollWheel].contains {
        CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: $0) <= seconds
    }
}

func listenGranted() -> Bool { IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) == kIOHIDAccessTypeGranted }

/// 권한은 새 프로세스에서만 확실히 반영되므로, 잠시 뒤 자신을 다시 띄우고 종료한다.
func relaunch() {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/bin/sh")
    process.arguments = ["-c", "sleep 1; /usr/bin/open \"$0\"", Bundle.main.bundlePath]
    try? process.run()
    NSApp.terminate(nil)
}

func selfTest() {
    func tapped(_ events: [(UInt32, Bool, Double)], limit: Double = 0.3) -> [UInt32] {
        var d = TapDetector()
        return events.compactMap { d.handle(usage: $0.0, pressed: $0.1, at: $0.2, limit: limit)?.key }
    }
    func taps(_ events: [(UInt32, Bool, Double)], limit: Double = 0.3) -> Int { tapped(events, limit: limit).count }
    let c: UInt32 = 0x06
    precondition(taps([(leftControl, true, 0), (leftControl, false, 0.1)]) == 1, "단독 탭")
    precondition(taps([(leftControl, true, 0), (leftControl, false, 0.5)]) == 0, "길게 누름")
    precondition(taps([(leftControl, true, 0), (leftControl, false, 0.35)], limit: 0.4) == 1, "탭 시간 0.4초")
    precondition(taps([(leftControl, true, 0), (leftControl, false, 0.25)], limit: 0.2) == 0, "탭 시간 0.2초")
    precondition(taps([(leftControl, true, 0), (c, true, 0.05), (c, false, 0.1), (leftControl, false, 0.15)]) == 0, "Ctrl+C")
    precondition(taps([(leftControl, true, 0), (c, true, 0.05), (leftControl, false, 0.1), (c, false, 0.15)]) == 0, "Control 먼저 뗌")
    precondition(taps([(leftControl, false, 0.1)]) == 0, "떼기만 들어옴")
    precondition(taps([(leftControl, true, 0), (leftControl, false, 0.1), (leftControl, true, 0.2), (leftControl, false, 0.3)]) == 2, "연속 탭")
    precondition(tapped([(leftCommand, true, 0), (leftCommand, false, 0.1)]) == [leftCommand], "왼쪽 ◇ 탭")
    precondition(tapped([(rightCommand, true, 0), (rightCommand, false, 0.1)]) == [rightCommand], "오른쪽 ◇ 탭")
    precondition(taps([(leftCommand, true, 0), (c, true, 0.05), (c, false, 0.1), (leftCommand, false, 0.15)]) == 0, "⌘C")
    precondition(taps([(leftControl, true, 0), (leftCommand, true, 0.05), (leftCommand, false, 0.1), (leftControl, false, 0.15)]) == 0, "⌃⌘ 함께")
    precondition(taps([(leftControl, true, 0), (leftCommand, true, 0.05), (leftCommand, false, 0.1),
                       (leftCommand, true, 0.12), (leftCommand, false, 0.14), (leftControl, false, 0.2)]) == 0, "⌃ 누른 채 ⌘ 두 번")
    for (key, texts) in strings { precondition(texts.count == languages.count && !texts.contains(""), "번역 빠짐: \(key)") }
    print("selftest OK")
}

final class MenuBar: NSObject, NSMenuDelegate {
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)

    override init() {
        super.init()
        // 이름을 고정해 두면 메뉴 막대 정리 앱이 재시작·업데이트 뒤에도 같은 아이콘으로 알아본다.
        item.autosaveName = "HHKBTapSwitch"
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        // 아이콘은 고정한다. 한/A 처럼 바뀌는 제목은 Thaw 같은 메뉴 막대 정리 앱이 "제목이 자주 바뀌는 아이콘"으로
        // 분류해 숨겨 버렸다. 현재 입력 상태는 시스템 입력 메뉴가 보여 준다.
        let image = NSImage(systemSymbolName: "keyboard", accessibilityDescription: "HHKBTapSwitch")
        image?.isTemplate = true
        item.button?.image = image
        refreshIcon()
    }

    func refreshIcon() { item.button?.appearsDisabled = !defaults.bool(forKey: "enabled") }

    /// 메뉴를 열 때마다 연결·권한 상태를 새로 읽는다.
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        add(menu, t("enabled"), #selector(toggleEnabled)).state = defaults.bool(forKey: "enabled") ? .on : .off
        menu.addItem(.separator())
        add(menu, t("keyboard", t(connectedInterfaces > 0 ? "connected" : "disconnected")), nil)
        let listen = listenGranted(), post = CGPreflightPostEventAccess()
        add(menu, t("listenPermission", t(listen ? "granted" : "required")), listen ? nil : #selector(openListenSettings))
        add(menu, t("postPermission", t(post ? "granted" : "required")), post ? nil : #selector(openSecuritySettings))
        if !listen || !post { add(menu, t("restart"), #selector(restart)) }
        menu.addItem(.separator())
        let limits = NSMenu()
        for limit in tapLimits {
            let option = add(limits, t("seconds", limit), #selector(setTapLimit(_:)))
            option.representedObject = limit
            option.state = defaults.double(forKey: "tapLimit") == limit ? .on : .off
        }
        add(menu, t("tapLimit"), nil).submenu = limits
        let modes = NSMenu()
        for (mode, title) in [("toggle", t("modeToggle")), ("eisuKana", t("modeEisuKana"))] {
            let option = add(modes, title, #selector(setMode(_:)))
            option.representedObject = mode
            option.state = defaults.string(forKey: "mode") == mode ? .on : .off
        }
        add(menu, t("mode"), nil).submenu = modes
        add(menu, t("login"), #selector(toggleLoginItem)).state = SMAppService.mainApp.status == .enabled ? .on : .off
        add(menu, t("log"), #selector(openLog))
        menu.addItem(.separator())
        add(menu, t("quit"), #selector(quit))
    }

    @discardableResult
    func add(_ menu: NSMenu, _ title: String, _ action: Selector?) -> NSMenuItem {
        let menuItem = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
        menuItem.target = self
        return menuItem
    }

    @objc func toggleEnabled() {
        defaults.set(!defaults.bool(forKey: "enabled"), forKey: "enabled")
        refreshIcon()
    }

    @objc func setMode(_ sender: NSMenuItem) { defaults.set(sender.representedObject as? String, forKey: "mode") }

    @objc func setTapLimit(_ sender: NSMenuItem) { defaults.set(sender.representedObject as? Double, forKey: "tapLimit") }

    @objc func toggleLoginItem() {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled { try service.unregister() } else { try service.register() }
        } catch { NSLog("로그인 항목 변경 실패: \(error)") }
        if service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
    }

    @objc func openListenSettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent")!)
    }

    @objc func openSecuritySettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security")!)
    }

    @objc func restart() { relaunch() }
    @objc func openLog() { NSWorkspace.shared.open(URL(fileURLWithPath: logPath)) }
    @objc func quit() { NSApp.terminate(nil) }
}

if CommandLine.arguments.contains("--selftest") { selfTest(); exit(0) }
let testArgs = ["--toggle", "--hotkey", "--eisu", "--kana"]
if let arg = CommandLine.arguments.first(where: testArgs.contains) {
    let before = currentID()
    switch arg {
    case "--hotkey": pressSwitchHotkey()
    case "--eisu": pressKey(kVK_JIS_Eisu)
    case "--kana": pressKey(kVK_JIS_Kana)
    default: toggleInputSource()
    }
    RunLoop.main.run(until: Date() + 0.3)
    print(before, "->", currentID())
    exit(0)
}
if CommandLine.arguments.contains("--unregister") { try? SMAppService.mainApp.unregister(); exit(0) }

// 한 번에 하나만 실행한다(로그인 항목과 직접 실행이 겹칠 때).
if let id = Bundle.main.bundleIdentifier, NSRunningApplication.runningApplications(withBundleIdentifier: id).count > 1 {
    exit(0)
}

freopen(logPath, "a", stderr)

// 메뉴 막대 앱은 쉬는 동안 macOS 가 우선순위를 낮춰 첫 전환이 늦어진다. 시스템 잠자기는 막지 않는다.
let activity = ProcessInfo.processInfo.beginActivity(
    options: [.userInitiatedAllowingIdleSystemSleep, .latencyCritical], reason: "키 탭에 바로 반응")

var detector = TapDetector()
var connectedInterfaces = 0
var timebase = mach_timebase_info_data_t()
mach_timebase_info(&timebase)
let secondsPerTick = Double(timebase.numer) / Double(timebase.denom) / 1e9

let listenAtStart = listenGranted()
if !listenAtStart {
    NSLog("입력 모니터링 권한 대기 중")
    _ = IOHIDRequestAccess(kIOHIDRequestTypeListenEvent)
}
if !CGPreflightPostEventAccess() {
    NSLog("키 보내기 권한 없음 → 기존 방식으로 전환")
    _ = CGRequestPostEventAccess()
}
let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
IOHIDManagerSetDeviceMatching(manager, [
    kIOHIDVendorIDKey: vendorPFU,
    kIOHIDDeviceUsagePageKey: kHIDPage_GenericDesktop,
    kIOHIDDeviceUsageKey: kHIDUsage_GD_Keyboard,
] as CFDictionary)
IOHIDManagerRegisterDeviceMatchingCallback(manager, { _, _, _, _ in
    connectedInterfaces += 1
    NSLog("해피해킹 연결됨")
}, nil)
IOHIDManagerRegisterDeviceRemovalCallback(manager, { _, _, _, _ in
    connectedInterfaces = max(0, connectedInterfaces - 1)
    NSLog("해피해킹 연결 끊김")
}, nil)
IOHIDManagerRegisterInputValueCallback(manager, { _, _, _, value in
    let element = IOHIDValueGetElement(value)
    let usage = IOHIDElementGetUsage(element)
    guard IOHIDElementGetUsagePage(element) == UInt32(kHIDPage_KeyboardOrKeypad),
          (0x04...0xE7).contains(usage) else { return }
    let time = Double(IOHIDValueGetTimeStamp(value)) * secondsPerTick
    let pressed = IOHIDValueGetIntegerValue(value) != 0
    guard let tap = detector.handle(usage: usage, pressed: pressed, at: time, limit: defaults.double(forKey: "tapLimit")),
          defaults.bool(forKey: "enabled"), !usedMouse(within: tap.held) else { return }
    switch (defaults.string(forKey: "mode"), tap.key) {
    case ("eisuKana", leftCommand): pressKey(kVK_JIS_Eisu)
    case ("eisuKana", rightCommand): pressKey(kVK_JIS_Kana)
    case ("toggle", leftControl): switchInputSource()
    default: break
    }
}, nil)
IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
if listenAtStart {
    let opened = IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))
    if opened != kIOReturnSuccess { NSLog("키보드 열기 실패: \(opened)") }
}

NSLog("시작")
// 메뉴 막대 아이콘은 앱 시작이 끝난 뒤에 만들어야 메뉴 막대에 자리를 잡는다.
final class AppDelegate: NSObject, NSApplicationDelegate {
    var menuBar: MenuBar?
    func applicationDidFinishLaunching(_ notification: Notification) {
        menuBar = MenuBar()
    }
}
let delegate = AppDelegate()
NSApplication.shared.delegate = delegate
NSApplication.shared.setActivationPolicy(.accessory)
NSApplication.shared.run()

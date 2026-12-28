// 해피해킹의 왼쪽 Control 을 단독으로 짧게 누르면 한/영을 전환한다.
// 키 이벤트를 듣기만 하고 바꾸거나 저장·전송하지 않는다 → 입력 모니터링 권한 필요.
// 전환은 시스템 단축키 "이전 입력 소스 선택"(⌃⌥⌘F19)을 대신 눌러서 한다 → 키 보내기 권한
// (시스템 및 앱 보호 기능 오버라이드) 필요. TISSelectInputSource 는 메뉴 막대만 바뀌고
// 앞의 앱·웹페이지에 반영 안 되는 경우가 있어서다. 권한이 없으면 그 방식으로 대신 전환한다.
import AppKit
import Carbon
import IOKit.hid

let vendorPFU = 0x04FE  // 해피해킹 제조사 ID (블루투스·USB 공통)
let leftControl: UInt32 = 0xE0
let tapLimit = 0.3  // 초

struct TapDetector {
    var downAt: Double?

    /// 단독 탭이 완성된 순간에만 누르고 있던 시간을 돌려준다.
    mutating func handle(usage: UInt32, pressed: Bool, at time: Double) -> Double? {
        guard usage == leftControl else { downAt = nil; return nil }
        if pressed { downAt = time; return nil }
        defer { downAt = nil }
        guard let start = downAt, time - start < tapLimit else { return nil }
        return time - start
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

func switchInputSource() {
    if CGPreflightPostEventAccess() { pressSwitchHotkey() } else { toggleInputSource() }
}

/// Control+클릭·스크롤은 단독 탭이 아니다.
func usedMouse(within seconds: Double) -> Bool {
    [CGEventType.leftMouseDown, .rightMouseDown, .scrollWheel].contains {
        CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: $0) <= seconds
    }
}

func selfTest() {
    func taps(_ events: [(UInt32, Bool, Double)]) -> Int {
        var d = TapDetector()
        return events.filter { d.handle(usage: $0.0, pressed: $0.1, at: $0.2) != nil }.count
    }
    let c: UInt32 = 0x06
    precondition(taps([(leftControl, true, 0), (leftControl, false, 0.1)]) == 1, "단독 탭")
    precondition(taps([(leftControl, true, 0), (leftControl, false, 0.5)]) == 0, "길게 누름")
    precondition(taps([(leftControl, true, 0), (c, true, 0.05), (c, false, 0.1), (leftControl, false, 0.15)]) == 0, "Ctrl+C")
    precondition(taps([(leftControl, true, 0), (c, true, 0.05), (leftControl, false, 0.1), (c, false, 0.15)]) == 0, "Control 먼저 뗌")
    precondition(taps([(leftControl, false, 0.1)]) == 0, "떼기만 들어옴")
    precondition(taps([(leftControl, true, 0), (leftControl, false, 0.1), (leftControl, true, 0.2), (leftControl, false, 0.3)]) == 2, "연속 탭")
    print("selftest OK")
}

if CommandLine.arguments.contains("--selftest") { selfTest(); exit(0) }
if CommandLine.arguments.contains("--toggle") || CommandLine.arguments.contains("--hotkey") {
    let before = currentID()
    if CommandLine.arguments.contains("--hotkey") { pressSwitchHotkey() } else { toggleInputSource() }
    RunLoop.main.run(until: Date() + 0.3)
    print(before, "->", currentID())
    exit(0)
}

// 권한은 새 프로세스에서만 확실히 반영되므로, 없으면 종료하고 launchd 가 다시 띄우게 한다.
if IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) != kIOHIDAccessTypeGranted {
    NSLog("입력 모니터링 권한 대기 중")
    _ = IOHIDRequestAccess(kIOHIDRequestTypeListenEvent)
    sleep(10)
    exit(1)
}

var detector = TapDetector()
var timebase = mach_timebase_info_data_t()
mach_timebase_info(&timebase)
let secondsPerTick = Double(timebase.numer) / Double(timebase.denom) / 1e9

let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
IOHIDManagerSetDeviceMatching(manager, [
    kIOHIDVendorIDKey: vendorPFU,
    kIOHIDDeviceUsagePageKey: kHIDPage_GenericDesktop,
    kIOHIDDeviceUsageKey: kHIDUsage_GD_Keyboard,
] as CFDictionary)
IOHIDManagerRegisterDeviceMatchingCallback(manager, { _, _, _, _ in NSLog("해피해킹 연결됨") }, nil)
IOHIDManagerRegisterInputValueCallback(manager, { _, _, _, value in
    let element = IOHIDValueGetElement(value)
    let usage = IOHIDElementGetUsage(element)
    guard IOHIDElementGetUsagePage(element) == UInt32(kHIDPage_KeyboardOrKeypad),
          (0x04...0xE7).contains(usage) else { return }
    let time = Double(IOHIDValueGetTimeStamp(value)) * secondsPerTick
    if let held = detector.handle(usage: usage, pressed: IOHIDValueGetIntegerValue(value) != 0, at: time),
       !usedMouse(within: held) {
        switchInputSource()
    }
}, nil)
IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
let opened = IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))
guard opened == kIOReturnSuccess else { NSLog("키보드 열기 실패: \(opened)"); sleep(10); exit(1) }

// 키 보내기 권한은 없어도 동작은 한다(기존 방식). 설정 목록에 앱이 뜨도록 한 번 요청만 한다.
if !CGPreflightPostEventAccess() {
    NSLog("키 보내기 권한 없음 → 기존 방식으로 전환")
    _ = CGRequestPostEventAccess()
}
NSLog("시작")
NSApplication.shared.setActivationPolicy(.prohibited)
NSApplication.shared.run()

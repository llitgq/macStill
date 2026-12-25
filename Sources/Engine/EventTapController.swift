// Engine 事件 tap 生命周期:预检/引导双授权→挂 tap→心跳自愈;锁定中吞物理/放行魔数(M2)
import CoreGraphics
import ApplicationServices
import Foundation

final class EventTapController {
    /// 与 icloud-macctl act.py 约定的魔数(mactl),勿改
    static let magic: Int64 = 0x6D_61_63_74_6C

    static let shared = EventTapController()
    private init() {}

    private var tap: CFMachPort?
    private var heartbeat: Timer?
    private static var mouseCount = 0
    private static var lastReport = Date()
    private static var swallowCount = 0
    private static var lastSwallow = Date()
    private static var systemDisabled = false   // tapDisabled 回调置位,心跳据此重挂

    func start() {
        refreshGrants()
        if StatusStore.shared.listenGranted && StatusStore.shared.axGranted {
            mount()
        } else {
            requestGrants()
            Log.info("授权等待中: listen=\(StatusStore.shared.listenGranted) ax=\(StatusStore.shared.axGranted);每 2 秒轮询")
        }
        startHeartbeat()
    }

    private func refreshGrants() {
        StatusStore.shared.listenGranted = CGPreflightListenEventAccess()
        StatusStore.shared.axGranted = AXIsProcessTrusted()
    }

    private func requestGrants() {
        if !CGPreflightListenEventAccess() { CGRequestListenEventAccess() }
        if !AXIsProcessTrusted() {
            let opts = [kAXTrustedCheckOptionPrompt.takeRetainedValue(): true] as CFDictionary
            _ = AXIsProcessTrustedWithOptions(opts)
        }
    }

    func mount() {
        let types: [CGEventType] = [.keyDown, .keyUp, .flagsChanged, .mouseMoved,
            .leftMouseDown, .leftMouseUp, .leftMouseDragged,
            .rightMouseDown, .rightMouseUp, .rightMouseDragged,
            .otherMouseDown, .otherMouseUp, .otherMouseDragged,
            .scrollWheel]
        var mask: CGEventMask = 0
        for t in types { mask |= (CGEventMask(1) << t.rawValue) }

        guard let t = CGEvent.tapCreate(tap: .cghidEventTap, place: .headInsertEventTap,
            options: .defaultTap, eventsOfInterest: mask,
            callback: { _, type, event, _ in
                guard EventTapController.observe(type: type, event: event) else { return nil }  // false=吞
                return Unmanaged<CGEvent>.passUnretained(event)
            }, userInfo: nil) else {
            Log.error("tap 挂载失败(listen=\(StatusStore.shared.listenGranted) ax=\(StatusStore.shared.axGranted))")
            return
        }
        tap = t
        let src = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, t, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), src, .commonModes)
        CGEvent.tapEnable(tap: t, enable: true)
        EventTapController.systemDisabled = false
        StatusStore.shared.tapMounted = true
        Log.info("tap mounted(动态:未锁只记录;锁定中吞物理/放行魔数)")
    }

    /// 自检:模拟系统禁用 tap,验证心跳自愈链路(M2-2);真实 DisabledByTimeout 由系统触发走同一条恢复路
    func simulateDisable() {
        guard tap != nil else {
            StatusStore.shared.tapMounted = false
            Log.error("自检失败:tap 未挂载(无授权?)")
            return
        }
        StatusStore.shared.tapMounted = false
        EventTapController.systemDisabled = true
        CGEvent.tapEnable(tap: tap!, enable: false)
        Log.error("自检:tap 已模拟禁用,等心跳重挂")
    }

    /// 回调:false=吞。锁定中:物理(src=HID)一律吞;无魔数合成事件按严格模式吞;fn×3 逃生 M2-2 接入吞前判定
    private static func observe(type: CGEventType, event: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            systemDisabled = true
            Log.error("tap 被系统禁用 type=\(type.rawValue);心跳将重挂")
            return true   // tap 控制事件,不拦
        }
        let s = StatusStore.shared
        let marked = event.getIntegerValueField(.eventSourceUserData) == EventTapController.magic
        let src = event.getIntegerValueField(.eventSourceStateID)

        if s.locked {
            if src == 1 || (!marked && s.strictMode) {   // HID 物理源=1;严格模式吞无标记合成
                swallowCount += 1
                let now = Date()
                if now.timeIntervalSince(lastSwallow) >= 2 {
                    Log.info("锁定中已吞 \(swallowCount) 条/2s")
                    swallowCount = 0
                    lastSwallow = now
                }
                return false
            }
        }

        if type == .keyDown {
            Log.info("keyDown src=\(src) magic=\(marked)")
            return true
        }
        mouseCount += 1
        let now = Date()
        if now.timeIntervalSince(lastReport) >= 2 {
            Log.info("鼠标/滚轮事件 \(mouseCount) 条/2s")
            mouseCount = 0
            lastReport = now
        }
        return true
    }

    private func startHeartbeat() {
        heartbeat = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.refreshGrants()
            let s = StatusStore.shared
            if s.listenGranted && s.axGranted {
                if self.tap == nil { self.mount() }
                if EventTapController.systemDisabled, let t = self.tap {
                    CGEvent.tapEnable(tap: t, enable: true)
                    EventTapController.systemDisabled = false
                    StatusStore.shared.tapMounted = true
                    Log.info("心跳:tap 已重新启用")
                }
            }
        }
    }
}

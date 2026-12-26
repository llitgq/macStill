// Engine 事件 tap 生命周期:双授权→挂 tap(后台线程)→心跳自愈;锁定中吞物理+光标锚点回拉/隐藏+连击逃生/放行魔数
import CoreGraphics
import ApplicationServices
import Foundation
import Darwin

final class EventTapController {
    /// 与 icloud-macctl act.py 约定的魔数(mactl),勿改
    static let magic: Int64 = 0x6D_61_63_74_6C

    static let shared = EventTapController()
    private init() {}

    private var tap: CFMachPort?
    private var heartbeat: Timer?
    private static var mouseCount = 0
    private static var lastReport = Date()
    private static var swallowBuckets: [String: Int] = [:]
    private static var lastSwallow = Date()
    private static var lockPoint: CGPoint?   // 锁定瞬间光标锚点:mouseMoved/拖拽回拉钉死(吞事件拦不住 WS 直驱位移)
    private static var cursorHidden = false  // 锁定中隐藏光标:回拉竞速差那一下残动不可见
    private static var systemDisabled = false   // tapDisabled 回调置位,心跳据此重挂

    private static let pointLock = NSLock()

    /// 锁定时记录光标锚点并隐藏光标(LockEngine.lock 调用),解锁即恢复
    func captureLockPoint() {
        let b = CGDisplayBounds(CGMainDisplayID())
        let p = CGEvent(source: nil)?.location ?? CGPoint(x: b.midX, y: b.midY)
        Self.pointLock.lock()
        Self.lockPoint = p
        if !Self.cursorHidden { _ = CGDisplayHideCursor(CGMainDisplayID()); Self.cursorHidden = true }
        Self.pointLock.unlock()
        Log.info("光标锚点已记录: \(p.x), \(p.y);光标已隐藏")
    }
    func clearLockPoint() {
        Self.pointLock.lock()
        Self.lockPoint = nil
        if Self.cursorHidden { _ = CGDisplayShowCursor(CGMainDisplayID()); Self.cursorHidden = false }
        Self.pointLock.unlock()
    }

    /// 吞事件分类计数;mouse=移动+拖拽(回拉目标类)
    private static func bucket(_ t: CGEventType) -> String {
        switch t {
        case .keyDown, .keyUp, .flagsChanged: return "key"
        case .mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged: return "mouse"
        case .leftMouseDown, .leftMouseUp, .rightMouseDown, .rightMouseUp,
             .otherMouseDown, .otherMouseUp: return "click"
        case .scrollWheel: return "scroll"
        default: return "other"
        }
    }

    func start() {
        KeyChar.primeMainThreadCache()   // 主线程预热布局缓存+装输入源变更监听(2026-12-26 闪退修复:tap 线程禁碰 TIS)
        refreshGrants()
        if StatusStore.shared.listenGranted && StatusStore.shared.axGranted {
            mount()
        } else {
            requestGrants()
            Log.info("授权等待中: listen=\(StatusStore.shared.listenGranted) ax=\(StatusStore.shared.axGranted);每 2 秒轮询")
        }
        startHeartbeat()
    }

    /// 刷新双授权状态灯(心跳调用;权限引导页复检也调)
    func refreshGrants() {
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
        guard tap == nil else { return }   // 幂等:心跳仅在 tap 未挂时补挂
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
        let worker = Thread {   // tap 独立后台 RunLoop:鼠标洪峰不再挤主线程(卡顿根因)
            CFRunLoopAddSource(CFRunLoopGetCurrent(), src, .defaultMode)
            CFRunLoopRun()   // 常驻服务 tap,进程存活期间不返回
        }
        worker.name = "macStill-tap"
        worker.start()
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

    /// 回调:false=吞。锁定中:物理(src=HID)吞前先喂解锁词/fn×3;无魔数合成按严格模式吞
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
            let physical = (src == 1)
            if physical || (!marked && s.strictMode) {
                if physical, type == .keyDown,
                   let reason = UnlockMatcher.shared.feed(keyCode: event.getIntegerValueField(.keyboardEventKeycode)) {
                    _ = LockEngine.shared.unlock(reason: "键入\(reason)")   // 命中解锁词/单次密码/常驻密码任一即解锁(本事件仍吞)
                }
                if physical, type == .flagsChanged,
                   EscapeMatcher.shared.recordKey(keyCode: Int(event.getIntegerValueField(.keyboardEventKeycode))) {
                    _ = LockEngine.shared.unlock(reason: "连击逃生(键×3)")
                }
                if physical, type == .leftMouseDown || type == .rightMouseDown,
                   EscapeMatcher.shared.recordClick(button: type == .leftMouseDown ? "left" : "right") {
                    _ = LockEngine.shared.unlock(reason: "连击逃生(鼠标×3)")
                }
                let bk = bucket(type)
                if physical, bk == "mouse", let p = pointLock.withLock({ lockPoint }) {
                    _ = CGWarpMouseCursorPosition(p)   // 回拉锚点;解锁后 lockPoint=nil 自动停
                }
                swallowBuckets[bk, default: 0] += 1
                let now = Date()
                if now.timeIntervalSince(lastSwallow) >= 2 {
                    let b = swallowBuckets
                    Log.info("锁定中已吞 key=\(b["key"] ?? 0) mouse=\(b["mouse"] ?? 0) click=\(b["click"] ?? 0) scroll=\(b["scroll"] ?? 0)/2s")
                    swallowBuckets.removeAll()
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

    /// 系统级 Secure Input 探测(HIServices 符号 Swift 模块不可见,经 dlsym 直取)
    private static func secureInputEnabled() -> Bool {
        typealias Fn = @convention(c) () -> UInt8
        let paths = [
            "/System/Library/Frameworks/ApplicationServices.framework/ApplicationServices",
            "/System/Library/Frameworks/ApplicationServices.framework/Versions/A/Frameworks/HIServices.framework/HIServices",
        ]
        for p in paths {
            guard let h = dlopen(p, RTLD_NOW), let sym = dlsym(h, "IsSecureEventInputEnabled") else { continue }
            return unsafeBitCast(sym, to: Fn.self)() != 0
        }
        return false
    }

    private func startHeartbeat() {
        heartbeat = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.refreshGrants()
            let s = StatusStore.shared
            s.secureInput = Self.secureInputEnabled()
            if !s.locked, Self.cursorHidden {   // 兜底:任何解锁路径漏恢复,心跳补显示
                _ = CGDisplayShowCursor(CGMainDisplayID())
                Self.cursorHidden = false
            }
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

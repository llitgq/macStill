// Engine 事件 tap 生命周期:预检/引导双授权→挂 tap→心跳自愈;M1 为观察模式(只记录不拦截)
import CoreGraphics
import ApplicationServices
import Foundation

final class EventTapController {
    /// 与 icloud-macctl act.py 约定的魔数(mactl),勿改
    static let magic: Int64 = 0x6D_61_63_74_6C

    private var tap: CFMachPort?
    private var heartbeat: Timer?
    private static var mouseCount = 0
    private static var lastReport = Date()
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
                EventTapController.observe(type: type, event: event)
                return Unmanaged<CGEvent>.passUnretained(event)   // M1 观察模式:放行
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
        Log.info("tap mounted(观察模式:只记录不拦截)")
    }

    /// 回调只做轻量记录:键入逐条记,鼠标/滚轮 2 秒汇总一条
    private static func observe(type: CGEventType, event: CGEvent) {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            systemDisabled = true
            Log.error("tap 被系统禁用 type=\(type.rawValue);心跳将重挂")
            return
        }
        let userData = event.getIntegerValueField(.eventSourceUserData)
        let marked = userData == EventTapController.magic
        if type == .keyDown {
            let src = event.getIntegerValueField(.eventSourceStateID)
            Log.info("keyDown src=\(src) magic=\(marked)")
            return
        }
        mouseCount += 1
        let now = Date()
        if now.timeIntervalSince(lastReport) >= 2 {
            Log.info("鼠标/滚轮事件 \(mouseCount) 条/2s(全部放行)")
            mouseCount = 0
            lastReport = now
        }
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
                    Log.info("心跳:tap 已重新启用")
                }
            }
        }
    }
}

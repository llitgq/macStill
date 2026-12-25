// 入口:LSUIElement 常驻菜单栏进程(Info.plist 已声明,无 Dock 图标)
import AppKit

let delegate = AppDelegate()
NSApplication.shared.delegate = delegate
NSApplication.shared.run()

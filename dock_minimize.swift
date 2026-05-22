import Cocoa
import ApplicationServices

// Глобальные переменные
var eventTapGlobal: CFMachPort? = nil
var shouldBlockNextMouseUp = false

// Функция получения точных координат панели Dock через Accessibility API
func getDockFrame() -> CGRect? {
    let apps = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock")
    guard let dockApp = apps.first else { return nil }
    
    let dockElement = AXUIElementCreateApplication(dockApp.processIdentifier)
    
    var childrenValue: AnyObject?
    if AXUIElementCopyAttributeValue(dockElement, kAXChildrenAttribute as CFString, &childrenValue) == .success,
       let children = childrenValue as? [AXUIElement] {
        for child in children {
            var roleValue: AnyObject?
            AXUIElementCopyAttributeValue(child, kAXRoleAttribute as CFString, &roleValue)
            if let role = roleValue as? String, (role == "AXToolbar" || role == "AXMenuBar" || role == "AXDock") {
                var posValue: AnyObject?
                AXUIElementCopyAttributeValue(child, kAXPositionAttribute as CFString, &posValue)
                var sizeValue: AnyObject?
                AXUIElementCopyAttributeValue(child, kAXSizeAttribute as CFString, &sizeValue)
                
                var position: CGPoint = .zero
                if let posVal = posValue {
                    AXValueGetValue(posVal as! AXValue, .cgPoint, &position)
                }
                var size: CGSize = .zero
                if let sizeVal = sizeValue {
                    AXValueGetValue(sizeVal as! AXValue, .cgSize, &size)
                }
                return CGRect(origin: position, size: size)
            }
        }
    }
    return nil
}

// Быстрая проверка, попадает ли клик мыши в область Dock
func isPointInDock(at point: CGPoint) -> Bool {
    if let dockFrame = getDockFrame() {
        return dockFrame.contains(point)
    }
    
    // Резервный вариант на случай, если Accessibility API временно недоступен
    guard let screen = NSScreen.screens.first else { return false }
    let frame = screen.frame
    let visibleFrame = screen.visibleFrame
    
    if visibleFrame.origin.y > frame.origin.y {
        let dockHeight = visibleFrame.origin.y - frame.origin.y
        return point.y >= (frame.height - dockHeight)
    }
    if visibleFrame.origin.x > frame.origin.x {
        let dockWidth = visibleFrame.origin.x - frame.origin.x
        return point.x <= dockWidth
    }
    if visibleFrame.width < frame.width {
        let dockWidth = frame.width - visibleFrame.width
        return point.x >= (frame.width - dockWidth)
    }
    
    return false
}

// Поиск иконки в Dock по координатам клика
func getClickedDockItem(at point: CGPoint) -> String? {
    let apps = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock")
    guard let dockApp = apps.first else { return nil }
    
    let dockElement = AXUIElementCreateApplication(dockApp.processIdentifier)
    var clickedItemTitle: String? = nil
    
    func checkElement(element: AXUIElement) -> Bool {
        var roleValue: AnyObject?
        AXUIElementCopyAttributeValue(element, kAXRoleAttribute as CFString, &roleValue)
        
        if let role = roleValue as? String, role == "AXDockItem" {
            var posValue: AnyObject?
            AXUIElementCopyAttributeValue(element, kAXPositionAttribute as CFString, &posValue)
            var sizeValue: AnyObject?
            AXUIElementCopyAttributeValue(element, kAXSizeAttribute as CFString, &sizeValue)
            
            var position: CGPoint = .zero
            if let posVal = posValue {
                AXValueGetValue(posVal as! AXValue, .cgPoint, &position)
            }
            var size: CGSize = .zero
            if let sizeVal = sizeValue {
                AXValueGetValue(sizeVal as! AXValue, .cgSize, &size)
            }
            
            let rect = CGRect(origin: position, size: size)
            if rect.contains(point) {
                var titleValue: AnyObject?
                AXUIElementCopyAttributeValue(element, kAXTitleAttribute as CFString, &titleValue)
                clickedItemTitle = titleValue as? String
                return true
            }
        }
        
        var childrenValue: AnyObject?
        if AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &childrenValue) == .success,
           let children = childrenValue as? [AXUIElement] {
            for child in children {
                if checkElement(element: child) {
                    return true
                }
            }
        }
        return false
    }
    
    _ = checkElement(element: dockElement)
    return clickedItemTitle
}

// Проверка наличия активных (несвернутых) окон у приложения
func hasActiveUnminimizedWindows(for app: NSRunningApplication) -> Bool {
    let appElement = AXUIElementCreateApplication(app.processIdentifier)
    
    var focusedWindowValue: AnyObject?
    if AXUIElementCopyAttributeValue(appElement, kAXFocusedWindowAttribute as CFString, &focusedWindowValue) == .success {
        let focusedWindow = focusedWindowValue as! AXUIElement
        var minimizedValue: AnyObject?
        if AXUIElementCopyAttributeValue(focusedWindow, kAXMinimizedAttribute as CFString, &minimizedValue) == .success {
            let isMinimized = (minimizedValue as? Bool) ?? false
            if !isMinimized {
                return true
            }
        }
    }
    
    var windowsValue: AnyObject?
    if AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &windowsValue) == .success,
       let windows = windowsValue as? [AXUIElement] {
        for window in windows {
            var minimizedValue: AnyObject?
            if AXUIElementCopyAttributeValue(window, kAXMinimizedAttribute as CFString, &minimizedValue) == .success {
                let isMinimized = (minimizedValue as? Bool) ?? false
                if !isMinimized {
                    return true
                }
            }
        }
    }
    return false
}

// Сворачивание активного окна приложения
func minimizeActiveWindowOfFrontmostApp() {
    guard let activeApp = NSWorkspace.shared.frontmostApplication else { return }
    
    if activeApp.bundleIdentifier == "com.apple.finder" {
        print("Skipping Finder window minimize.")
        fflush(stdout)
        return
    }
    
    let appElement = AXUIElementCreateApplication(activeApp.processIdentifier)
    
    var focusedWindowValue: AnyObject?
    if AXUIElementCopyAttributeValue(appElement, kAXFocusedWindowAttribute as CFString, &focusedWindowValue) == .success {
        let focusedWindow = focusedWindowValue as! AXUIElement
        AXUIElementSetAttributeValue(focusedWindow, kAXMinimizedAttribute as CFString, kCFBooleanTrue)
        print("Successfully minimized focused window of \(activeApp.localizedName ?? "app").")
        fflush(stdout)
    } else {
        var windowsValue: AnyObject?
        if AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &windowsValue) == .success,
           let windows = windowsValue as? [AXUIElement],
           let firstWindow = windows.first {
            AXUIElementSetAttributeValue(firstWindow, kAXMinimizedAttribute as CFString, kCFBooleanTrue)
            print("Successfully minimized first window of \(activeApp.localizedName ?? "app").")
            fflush(stdout)
        }
    }
}

// Коллбек Event Tap
func eventTapCallback(proxy: CGEventTapProxy, type: CGEventType, event: CGEvent, userInfo: UnsafeMutableRawPointer?) -> Unmanaged<CGEvent>? {
    // Восстановление Event Tap при отключении системой (защита от таймаутов)
    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
        if let tap = eventTapGlobal {
            CGEvent.tapEnable(tap: tap, enable: true)
            print("Event Tap re-enabled after timeout.")
            fflush(stdout)
        }
        return Unmanaged.passRetained(event)
    }
    
    if type == .leftMouseDown {
        let location = event.location
        
        // Быстрая проверка области Dock, чтобы не нагружать процессор
        guard isPointInDock(at: location) else {
            return Unmanaged.passRetained(event)
        }
        
        if let clickedAppName = getClickedDockItem(at: location) {
            if let activeApp = NSWorkspace.shared.frontmostApplication {
                let activeName = activeApp.localizedName ?? ""
                let activeProcName = activeApp.executableURL?.lastPathComponent ?? ""
                
                let clickedLower = clickedAppName.lowercased()
                let activeLower = activeName.lowercased()
                let activeProcLower = activeProcName.lowercased()
                
                if clickedLower == activeLower || 
                   activeLower.contains(clickedLower) || 
                   clickedLower.contains(activeLower) ||
                   clickedLower == activeProcLower {
                    
                    if hasActiveUnminimizedWindows(for: activeApp) {
                        print("Click detected on active app '\(activeName)' in Dock. Minimizing and blocking click.")
                        fflush(stdout)
                        
                        minimizeActiveWindowOfFrontmostApp()
                        shouldBlockNextMouseUp = true
                        return nil // Поглощаем leftMouseDown
                    }
                }
            }
        }
    } else if type == .leftMouseUp {
        if shouldBlockNextMouseUp {
            shouldBlockNextMouseUp = false
            print("Blocking leftMouseUp event to prevent double triggers.")
            fflush(stdout)
            return nil // Поглощаем leftMouseUp
        }
    }
    
    return Unmanaged.passRetained(event)
}

func main() {
    print("Starting DockMinimize helper...")
    fflush(stdout)
    
    let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true]
    let trusted = AXIsProcessTrustedWithOptions(options as CFDictionary)
    
    if !trusted {
        print("Accessibility permissions not granted. Please enable them in System Settings.")
        fflush(stdout)
        while !AXIsProcessTrusted() {
            sleep(2)
        }
        print("Accessibility permissions granted!")
        fflush(stdout)
    }
    
    let eventMask = (1 << CGEventType.leftMouseDown.rawValue) | (1 << CGEventType.leftMouseUp.rawValue)
    
    guard let eventTap = CGEvent.tapCreate(
        tap: .cgSessionEventTap,
        place: .headInsertEventTap,
        options: .defaultTap,
        eventsOfInterest: CGEventMask(eventMask),
        callback: eventTapCallback,
        userInfo: nil
    ) else {
        print("Failed to create event tap.")
        fflush(stdout)
        return
    }
    
    eventTapGlobal = eventTap
    
    let runLoopSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, eventTap, 0)
    CFRunLoopAddSource(CFRunLoopGetCurrent(), runLoopSource, .commonModes)
    CGEvent.tapEnable(tap: eventTap, enable: true)
    
    print("DockMinimize is running and listening to Dock clicks.")
    fflush(stdout)
    CFRunLoopRun()
}

main()

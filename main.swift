// Copyright (C) 2026 egepmr
// SPDX-License-Identifier: GPL-3.0-or-later
import Carbon.HIToolbox
import Cocoa
import CryptoKit
import ServiceManagement

typealias AX = AXUIElement
func read(_ element: AX, _ name: String) -> CFTypeRef? {
    var value: CFTypeRef?
    guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
    return value
}
func children(_ element: AX) -> [AX] { read(element,"AXChildren") as? [AX] ?? [] }
func unpack<T>(_ element: AX, _ name: String, _ type: AXValueType, _ result: inout T) -> Bool {
    guard let v = read(element,name), CFGetTypeID(v) == AXValueGetTypeID() else { return false }
    return withUnsafeMutablePointer(to: &result) { AXValueGetValue(v as! AXValue, type, $0) }
}
// Both the Mission Control "wid" attribute and this AX bridge are undocumented.
// Resolve it lazily so other macOS versions can still use title matching.
enum WindowIDs {
    static func parse(_ raw:Any?) -> CGWindowID? {
        let value:CGWindowID?
        if let n = raw as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID() {
            value = CGWindowID(exactly:n)
        } else if let s = raw as? String {
            value = CGWindowID(s)
        } else { return nil }
        guard let value, value != kCGNullWindowID else { return nil }
        return value
    }
    typealias GetWindow = @convention(c) (AXUIElement, UnsafeMutablePointer<CGWindowID>) -> AXError
    static let get: GetWindow? = {
        guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern:-2), "_AXUIElementGetWindow") else { return nil }
        return unsafeBitCast(symbol,to:GetWindow.self)
    }()
    static func id(_ ax:AX) -> CGWindowID? {
        var number: CGWindowID = 0
        guard let get, get(ax,&number) == .success, number != 0 else { return nil }
        return number
    }
}

struct Key: Hashable {
    let space: UInt64
    let bundle: String
    let title: String
    let windowID: CGWindowID?
    init?(_ id: String, _ title: String, windowID:CGWindowID? = nil) {
        guard let separator = id.range(of: ".space.", options: .backwards),
              let space = UInt64(id[separator.upperBound...]), separator.lowerBound != id.startIndex,
              windowID != kCGNullWindowID,
              windowID != nil || !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        self.windowID = windowID
        self.space = space
        bundle = String(id[..<separator.lowerBound])
        self.title = windowID == nil ? title : ""
    }
}
func unique(_ list: [(Key,CGRect)]) -> [Key:CGRect] {
    let ids = list.compactMap { $0.0.windowID }
    let counts = Dictionary(ids.map { ($0,1) },uniquingKeysWith:+)
    return Dictionary(grouping:list,by:{ $0.0 }).compactMapValues { rows in
        guard rows.count == 1 else { return nil }
        if let id = rows[0].0.windowID, counts[id] != 1 { return nil }
        return rows[0].1
    }
}
// Read the current Space on each display. Resolve private symbols at runtime
// so a missing symbol cannot prevent the app from launching.
enum Spaces {
    typealias Connection = @convention(c) () -> UInt32
    typealias CopyDisplays = @convention(c) (UInt32) -> Unmanaged<CFArray>?
    static let api: (Connection,CopyDisplays)? = {
        guard let handle = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY),
              let connection = dlsym(handle,"SLSMainConnectionID") ?? dlsym(handle,"CGSMainConnectionID"),
              let displays = dlsym(handle,"SLSCopyManagedDisplaySpaces") ?? dlsym(handle,"CGSCopyManagedDisplaySpaces") else { return nil }
        return (unsafeBitCast(connection,to:Connection.self),unsafeBitCast(displays,to:CopyDisplays.self))
    }()
    static func active() -> [UInt64:[CGRect]] {
        guard let (connect,copy) = api,
              let displays = copy(connect())?.takeRetainedValue() as? [[String:Any]] else { return [:] }
        let screens = NSScreen.screens
        var result = [UInt64:[CGRect]]()
        for display in displays {
            guard let current = display["Current Space"] as? [String:Any],
                  let id = (current["ManagedSpaceID"] ?? current["id64"]) as? NSNumber,
                  let name = display["Display Identifier"] as? String else { continue }
            if displays.count == 1 {
                result[id.uint64Value] = screens.map { $0.frame }
                continue
            }
            for screen in screens {
                guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber,
                      let uuid = CGDisplayCreateUUIDFromDisplayID(number.uint32Value)?.takeRetainedValue(),
                      (CFUUIDCreateString(nil,uuid) as String).caseInsensitiveCompare(name) == .orderedSame else { continue }
                result[id.uint64Value,default:[]].append(screen.frame)
            }
        }
        return result
    }
}
func visible(_ list:[(Key,CGRect)], on active:[UInt64:[CGRect]]) -> [Key:CGRect] {
    unique(list.filter { key,rect in
        let center = CGPoint(x:rect.midX,y:rect.midY)
        return active[key.space]?.contains(where: { $0.contains(center) }) == true
    })
}
func thumbnails() -> [Key:CGRect] {
    guard let manager = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.WindowManager").first,
          let top = NSScreen.screens.first?.frame.maxY else { return [:] }
    let root = AXUIElementCreateApplication(manager.processIdentifier)
    AXUIElementSetMessagingTimeout(root,0.12)
    var list = [(Key,CGRect)]()
    for display in children(root) where read(display,"AXIdentifier") as? String == "mc.display" {
        for item in children(display) {
            var p = CGPoint.zero, s = CGSize.zero
            guard read(item,"AXRole") as? String == "AXButton",
                  let id = read(item,"AXIdentifier") as? String else { continue }
            let raw = WindowIDs.get == nil ? nil : read(item,"wid")
            let number = WindowIDs.parse(raw)
            guard raw == nil || number != nil else { continue }
            let title = number == nil ? (read(item,"AXTitle") as? String ?? "") : ""
            guard let key = Key(id,title,windowID:number),
                  unpack(item,"AXPosition",.cgPoint,&p), unpack(item,"AXSize",.cgSize,&s),
                  s.width > 30, s.height > 30 else { continue }
            list.append((key,CGRect(x:p.x,y:top-p.y-s.height,width:s.width,height:s.height)))
        }
    }
    guard !list.isEmpty else { return [:] }
    return visible(list,on:Spaces.active())
}
// Only remove a known browser suffix at the boundary, never arbitrary page text.
enum BrowserTitle {
    static func names(for bundle:String) -> [String] {
        switch bundle {
        case "com.google.Chrome": return ["Google Chrome", "Chrome"]
        case "com.google.Chrome.beta": return ["Google Chrome Beta"]
        case "com.google.Chrome.dev": return ["Google Chrome Dev"]
        case "com.google.Chrome.canary": return ["Google Chrome Canary"]
        case "org.chromium.Chromium": return ["Chromium"]
        case "com.microsoft.edgemac": return ["Microsoft Edge"]
        case "com.brave.Browser": return ["Brave"]
        case "org.mozilla.firefox": return ["Mozilla Firefox"]
        default: return []
        }
    }

    static func matches(_ title:String, thumbnail:String, bundle:String) -> Bool {
        let names = names(for:bundle)
        guard !names.isEmpty else { return false }
        let separators = [" - ", " – ", " — "]
        for name in names {
            for separator in separators {
                let suffix = separator + name
                if title == thumbnail + suffix || thumbnail == title + suffix { return true }
            }
        }
        // Chrome may append a localized private/profile label after the brand.
        // Match the delimiters, not the language of the label.
        guard bundle == "com.google.Chrome" else { return false }
        for (opening,closing) in [(" (",")"), ("(",")"), ("（","）")] where title.hasSuffix(closing) {
            guard let start = title.range(of:opening,options:.backwards) else { continue }
            let annotation = title[start.upperBound..<title.index(before:title.endIndex)]
            guard !annotation.isEmpty, !annotation.contains(")"), !annotation.contains("）") else { continue }
            let base = String(title[..<start.lowerBound])
            let marker = String(title[start.lowerBound...])
            let endings = names.flatMap { name in separators.map { $0 + name } }
            if let ending = endings.first(where: { base.hasSuffix($0) }) {
                let page = String(base.dropLast(ending.count))
                if !page.isEmpty && (thumbnail == page || thumbnail == base || thumbnail == page + marker) { return true }
            }
            if base == "„" + thumbnail + "– „Google Chrome““" { return true }
        }
        return false
    }
}
func matchesTitle(_ title:String?, key:Key) -> Bool {
    guard let title, !title.isEmpty else { return false }
    return title == key.title || BrowserTitle.matches(title,thumbnail:key.title,bundle:key.bundle)
}

// An ID mismatch is a stale or unrelated window. Never retry by title.
func matchesWindow(_ key:Key, id:CGWindowID?, title:@autoclosure () -> String?) -> Bool {
    if let expected = key.windowID { return id == expected }
    return matchesTitle(title(),key:key)
}
// Recheck the window before acting. Never force quit.
func closeWindow(_ key: Key) -> Bool {
    let apps = NSRunningApplication.runningApplications(withBundleIdentifier:key.bundle)
    guard apps.count == 1, let app = apps.first else { return false }
    let root = AXUIElementCreateApplication(app.processIdentifier)
    AXUIElementSetMessagingTimeout(root,0.3)
    guard let windows = read(root,"AXWindows") as? [AX] else { return false }
    func matchesTarget(_ window:AX) -> Bool {
        let id = key.windowID == nil ? nil : WindowIDs.id(window)
        return matchesWindow(key,id:id,title:read(window,"AXTitle") as? String)
    }
    let matches = windows.filter(matchesTarget)
    guard matches.count == 1, let window = matches.first,
          read(window,"AXMinimized") as? Bool == false,
          let value = read(window,"AXCloseButton"), CFGetTypeID(value) == AXUIElementGetTypeID(),
          matchesTarget(window) else { return false }
    let button = value as! AX
    return read(button,"AXEnabled") as? Bool == true &&
           AXUIElementPerformAction(button,kAXPressAction as CFString) == .success
}

class Cross: NSButton {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
enum LoginAction {
    case enable, disable, settings
    init(_ state: SMAppService.Status) {
        switch state {
        case .enabled: self = .disable
        case .requiresApproval: self = .settings
        default: self = .enable
        }
    }
}

struct KeyLatch {
    var held = Set<UInt32>()
    mutating func accept(_ code:UInt32,down:Bool) -> Bool {
        if !down { held.remove(code); return false }
        return held.insert(code).inserted
    }
}
func hovered(_ frames:[Key:CGRect],_ point:CGPoint) -> Key? {
    let hits = frames.filter { $0.value.contains(point) }
    return hits.count == 1 ? hits.first?.key : nil
}

enum DisplayMode: String, CaseIterable {
    case always, hover, never
    func targets(_ frames:[Key:CGRect], at point:CGPoint) -> [Key:CGRect] {
        switch self {
        case .always: return frames
        case .never: return [:]
        case .hover:
            guard let key = hovered(frames,point), let rect = frames[key] else { return [:] }
            return [key:rect]
        }
    }
}

enum ButtonSize: String, CaseIterable {
    case small, medium, large
    var diameter:CGFloat {
        switch self { case .small: return 18; case .medium: return 24; case .large: return 32 }
    }
    func layout(_ rect:CGRect, finder:Bool) -> (CGFloat,Bool) {
        let side = min(diameter,rect.height-6,rect.width-6)
        return (side,!finder && rect.width >= 2*side+12)
    }
}

enum MouseAction: Equatable { case close, quit }
enum MouseResult: Equatable {
    case pass, consume, run(MouseAction,Key,CGRect)
}
struct MiddleClick {
    private var start: (Key, CGRect, CGPoint, MouseAction)?
    private var dragged = false

    mutating func process(button:Int, type:CGEventType, flags:CGEventFlags, at point:CGPoint,
                          frames:[Key:CGRect], close:Bool, quit:Bool) -> MouseResult {
        guard button == 2 else { return .pass }
        if type == .otherMouseDown {
            start = nil
            dragged = false
            let modifiers = flags.intersection([.maskCommand,.maskAlternate,.maskControl,.maskShift])
            guard let key = hovered(frames,point), let rect = frames[key] else { return .pass }
            let action: MouseAction
            if modifiers.isEmpty && close { action = .close }
            else if modifiers == .maskCommand && quit && key.bundle != "com.apple.finder" { action = .quit }
            else { return .pass }
            start = (key,rect,point,action)
            return .consume
        }
        guard let (key,rect,origin,action) = start else { return .pass }
        if hypot(origin.x-point.x,origin.y-point.y) > 5 { dragged = true }
        if type == .otherMouseDragged { return .consume }
        guard type == .otherMouseUp else { return .pass }
        start = nil
        guard !dragged, frames[key] == rect, hovered(frames,point) == key else { return .consume }
        return .run(action,key,rect)
    }
}
enum Language:String, CaseIterable {
    case en, de, tr
    static func resolve(_ choice:String?, system:String) -> Language {
        if let choice, let saved = Language(rawValue:choice) { return saved }
        let code = system.lowercased().prefix { $0 != "-" && $0 != "_" }
        return Language(rawValue:String(code)) ?? .en
    }
    var name:String {
        switch self { case .en: return "English"; case .de: return "Deutsch"; case .tr: return "Türkçe" }
    }
}

struct UpdateDownload {
    let url: URL
    let digest: String
    let size: Int

    func verify(_ data: Data) -> Bool {
        data.count == size && SHA256.hash(data:data).map { String(format:"%02x",$0) }.joined() == digest
    }

    func save() async throws -> URL {
        let config = URLSessionConfiguration.ephemeral
        config.httpShouldSetCookies = false
        config.urlCredentialStorage = nil
        config.timeoutIntervalForResource = 180
        let session = URLSession(configuration:config)
        defer { session.finishTasksAndInvalidate() }
        let (temp,response) = try await session.download(from:url)
        defer { try? FileManager.default.removeItem(at:temp) }
        guard let http = response as? HTTPURLResponse, http.statusCode == 200,
              http.url?.scheme == "https",
              let host = http.url?.host, ["github.com","release-assets.githubusercontent.com","objects.githubusercontent.com"].contains(host),
              try verify(Data(contentsOf:temp,options:.mappedIfSafe))
        else { throw URLError(.cannotDecodeContentData) }
        try Task.checkCancellation()
        let fm = FileManager.default
        let folder = try fm.url(for:.downloadsDirectory,in:.userDomainMask,appropriateFor:nil,create:true)
        let base = url.deletingPathExtension().lastPathComponent
        for n in 1...100 {
            let name = n == 1 ? base : base + " (\(n))"
            let target = folder.appendingPathComponent(name + ".dmg")
            do {
                try fm.moveItem(at:temp,to:target)
                return target
            } catch CocoaError.fileWriteFileExists { continue }
        }
        throw CocoaError(.fileWriteFileExists)
    }
}

struct Release: Decodable {
    let tag_name: String
    let prerelease: Bool
    let draft: Bool
    struct Asset: Decodable {
        let name: String
        let digest: String?
        let size: Int
    }
    var assets: [Asset]? = nil
    func download(than current:String) -> UpdateDownload? {
        guard newer(than:current) == true, tag_name.hasPrefix("v") else { return nil }
        let name = "WindowDismiss-\(tag_name.dropFirst())-arm64.dmg"
        guard let asset = assets?.first(where: { $0.name == name }),
              (1...104857600).contains(asset.size),
              let hash = asset.digest, hash.hasPrefix("sha256:"), hash.count == 71,
              hash.dropFirst(7).allSatisfy({ $0.isASCII && $0.isHexDigit }),
              let url = URL(string:"https://github.com/egepmr/WindowDismiss/releases/download/\(tag_name)/\(name)")
        else { return nil }
        return UpdateDownload(url:url,digest:hash.dropFirst(7).lowercased(),size:asset.size)
    }

    static func components(_ label:String) -> [Int]? {
        let parts = label.dropFirst(label.hasPrefix("v") ? 1 : 0).split(separator:".",omittingEmptySubsequences:false)
        guard (2...3).contains(parts.count) else { return nil }
        var values = [Int]()
        for part in parts {
            guard part.allSatisfy({ $0.isASCII && $0.isNumber }), let value = Int(part) else { return nil }
            values.append(value)
        }
        if values.count == 2 { values.append(0) }
        return values
    }
    func newer(than current:String) -> Bool? {
        guard !draft, !prerelease, let installed = Self.components(current),
              let latest = Self.components(tag_name) else { return nil }
        return installed.lexicographicallyPrecedes(latest)
    }
    static func latest() async throws -> Release {
        let config = URLSessionConfiguration.ephemeral
        config.httpShouldSetCookies = false
        config.urlCredentialStorage = nil
        config.timeoutIntervalForResource = 15
        let session = URLSession(configuration:config)
        defer { session.finishTasksAndInvalidate() }
        var request = URLRequest(url:URL(string:"https://api.github.com/repos/egepmr/WindowDismiss/releases/latest")!)
        request.setValue("WindowDismiss",forHTTPHeaderField:"User-Agent")
        request.setValue("application/vnd.github+json",forHTTPHeaderField:"Accept")
        let (data,response) = try await session.data(for:request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return try JSONDecoder().decode(Self.self,from:data)
    }
}

class Controller: NSObject, NSApplicationDelegate, NSMenuDelegate {
    var mode = DisplayMode(rawValue:UserDefaults.standard.string(forKey:"displayMode") ?? "") ?? .always
    var size = ButtonSize(rawValue:UserDefaults.standard.string(forKey:"buttonSize") ?? "") ?? .medium
    var middleEnabled = UserDefaults.standard.bool(forKey:"middleClose")
    private var hoverTimer: Timer?
    var middleQuit = UserDefaults.standard.bool(forKey:"middleQuit")
    private var mouseTap: CFMachPort?
    private var middle = MiddleClick()

    func addControls(to menu:NSMenu) {
        func submenu(_ title:String,_ names:[String],_ index:Int?,_ action:Selector) {
            let root = NSMenuItem(title:title,action:nil,keyEquivalent:"")
            let list = NSMenu()
            root.submenu = list
            menu.addItem(root)
            for (i,name) in names.enumerated() {
                let item = list.addItem(withTitle:name,action:action,keyEquivalent:"")
                item.target = self
                item.tag = i
                item.state = i == index ? .on : .off
            }
        }
        submenu(t("Button Visibility","Sichtbarkeit der Tasten","Düğme görünürlüğü"),[
            t("Always Visible","Immer anzeigen","Her zaman göster"),
            t("Show on Hover","Bei Mauszeigerkontakt anzeigen","İmleç üzerindeyken göster"),
            t("Never Show","Nie anzeigen","Hiç gösterme")
        ],DisplayMode.allCases.firstIndex(of:mode),#selector(changeMode))
        submenu(t("Button Size","Tastengröße","Düğme boyutu"),[
            t("Small","Klein","Küçük"),t("Medium","Mittel","Orta"),t("Large","Groß","Büyük")
        ],ButtonSize.allCases.firstIndex(of:size),#selector(changeSize))
        let item = menu.addItem(withTitle:t("Middle Click to Close","Fenster mit Mittelklick schließen","Orta tıkla pencereyi kapat"),action:#selector(toggleMiddle),keyEquivalent:"")
        item.target = self
        item.state = middleEnabled ? .on : .off
        let quit = menu.addItem(withTitle:t("⌘ + Middle Click to Quit","App mit ⌘ + Mittelklick beenden","⌘ + orta tıkla uygulamadan çık"),action:#selector(toggleMiddleQuit),keyEquivalent:"")
        quit.target = self
        quit.state = middleQuit ? .on : .off
    }
    @objc func changeMode(_ item:NSMenuItem) {
        mode = DisplayMode.allCases[item.tag]
        UserDefaults.standard.set(mode.rawValue,forKey:"displayMode")
        buildMenu()
        refresh()
    }
    @objc func changeSize(_ item:NSMenuItem) {
        size = ButtonSize.allCases[item.tag]
        UserDefaults.standard.set(size.rawValue,forKey:"buttonSize")
        buildMenu()
        refresh()
    }
    @objc func toggleMiddle(_ item:NSMenuItem) {
        middleEnabled.toggle()
        UserDefaults.standard.set(middleEnabled,forKey:"middleClose")
        item.state = middleEnabled ? .on : .off
        refresh()
    }
    @objc func toggleMiddleQuit(_ item:NSMenuItem) {
        middleQuit.toggle()
        UserDefaults.standard.set(middleQuit,forKey:"middleQuit")
        item.state = middleQuit ? .on : .off
        refresh()
    }
    private func receiveMouse(_ type:CGEventType,_ event:CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            middle = MiddleClick()
            if let tap = mouseTap { CGEvent.tapEnable(tap:tap,enable:true) }
            return false
        }
        guard !paused, event.getIntegerValueField(.mouseEventButtonNumber) == 2,
              let top = NSScreen.screens.first?.frame.maxY else { return false }
        let point = CGPoint(x:event.location.x,y:top-event.location.y)
        switch middle.process(button:2,type:type,flags:event.flags,at:point,frames:frames,
                              close:middleEnabled,quit:middleQuit) {
        case .pass: return false
        case .consume: return true
        case let .run(action,key,rect):
            // Return from the event tap before any blocking Accessibility work.
            DispatchQueue.main.async { [weak self] in
                guard let self, !self.paused, self.frames[key] == rect,
                      action == .quit ? self.middleQuit : self.middleEnabled else { return }
                let current = thumbnails()
                guard current[key] == rect, hovered(current,point) == key else { return }
                if action == .quit { self.quitTarget(key) } else { self.perform(key) }
            }
            return true
        }
    }
    private func syncMouse() {
        guard (middleEnabled || middleQuit) && !frames.isEmpty else {
            if let tap = mouseTap {
                CGEvent.tapEnable(tap:tap,enable:false)
                CFMachPortInvalidate(tap)
                mouseTap = nil
            }
            middle = MiddleClick()
            return
        }
        guard mouseTap == nil else { return }
        let types:[CGEventType] = [.otherMouseDown,.otherMouseUp,.otherMouseDragged]
        let mask = types.reduce(CGEventMask(0)) { $0 | (CGEventMask(1) << $1.rawValue) }
        guard let tap = CGEvent.tapCreate(tap:.cgSessionEventTap,place:.headInsertEventTap,
            options:.defaultTap,eventsOfInterest:mask,callback:{ _,type,event,context in
                if let context {
                    let owner = Unmanaged<Controller>.fromOpaque(context).takeUnretainedValue()
                    if owner.receiveMouse(type,event) { return nil }
                }
                return Unmanaged.passUnretained(event)
            },userInfo:Unmanaged.passUnretained(self).toOpaque()),
              let source = CFMachPortCreateRunLoopSource(nil,tap,0) else {
            info.title = t("Middle click unavailable","Mittelklick nicht verfügbar","Orta tık kullanılamıyor")
            return
        }
        mouseTap = tap
        CFRunLoopAddSource(CFRunLoopGetMain(),source,.commonModes)
        CGEvent.tapEnable(tap:tap,enable:true)
    }
    private func syncControls() {
        syncMouse()
        if mode == .hover && !frames.isEmpty {
            if hoverTimer == nil {
                hoverTimer = Timer.scheduledTimer(withTimeInterval:1.0/30,repeats:true) { [weak self] _ in self?.render() }
            }
        } else {
            hoverTimer?.invalidate()
            hoverTimer = nil
        }
        render()
    }
    private func render() {
        let targets = mode.targets(frames,at:NSEvent.mouseLocation)
        for key in Array(panels.keys) where targets[key] == nil { panels.removeValue(forKey:key)?.orderOut(nil) }
        for (key,r) in targets {
            let (side,both) = size.layout(r,finder:key.bundle == "com.apple.finder")
            let width = both ? 2*side+6 : side
            if let old = panels[key], old.frame.size != CGSize(width:width,height:side) {
                old.orderOut(nil)
                panels.removeValue(forKey:key)
            }
            let p = panels[key] ?? panel(side:side,both:both)
            panels[key] = p
            let origin = NSPoint(x:r.minX+3,y:r.maxY-side-3)
            if p.frame.origin != origin { p.setFrameOrigin(origin) }
            if !p.isVisible { p.orderFrontRegardless() }
        }
    }

    var choice = UserDefaults.standard.string(forKey:"language")
    var language = Language.en
    func t(_ en:String,_ de:String,_ tr:String) -> String {
        switch language { case .en: return en; case .de: return de; case .tr: return tr }
    }
    @objc func selectLanguage(_ item:NSMenuItem) {
        choice = item.representedObject as? String
        UserDefaults.standard.set(choice,forKey:"language")
        for panel in panels.values { panel.orderOut(nil) }
        panels.removeAll()
        buildMenu()
        refresh()
    }
    func addLanguages(to menu:NSMenu) {
        let root = NSMenuItem(title:t("Language","Sprache","Dil"),action:nil,keyEquivalent:"")
        let list = NSMenu()
        root.submenu = list
        menu.addItem(root)
        for option:Language? in [nil, .en, .de, .tr] {
            let name = option?.name ?? t("System Default","Systemsprache","Sistem dili") + " (\(languageForSystem.name))"
            let item = list.addItem(withTitle:name,action:#selector(selectLanguage),keyEquivalent:"")
            item.target = self
            item.representedObject = option?.rawValue
            item.state = choice == option?.rawValue ? .on : .off
        }
    }
    var languageForSystem:Language {
        Language.resolve(nil,system:Locale.preferredLanguages.first ?? "en")
    }
    let loginItem = NSMenuItem()
    func menuNeedsUpdate(_ menu:NSMenu) {
        let action = LoginAction(SMAppService.mainApp.status)
        loginItem.state = action == .disable ? .on : .off
        loginItem.title = action == .settings
            ? t("Open at Login (approval required)…", "Bei der Anmeldung öffnen (Genehmigung erforderlich)…", "Oturum açıldığında başlat (sistem onayı gerekiyor)…")
            : t("Open at Login", "Bei der Anmeldung öffnen", "Oturum açıldığında başlat")
    }
    @objc func toggleLogin() {
        let service = SMAppService.mainApp
        do {
            switch LoginAction(service.status) {
            case .disable: try service.unregister()
            case .enable:
                try service.register()
                if service.status == .requiresApproval {
                    SMAppService.openSystemSettingsLoginItems()
                }
            case .settings: SMAppService.openSystemSettingsLoginItems()
            }
        } catch {
            let alert = NSAlert()
            alert.messageText = t("Couldn’t change the login setting", "Anmeldeeinstellung konnte nicht geändert werden", "Otomatik başlatma ayarı değiştirilemedi")
            alert.informativeText = error.localizedDescription
            alert.addButton(withTitle:t("OK", "OK", "Tamam"))
            alert.addButton(withTitle:t("Open Login Items…", "Anmeldeobjekte öffnen…", "Giriş öğelerini aç…"))
            NSApp.activate()
            if alert.runModal() == .alertSecondButtonReturn {
                SMAppService.openSystemSettingsLoginItems()
            }
        }
    }

    let keyItem = NSMenuItem(title:"",action:#selector(toggleKeys),keyEquivalent:"")
    var keysEnabled = UserDefaults.standard.object(forKey:"hoverKeys") as? Bool ?? true
    var registrations = [EventHotKeyRef]()
    var latch = KeyLatch()
    var handlerReady = false
    func installKeys() {
        keyItem.target = self
        keyItem.state = keysEnabled ? .on : .off
        var events = [kEventHotKeyPressed,kEventHotKeyReleased].map {
            EventTypeSpec(eventClass:OSType(kEventClassKeyboard),eventKind:UInt32($0))
        }
        handlerReady = InstallEventHandler(GetApplicationEventTarget(), { _,event,_ in
            var id = EventHotKeyID()
            guard let event, GetEventParameter(event,EventParamName(kEventParamDirectObject),
                EventParamType(typeEventHotKeyID),nil,MemoryLayout<EventHotKeyID>.size,nil,&id) == noErr,
                id.signature == 0x50584D43, let controller = NSApp.delegate as? Controller
                else { return OSStatus(eventNotHandledErr) }
            controller.handle(id.id,down:GetEventKind(event) == UInt32(kEventHotKeyPressed))
            return noErr
        },2,&events,nil,nil) == noErr
    }
    @objc func toggleKeys() {
        keysEnabled.toggle()
        UserDefaults.standard.set(keysEnabled,forKey:"hoverKeys")
        keyItem.state = keysEnabled ? .on : .off
        refresh()
    }
    func updateKeys() {
        guard keysEnabled, !frames.isEmpty else {
            registrations.forEach { UnregisterEventHotKey($0) }
            registrations.removeAll()
            latch = KeyLatch()
            return
        }
        guard handlerReady, registrations.isEmpty else { return }
        for code in [kVK_ANSI_W,kVK_ANSI_Q] {
            var ref: EventHotKeyRef?
            let id = EventHotKeyID(signature:0x50584D43,id:UInt32(code))
            guard RegisterEventHotKey(UInt32(code),0,id,GetApplicationEventTarget(),0,&ref) == noErr, let ref else {
                registrations.forEach { UnregisterEventHotKey($0) }
                registrations.removeAll()
                keyItem.title = t("W and Q unavailable", "W und Q nicht verfügbar", "W ve Q tuşlarıyla kapat (tuşlar kullanılamıyor)")
                return
            }
            registrations.append(ref)
        }
        keyItem.title = t("Use W to Close and Q to Quit", "Mit W schließen und mit Q beenden", "W ve Q tuşlarıyla kapat")
    }
    func handle(_ code:UInt32,down:Bool) {
        guard keysEnabled, !paused, registrations.count == 2,
              latch.accept(code,down:down) else { return }
        let point = NSEvent.mouseLocation
        guard let key = hovered(frames,point), let old = frames[key] else { return }
        let current = thumbnails()
        guard current[key] == old, hovered(current,point) == key else { return }
        if code == UInt32(kVK_ANSI_W) { perform(key) }
        if code == UInt32(kVK_ANSI_Q), key.bundle != "com.apple.finder" { quitTarget(key) }
    }
    let status = NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
    let info = NSMenuItem()
    var panels = [Key:NSPanel]()
    var frames = [Key:CGRect]()
    var paused = false
    var timer: Timer!
    func applicationDidFinishLaunching(_ notification: Notification) {
        status.button?.image = NSImage(systemSymbolName:"xmark.rectangle", accessibilityDescription:"WindowDismiss")
        NSWorkspace.shared.notificationCenter.addObserver(self,selector:#selector(resetSpace(_:)),
            name:NSWorkspace.activeSpaceDidChangeNotification,object:nil)
        NotificationCenter.default.addObserver(self,selector:#selector(resetSpace(_:)),
            name:NSApplication.didChangeScreenParametersNotification,object:nil)
        installKeys()
        buildMenu()
        timer = Timer.scheduledTimer(timeInterval:0.22,target:self,selector:#selector(refresh),userInfo:nil,repeats:true)
        refresh()
    }
    let installedVersion = Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? "?"
    let updateItem = NSMenuItem()
    private var checking = false
    func updateLabel() {
        let title = checking ? t("Checking for Updates…","Suche nach Updates…","Güncellemeler denetleniyor…")
            : t("Check for Updates…","Nach Updates suchen…","Güncellemeleri denetle…")
        updateItem.title = title + "   ·   v" + installedVersion
        updateItem.target = self
        updateItem.action = checking ? nil : #selector(checkUpdates)
    }
    private var transfer: Task<Void,Never>?
    @objc private func cancelDownload() { transfer?.cancel() }
    private func startDownload(_ download:UpdateDownload) {
        let panel = NSPanel(contentRect:NSRect(x:0,y:0,width:380,height:138),styleMask:[.titled],backing:.buffered,defer:false)
        panel.title = "WindowDismiss"
        panel.isReleasedWhenClosed = false
        let label = NSTextField(labelWithString:t("Downloading and verifying…","Laden und Überprüfen…","İndiriliyor ve doğrulanıyor…"))
        label.frame = NSRect(x:24,y:88,width:334,height:24)
        let progress = NSProgressIndicator(frame:NSRect(x:24,y:65,width:332,height:14))
        progress.isIndeterminate = true
        progress.startAnimation(nil)
        let cancel = NSButton(title:t("Cancel","Abbrechen","İptal"),target:self,action:#selector(cancelDownload))
        cancel.frame = NSRect(x:241,y:14,width:120,height:34)
        cancel.keyEquivalent = "\u{1b}"
        for view in [label,progress,cancel] as [NSView] { panel.contentView?.addSubview(view) }
        panel.center()
        panel.makeKeyAndOrderFront(nil)
        transfer = Task { @MainActor in
            defer { panel.close(); transfer = nil; checking = false; updateLabel() }
            do {
                let file = try await download.save()
                try Task.checkCancellation()
                guard NSWorkspace.shared.open(file) else { throw URLError(.cannotOpenFile) }
                NSApp.terminate(nil)
            } catch {
                panel.orderOut(nil)
                guard !Task.isCancelled else { return }
                let alert = NSAlert()
                alert.messageText = t("Couldn’t open the update","Update konnte nicht geöffnet werden","Güncelleme açılamadı")
                alert.informativeText = t("WindowDismiss is still running. Try again or download the DMG from GitHub.",
                    "WindowDismiss läuft weiter. Versuche es erneut oder lade die DMG von GitHub.",
                    "WindowDismiss çalışmaya devam ediyor. Tekrar dene veya DMG dosyasını GitHub’dan indir.")
                alert.addButton(withTitle:t("Close","Schließen","Kapat"))
                alert.addButton(withTitle:t("View on GitHub","Auf GitHub ansehen","GitHub’da görüntüle"))
                NSApp.activate()
                if alert.runModal() == .alertSecondButtonReturn {
                    NSWorkspace.shared.open(URL(string:"https://github.com/egepmr/WindowDismiss/releases")!)
                }
            }
        }
    }
    @objc func checkUpdates() {
        guard !checking else { return }
        checking = true
        updateLabel()
        Task { @MainActor in
            let release = try? await Release.latest()
            defer { if self.transfer == nil { self.checking = false; self.updateLabel() } }
            let download = release?.download(than:self.installedVersion)
            let alert = NSAlert()
            let current = "v" + self.installedVersion
            var page: URL?
            if let release, let newer = release.newer(than:self.installedVersion) {
                let latest = release.tag_name
                alert.messageText = newer
                    ? self.t("Update available","Update verfügbar","Yeni sürüm mevcut")
                    : self.t("No newer release available","Keine neuere Version verfügbar","Daha yeni sürüm yok")
                alert.informativeText = self.t("Installed","Installiert","Kurulu sürüm") + "  " + current + "\nGitHub  " + latest
                if newer {
                    page = URL(string:"https://github.com/egepmr/WindowDismiss/releases/tag/" + latest)
                }
            } else {
                alert.messageText = self.t("Couldn’t check for updates","Updateprüfung fehlgeschlagen","Güncellemeler denetlenemedi")
                alert.informativeText = self.t("Check your connection or try again later.","Prüfe deine Verbindung oder versuche es später erneut.","Bağlantını kontrol et veya daha sonra tekrar dene.")
                page = URL(string:"https://github.com/egepmr/WindowDismiss/releases")
            }
            if download != nil {
                alert.informativeText += "\n\n" + self.t(
                    "WindowDismiss will quit after opening the downloaded disk image. Drag the app to Applications and choose Replace.",
                    "WindowDismiss wird nach dem Öffnen des Downloads beendet. Ziehe die App in „Programme“ und wähle „Ersetzen“.",
                    "İndirilen disk görüntüsü açılınca WindowDismiss kapanacak. Uygulamayı Uygulamalar klasörüne sürükleyip Değiştir’i seç.")
                alert.addButton(withTitle:self.t("Download & Quit","Laden und beenden","İndir ve Çık"))
            }
            if page != nil { alert.addButton(withTitle:self.t("View on GitHub","Auf GitHub ansehen","GitHub’da görüntüle")) }
            let close = alert.addButton(withTitle:download == nil ? self.t("Close","Schließen","Kapat") : self.t("Later","Später","Daha Sonra"))
            close.keyEquivalent = "\u{1b}"
            NSApp.activate()
            let answer = alert.runModal()
            if let download, answer == .alertFirstButtonReturn {
                self.startDownload(download)
            } else if let page, answer == (download == nil ? .alertFirstButtonReturn : .alertSecondButtonReturn) {
                NSWorkspace.shared.open(page)
            }
        }
    }
    func buildMenu() {
        language = choice.flatMap(Language.init(rawValue:)) ?? languageForSystem
        status.menu?.removeAllItems()
        let menu = NSMenu()
        menu.addItem(info)
        func add(_ name:String,_ action:Selector) {
            menu.addItem(withTitle:name,action:action,keyEquivalent:"").target = self
        }
        add(t("Open Accessibility Settings…", "Bedienungshilfen öffnen…", "Erişilebilirlik ayarlarını aç…"),#selector(settings))
        repairItem.title = t("Repair Accessibility Access…","Zugriff auf Bedienungshilfen reparieren…","Erişilebilirlik iznini onar…")
        repairItem.action = #selector(repairAccess)
        repairItem.target = self
        repairItem.isHidden = AXIsProcessTrusted() || resettingAccess
        menu.addItem(repairItem)
        menu.addItem(.separator())
        menu.delegate = self
        loginItem.target = self
        loginItem.action = #selector(toggleLogin)
        menu.addItem(loginItem)
        keyItem.title = t("Use W to Close and Q to Quit", "Mit W schließen und mit Q beenden", "W ve Q tuşlarıyla kapat")
        menu.addItem(.separator())
        addControls(to:menu)
        menu.addItem(keyItem)
        menu.addItem(.separator())
        addLanguages(to:menu)
        updateLabel()
        menu.addItem(updateItem)
        menu.addItem(.separator())
        menuNeedsUpdate(menu)
        add(paused ? t("Resume","Fortsetzen","Sürdür") : t("Pause", "Pausieren", "Duraklat"),#selector(toggle))
        add(t("Hide Icon (reopen app to restore)", "Symbol ausblenden (zum Einblenden App erneut öffnen)", "Simgeyi gizle (geri getirmek için uygulamayı aç)"),#selector(hide))
        add(t("Quit WindowDismiss", "WindowDismiss beenden", "WindowDismiss’ten çık"),#selector(quit))
        status.menu = menu
    }
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool) -> Bool {
        status.isVisible = true
        return true
    }
    @objc func hide() { status.isVisible = false }
    @objc func quit() { NSApp.terminate(nil) }
    let repairItem = NSMenuItem()
    private var resettingAccess = false
    static func resetArguments(_ identifier:String?) -> [String]? {
        guard let identifier, identifier == "io.github.egepmr.WindowDismiss" else { return nil }
        return ["reset","Accessibility",identifier]
    }
    private func requestAccess() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String:true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }
    @objc func repairAccess() {
        guard !resettingAccess, !AXIsProcessTrusted(),
              let args = Self.resetArguments(Bundle.main.bundleIdentifier) else { return }
        let alert = NSAlert()
        alert.messageText = t("Reset Accessibility for WindowDismiss?", "Bedienungshilfen für WindowDismiss zurücksetzen?", "WindowDismiss’in Erişilebilirlik kaydı sıfırlansın mı?")
        let panel = if #available(macOS 27.3, *) {
            "System & App Protection Override"
        } else {
            t("Accessibility","Bedienungshilfen","Erişilebilirlik")
        }
        alert.informativeText = t(
            "Only WindowDismiss’s Accessibility entry will be reset. If no prompt appears, System Settings will open.\n\nIn \(panel), click + and select WindowDismiss under Recently Requested or choose it from Applications. Review the requested access before approving.",
            "Nur der Zugriff von WindowDismiss wird zurückgesetzt. Falls keine Anfrage erscheint, öffnen sich die Systemeinstellungen.\n\nKlicke unter „\(panel)“ auf +, wähle WindowDismiss aus den letzten Anfragen oder aus dem Ordner Programme und prüfe die Berechtigung.",
            "Yalnızca WindowDismiss’in Erişilebilirlik kaydı sıfırlanacak. İzin penceresi gelmezse Sistem Ayarları açılacak.\n\n“\(panel)” bölümünde + düğmesine bas. Son isteklerden veya Uygulamalar klasöründen WindowDismiss’i seç. Onaylamadan önce istenen yetkiyi kontrol et.")
        alert.addButton(withTitle:t("Cancel","Abbrechen","İptal"))
        alert.addButton(withTitle:t("Reset and Open Settings","Zurücksetzen und Einstellungen öffnen","Sıfırla ve ayarları aç"))
        NSApp.activate()
        guard alert.runModal() == .alertSecondButtonReturn, !AXIsProcessTrusted() else { return }
        resettingAccess = true
        repairItem.isHidden = true
        let process = Process()
        process.executableURL = URL(fileURLWithPath:"/usr/bin/tccutil")
        process.arguments = args
        process.terminationHandler = { process in
            let ok = process.terminationStatus == 0
            DispatchQueue.main.async { self.finishRepair(ok) }
        }
        do { try process.run() } catch { finishRepair(false) }
    }
    private func finishRepair(_ ok:Bool) {
        if ok {
            DispatchQueue.main.asyncAfter(deadline:.now()+0.4) {
                if !AXIsProcessTrusted() { self.requestAccess() }
                DispatchQueue.main.asyncAfter(deadline:.now()+1.2) {
                    self.resettingAccess = false
                    self.refresh()
                    if !AXIsProcessTrusted() { self.settings() }
                }
            }
            return
        }
        resettingAccess = false
        refresh()
        guard !AXIsProcessTrusted() else { return }
        let alert = NSAlert()
        alert.messageText = t("Couldn’t reset access","Zugriff konnte nicht zurückgesetzt werden","İzin kaydı sıfırlanamadı")
        alert.informativeText = t(
            "Remove the old WindowDismiss entry in System Settings, then add WindowDismiss from Applications.",
            "Entferne den alten WindowDismiss-Eintrag in den Systemeinstellungen und füge WindowDismiss aus Programme erneut hinzu.",
            "Sistem Ayarları’nda eski WindowDismiss kaydını kaldır, ardından Uygulamalar klasöründen WindowDismiss’i yeniden ekle.")
        alert.addButton(withTitle:t("Open Settings","Einstellungen öffnen","Ayarları aç"))
        alert.addButton(withTitle:t("Close","Schließen","Kapat"))
        if alert.runModal() == .alertFirstButtonReturn { settings() }
    }
    @objc func settings() {
        let url = URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!
        if !NSWorkspace.shared.open(url) {
            let alert = NSAlert()
            alert.messageText = t("Open System Settings manually","Systemeinstellungen manuell öffnen","Sistem Ayarları’nı elle aç")
            alert.informativeText = t("In Privacy & Security, open System & App Protection Override or Accessibility. Click + to add WindowDismiss from Applications.",
                "Öffne unter Datenschutz & Sicherheit den Bereich für App-Steuerung oder Bedienungshilfen. Füge WindowDismiss mit + hinzu.",
                "Gizlilik ve Güvenlik altında System & App Protection Override veya Erişilebilirlik bölümünü aç. + ile WindowDismiss’i ekle.")
            NSApp.activate()
            alert.runModal()
        }
    }
    @objc func toggle(_ item:NSMenuItem) {
        paused.toggle()
        item.title = paused ? t("Resume", "Fortsetzen", "Sürdür") : t("Pause", "Pausieren", "Duraklat")
        refresh()
    }
    func panel(side:CGFloat,both:Bool) -> NSPanel {
        let p = NSPanel(contentRect:NSRect(x:0,y:0,width:both ? 2*side+6 : side,height:side),styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        p.level = .screenSaver
        p.collectionBehavior = [.canJoinAllSpaces,.stationary,.ignoresCycle,.fullScreenAuxiliary]
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hidesOnDeactivate = false
        for i in 0..<(both ? 2 : 1) {
            let b = Cross(frame:NSRect(x:CGFloat(i)*(side+6),y:0,width:side,height:side))
            b.tag = i
            b.isBordered = false
            let label = i == 0 ? t("Close Window", "Fenster schließen", "Pencereyi kapat") : t("Quit App and Close All Its Windows", "App beenden und alle zugehörigen Fenster schließen", "Uygulamadan çık ve tüm pencerelerini kapat")
            b.toolTip = label
            b.image = NSImage(systemSymbolName:i == 0 ? "xmark.circle.fill" : "q.circle.fill",accessibilityDescription:label)?.withSymbolConfiguration(.init(pointSize:side*5/6,weight:.bold))
            b.contentTintColor = i == 0 ? .systemRed : .systemBlue
            b.wantsLayer = true
            b.layer?.cornerRadius = side/2
            b.layer?.backgroundColor = NSColor.white.cgColor
            b.target = self
            b.action = #selector(click)
            p.contentView?.addSubview(b)
        }
        return p
    }
    private var resumeAfter: TimeInterval = 0
    @objc func resetSpace(_ note:Notification) {
        resumeAfter = ProcessInfo.processInfo.systemUptime + 0.30
        frames.removeAll()
        updateKeys()
        syncControls()
    }
    @objc func refresh() {
        let trusted = AXIsProcessTrusted()
        repairItem.isHidden = trusted || resettingAccess
        info.title = paused ? t("Paused", "Pausiert", "Duraklatıldı") : trusted ? t("WindowDismiss is active", "WindowDismiss ist aktiv", "WindowDismiss etkin") : t("Accessibility access required", "Zugriff auf Bedienungshilfen erforderlich", "Erişilebilirlik izni gerekiyor")
        frames = trusted && !paused && ProcessInfo.processInfo.systemUptime >= resumeAfter ? thumbnails() : [:]
        updateKeys()
        syncControls()
    }
    func perform(_ key:Key) {
        guard let old = frames[key], thumbnails()[key] == old, closeWindow(key) else { NSSound.beep(); return }
        refresh()
    }
    @objc func click(_ sender:NSButton) {
        guard let key = panels.first(where: { $0.value === sender.window })?.key else { return }
        if sender.tag == 0 { perform(key); return }
        if sender.tag == 1 { quitTarget(key) }
    }
    func quitTarget(_ key:Key) {
        let apps = NSRunningApplication.runningApplications(withBundleIdentifier:key.bundle)
        guard !paused, apps.count == 1, let target = apps.first,
              target.activationPolicy == .regular, key.bundle != "com.apple.finder",
              let old = frames[key], thumbnails()[key] == old,
              !target.isTerminated, target.terminate() else { NSSound.beep(); return }
        refresh()
    }
}
#if TEST
assert(Controller.resetArguments(nil) == nil)
assert(Controller.resetArguments("com.apple.Finder") == nil)
assert(Controller.resetArguments("io.github.egepmr.WindowDismiss") == ["reset","Accessibility","io.github.egepmr.WindowDismiss"])
func newer(_ name:String,_ current:String) -> Bool? {
    Release(tag_name:name,prerelease:false,draft:false).newer(than:current)
}
var candidate = Release(tag_name:"v0.9.0",prerelease:false,draft:false)
assert(candidate.download(than:"0.8.1") == nil)
let testHash = "sha256:ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
candidate.assets = [.init(name:"WindowDismiss-0.9.0-arm64.dmg",digest:testHash,size:3)]
let update = candidate.download(than:"0.8.1")!
assert(update.verify(Data("abc".utf8)) && !update.verify(Data("abd".utf8)))
assert(update.url.lastPathComponent == "WindowDismiss-0.9.0-arm64.dmg")
assert(candidate.download(than:"0.9.0") == nil)
candidate.assets = [.init(name:"WindowDismiss-0.9.0-arm64.dmg",digest:nil,size:3)]
assert(candidate.download(than:"0.8.1") == nil)
assert(newer("v0.10.0","0.8.0") == true)
assert(newer("v0.7.1","0.8.0") == false)
assert(newer("v0.8.0","0.8.0") == false)
assert(newer("v0.8","0.8.0") == false)
assert(newer("v1.0.0-beta","0.8.0") == nil)
assert(newer("v1..0","0.8.0") == nil)
assert(Release(tag_name:"v1.0.0",prerelease:true,draft:false).newer(than:"0.8.0") == nil)
assert(Language.resolve(nil,system:"tr-TR") == .tr)
assert(Language.resolve(nil,system:"de_AT") == .de)
assert(Language.resolve(nil,system:"fr-FR") == .en)
assert(Language.resolve("tr",system:"en-US") == .tr)
assert(Language.resolve("en",system:"de-DE") == .en)
assert(LoginAction(.enabled) == .disable)
assert(LoginAction(.notRegistered) == .enable)
assert(LoginAction(.requiresApproval) == .settings)
assert(LoginAction(.notFound) == .enable)
let chrome = Key("com.google.Chrome.space.42","Example")!
assert(chrome.bundle == "com.google.Chrome")
assert(chrome == Key("com.google.Chrome.space.42","Example"))
assert(chrome != Key("com.google.Chrome.helper.space.42","Example"))
assert(chrome != Key("com.google.Chrome.app.demo.space.42","Example"))
assert(matchesTitle("Example - Google Chrome",key:chrome))
assert(matchesTitle("Example",key:Key("com.google.Chrome.space.42","Example – Google Chrome")!))
assert(!matchesTitle("Another Example - Google Chrome",key:chrome))
assert(!matchesTitle("Example - Google Chrome",key:Key("com.apple.Safari.space.42","Example")!))
assert(!matchesTitle(nil,key:chrome))
assert(["Example","Example - Google Chrome"].filter { matchesTitle($0,key:chrome) }.count == 2)
for marker in [" (Incognito)", " (Gizli mod)", " (anonym)", " (Navigation privée)", " (incógnito)", "（シークレット モード）", "（无痕）"] {
    let privateTitle = "Example - Google Chrome" + marker
    assert(matchesTitle(privateTitle,key:chrome))
    assert(matchesTitle(privateTitle,key:Key("com.google.Chrome.space.42","Example" + marker)!))
    assert(!matchesTitle(privateTitle,key:Key("com.apple.Safari.space.42","Example")!))
    assert(!matchesTitle("Other - Google Chrome" + marker,key:chrome))
    let samePage = ["Example - Google Chrome",privateTitle]
    assert(samePage.filter { matchesTitle($0,key:chrome) }.count == 2)
}
assert(!matchesTitle("Example - Google Chrome (Office) other",key:chrome))
assert(!matchesTitle("Example - Google Chrome ()",key:chrome))
assert(matchesTitle("Example - Chrome (시크릿 모드)",key:chrome))
assert(matchesTitle("Example — Mozilla Firefox",key:Key("org.mozilla.firefox.space.42","Example")!))
assert(WindowIDs.parse(NSNumber(value:123)) == 123 && WindowIDs.parse("42") == 42)
assert(WindowIDs.parse(nil) == nil && WindowIDs.parse(NSNumber(value:true)) == nil)
assert(WindowIDs.parse(NSNumber(value:0)) == nil && WindowIDs.parse("-1") == nil)
assert(WindowIDs.parse(NSNumber(value:4.5)) == nil && WindowIDs.parse("4294967296") == nil)
let identified = Key("com.google.Chrome.space.42","Example",windowID:123)!
let twin = Key("com.google.Chrome.space.42","Example",windowID:124)!
let stale = Key("com.google.Chrome.space.42","Changed",windowID:123)!
assert(Key("com.google.Chrome.space.42","",windowID:123) != nil)
assert(Key("com.google.Chrome.space.42","Example",windowID:0) == nil)
assert(unique([(identified,.zero),(twin,.zero)]).count == 2)
assert(identified == stale)
assert(unique([(identified,.zero),(stale,.zero)]).isEmpty)
assert(identified != Key("com.google.Chrome.space.43","Example",windowID:123))
assert(identified != Key("org.other.space.42","Example",windowID:123))
assert(matchesWindow(identified,id:123,title:"Other"))
assert(matchesWindow(identified,id:123,title:nil))
assert(!matchesWindow(identified,id:124,title:"Example"))
assert(!matchesWindow(identified,id:nil,title:"Example"))
assert(matchesWindow(chrome,id:nil,title:"Example"))
assert(!matchesTitle("Example (Incognito)",key:chrome))
assert(matchesTitle("Example (notes) - Google Chrome (Incognito)",key:Key("com.google.Chrome.space.42","Example (notes)")!))
let a = Key("org.demo.space.42","Belge")!
let b = Key("org.other.space.42","Belge")!
assert(a.bundle == "org.demo" && a != b)
assert(Key("mc.spaces","Belge") == nil && Key("org.demo.space.1"," ") == nil)
assert(unique([(a,.zero),(a,.zero),(b,.zero)]) == [b:.zero])
var latch = KeyLatch()
for code in [UInt32(kVK_ANSI_W),UInt32(kVK_ANSI_Q)] {
    assert(latch.accept(code,down:true))
    assert(!latch.accept(code,down:true))
    assert(!latch.accept(code,down:false))
    assert(latch.accept(code,down:true))
}
let r = CGRect(x:0,y:0,width:100,height:100)
let point = CGPoint(x:50,y:50)
assert(hovered([a:r],point) == a)
assert(hovered([a:r,b:r],point) == nil)
assert(hovered([a:r],CGPoint(x:120,y:20)) == nil)
assert(hovered([:],point) == nil)
let identicalTitles = [identified:r, twin:r.offsetBy(dx:120,dy:0)]
assert(hovered(identicalTitles, point) == identified)
assert(hovered(identicalTitles, CGPoint(x:170,y:50)) == twin)
let other = Key("org.demo.space.43","Belge")!
let left = CGRect(x:0,y:0,width:500,height:500)
let right = CGRect(x:500,y:0,width:500,height:500)
let second = r.offsetBy(dx:550,dy:0)
assert(a != other)
assert(visible([(a,r)],on:[43:[left]]).isEmpty)
assert(visible([(a,r),(other,r)],on:[43:[left]]) == [other:r])
assert(visible([(a,r),(other,second)],on:[42:[left],43:[right]]).count == 2)
assert(visible([(a,second)],on:[42:[left],43:[right]]).isEmpty)
assert(visible([(a,r)],on:[:]).isEmpty)
assert(visible([(a,r),(a,second)],on:[42:[left,right]]).isEmpty)
assert(visible([(a,r)],on:[42:[left]]) == [a:r])
let windows = [a:r,b:second]
assert(DisplayMode.always.targets(windows,at:point) == windows)
assert(DisplayMode.hover.targets(windows,at:point) == [a:r])
assert(DisplayMode.hover.targets(windows,at:CGPoint(x:570,y:20)) == [b:second])
assert(DisplayMode.hover.targets(windows,at:CGPoint(x:400,y:20)).isEmpty)
assert(DisplayMode.hover.targets([a:r,b:r],at:point).isEmpty)
assert(DisplayMode.never.targets(windows,at:point).isEmpty)
assert(ButtonSize.allCases.map { $0.diameter } == [18,24,32])
for size in ButtonSize.allCases {
    assert(size.layout(r,finder:false).1)
    assert(!size.layout(r,finder:true).1)
    let tiny = size.layout(CGRect(x:0,y:0,width:33,height:31),finder:false)
    assert(tiny.0 <= 25 && !tiny.1)
}
var mouse = MiddleClick()
func testMouse(_ type:CGEventType,_ flags:CGEventFlags = [],_ pt:CGPoint = point,
               _ rects:[Key:CGRect] = windows,button:Int = 2,close:Bool = true,quit:Bool = true) -> MouseResult {
    mouse.process(button:button,type:type,flags:flags,at:pt,frames:rects,close:close,quit:quit)
}
assert(testMouse(.otherMouseUp) == .pass)
assert(testMouse(.otherMouseDown) == .consume)
assert(testMouse(.otherMouseUp) == .run(.close,a,r))
assert(testMouse(.otherMouseUp) == .pass)
assert(testMouse(.otherMouseDown,.maskCommand,close:false) == .consume)
assert(testMouse(.otherMouseUp,close:false) == .run(.quit,a,r))
assert(testMouse(.otherMouseDown,.maskCommand,quit:false) == .pass)
assert(testMouse(.otherMouseDown,close:false) == .pass)
assert(testMouse(.otherMouseDown,button:3) == .pass)
assert(testMouse(.otherMouseDown,[.maskShift,.maskCommand]) == .pass)
assert(testMouse(.otherMouseDown,[],CGPoint(x:450,y:200)) == .pass)
assert(testMouse(.otherMouseDown,.maskCommand,point,[Key("com.apple.finder.space.42","Home")!:r]) == .pass)
assert(testMouse(.otherMouseDown) == .consume)
assert(testMouse(.otherMouseDragged,[],CGPoint(x:60,y:50)) == .consume)
assert(testMouse(.otherMouseUp) == .consume)
assert(testMouse(.otherMouseDown) == .consume)
assert(testMouse(.otherMouseUp,[],point,[other:r]) == .consume)
assert(testMouse(.otherMouseDown) == .consume)
assert(testMouse(.otherMouseUp,[],point,[:]) == .consume)
print("OK")
#else
let app = NSApplication.shared
let controller = Controller()
app.delegate = controller
app.run()
#endif

import Carbon.HIToolbox
import Cocoa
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
struct Key: Hashable {
    let space: UInt64
    let bundle: String
    let title: String
    init?(_ id: String, _ title: String) {
        guard let separator = id.range(of: ".space.", options: .backwards),
              let space = UInt64(id[separator.upperBound...]), separator.lowerBound != id.startIndex,
              !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        self.space = space
        bundle = String(id[..<separator.lowerBound])
        self.title = title
    }
}
func unique(_ list: [(Key,CGRect)]) -> [Key:CGRect] {
    Dictionary(grouping: list, by: { $0.0 }).compactMapValues { $0.count == 1 ? $0[0].1 : nil }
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
                  let id = read(item,"AXIdentifier") as? String,
                  let title = read(item,"AXTitle") as? String, let key = Key(id,title),
                  unpack(item,"AXPosition",.cgPoint,&p), unpack(item,"AXSize",.cgSize,&s),
                  s.width > 30, s.height > 30 else { continue }
            list.append((key,CGRect(x:p.x,y:top-p.y-s.height,width:s.width,height:s.height)))
        }
    }
    guard !list.isEmpty else { return [:] }
    return visible(list,on:Spaces.active())
}
// Recheck the window before acting. Never force quit.
func closeWindow(_ key: Key) -> Bool {
    let apps = NSRunningApplication.runningApplications(withBundleIdentifier:key.bundle)
    guard apps.count == 1, let app = apps.first else { return false }
    let root = AXUIElementCreateApplication(app.processIdentifier)
    AXUIElementSetMessagingTimeout(root,0.3)
    guard let windows = read(root,"AXWindows") as? [AX] else { return false }
    let matches = windows.filter { read($0,"AXTitle") as? String == key.title }
    guard matches.count == 1, let window = matches.first,
          read(window,"AXMinimized") as? Bool == false,
          let value = read(window,"AXCloseButton"), CFGetTypeID(value) == AXUIElementGetTypeID(),
          read(window,"AXTitle") as? String == key.title else { return false }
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

class Controller: NSObject, NSApplicationDelegate, NSMenuDelegate {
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
        for code in [kVK_ANSI_X,kVK_ANSI_Q] {
            var ref: EventHotKeyRef?
            let id = EventHotKeyID(signature:0x50584D43,id:UInt32(code))
            guard RegisterEventHotKey(UInt32(code),0,id,GetApplicationEventTarget(),0,&ref) == noErr, let ref else {
                registrations.forEach { UnregisterEventHotKey($0) }
                registrations.removeAll()
                keyItem.title = t("X and Q unavailable", "X und Q nicht verfügbar", "X ve Q tuşlarıyla kapat (tuşlar kullanılamıyor)")
                return
            }
            registrations.append(ref)
        }
        keyItem.title = t("Use X to Close and Q to Quit", "Mit X schließen und mit Q beenden", "X ve Q tuşlarıyla kapat")
    }
    func handle(_ code:UInt32,down:Bool) {
        guard keysEnabled, !paused, registrations.count == 2,
              latch.accept(code,down:down) else { return }
        let point = NSEvent.mouseLocation
        guard let key = hovered(frames,point), let old = frames[key] else { return }
        let current = thumbnails()
        guard current[key] == old, hovered(current,point) == key else { return }
        if code == UInt32(kVK_ANSI_X) { perform(key) }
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
    func buildMenu() {
        language = choice.flatMap(Language.init(rawValue:)) ?? languageForSystem
        status.menu?.removeAllItems()
        let menu = NSMenu()
        menu.addItem(info)
        func add(_ name:String,_ action:Selector) {
            menu.addItem(withTitle:name,action:action,keyEquivalent:"").target = self
        }
        add(t("Open Accessibility Settings…", "Bedienungshilfen öffnen…", "Erişilebilirlik ayarlarını aç…"),#selector(settings))
        menu.addItem(.separator())
        menu.delegate = self
        loginItem.target = self
        loginItem.action = #selector(toggleLogin)
        menu.addItem(loginItem)
        keyItem.title = t("Use X to Close and Q to Quit", "Mit X schließen und mit Q beenden", "X ve Q tuşlarıyla kapat")
        menu.addItem(keyItem)
        addLanguages(to:menu)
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
    @objc func settings() {
        NSWorkspace.shared.open(URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }
    @objc func toggle(_ item:NSMenuItem) {
        paused.toggle()
        item.title = paused ? t("Resume", "Fortsetzen", "Sürdür") : t("Pause", "Pausieren", "Duraklat")
        refresh()
    }
    func panel() -> NSPanel {
        let p = NSPanel(contentRect:NSRect(x:0,y:0,width:54,height:24),styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        p.level = .screenSaver
        p.collectionBehavior = [.canJoinAllSpaces,.stationary,.ignoresCycle,.fullScreenAuxiliary]
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hidesOnDeactivate = false
        for i in 0...1 {
            let b = Cross(frame:NSRect(x:i*30,y:0,width:24,height:24))
            b.tag = i
            b.isBordered = false
            let label = i == 0 ? t("Close Window", "Fenster schließen", "Pencereyi kapat") : t("Quit App and Close All Its Windows", "App beenden und alle zugehörigen Fenster schließen", "Uygulamadan çık ve tüm pencerelerini kapat")
            b.toolTip = label
            b.image = NSImage(systemSymbolName:i == 0 ? "xmark.circle.fill" : "q.circle.fill",accessibilityDescription:label)?.withSymbolConfiguration(.init(pointSize:20,weight:.bold))
            b.contentTintColor = i == 0 ? .systemRed : .systemBlue
            b.wantsLayer = true
            b.layer?.cornerRadius = 12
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
        for panel in panels.values { panel.orderOut(nil) }
        panels.removeAll()
    }
    @objc func refresh() {
        let trusted = AXIsProcessTrusted()
        info.title = paused ? t("Paused", "Pausiert", "Duraklatıldı") : trusted ? t("WindowDismiss is active", "WindowDismiss ist aktiv", "WindowDismiss etkin") : t("Accessibility access required", "Zugriff auf Bedienungshilfen erforderlich", "Erişilebilirlik izni gerekiyor")
        frames = trusted && !paused && ProcessInfo.processInfo.systemUptime >= resumeAfter ? thumbnails() : [:]
        updateKeys()
        for key in Array(panels.keys) where frames[key] == nil { panels.removeValue(forKey:key)?.orderOut(nil) }
        for (key,r) in frames {
            let p = panels[key] ?? panel()
            panels[key] = p
            p.contentView?.subviews.last?.isHidden = key.bundle == "com.apple.finder" || r.width < 60
            p.setFrameOrigin(NSPoint(x:r.minX+3,y:r.maxY-27))
            if !p.isVisible { p.orderFrontRegardless() }
        }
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
assert(Language.resolve(nil,system:"tr-TR") == .tr)
assert(Language.resolve(nil,system:"de_AT") == .de)
assert(Language.resolve(nil,system:"fr-FR") == .en)
assert(Language.resolve("tr",system:"en-US") == .tr)
assert(Language.resolve("en",system:"de-DE") == .en)
assert(LoginAction(.enabled) == .disable)
assert(LoginAction(.notRegistered) == .enable)
assert(LoginAction(.requiresApproval) == .settings)
assert(LoginAction(.notFound) == .enable)
let a = Key("org.demo.space.42","Belge")!
let b = Key("org.other.space.42","Belge")!
assert(a.bundle == "org.demo" && a != b)
assert(Key("mc.spaces","Belge") == nil && Key("org.demo.space.1"," ") == nil)
assert(unique([(a,.zero),(a,.zero),(b,.zero)]) == [b:.zero])
var latch = KeyLatch()
for code in [UInt32(kVK_ANSI_X),UInt32(kVK_ANSI_Q)] {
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
print("OK")
#else
let app = NSApplication.shared
let controller = Controller()
app.delegate = controller
app.run()
#endif

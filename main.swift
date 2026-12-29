import Cocoa
import SwiftUI
import CoreWLAN
import Network
import ServiceManagement

// Only accept explicitly cellular labels on the connected hotspot row.
struct Signal {
    var bars: Int?
    var radio: String?
    var battery: Int?
    init(_ label: String) {
        func match(_ pattern: String) -> String? {
            let s = label as NSString
            guard let r = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
                  let m = r.firstMatch(in: label, range: NSRange(location: 0, length: s.length)) else { return nil }
            return s.substring(with: m.range(at: 1))
        }
        bars = match(#"\b(?:cellular|mobile)(?: data)?(?: signal)?(?: strength)?[: ]+([0-4])\s*(?:of|/)\s*4\b"#).flatMap(Int.init)
        radio = match(#"\b(5G(?: UC| UW| SA)?|4G|LTE|3G)\b"#)?.uppercased()
        battery = match(#"battery(?: level)?[: ]+(100|[0-9]{1,2})\s*%"#).flatMap(Int.init)
    }
}

func field(_ object: NSObject?, _ key: String) -> NSObject? {
    guard let object, object.responds(to: NSSelectorFromString(key)) else { return nil }
    return object.value(forKey: key) as? NSObject
}

// Read only the current association. Never request a scan or browse for phones.
final class Association {
    static let shared = Association()
    let client: NSObject?
    private init() {
        _ = dlopen("/System/Library/PrivateFrameworks/CoreWiFi.framework/CoreWiFi", RTLD_LAZY)
        client = (NSClassFromString("CWFInterface") as? NSObject.Type)?.init()
        if client?.responds(to:NSSelectorFromString("activate")) == true {
            _ = client?.perform(NSSelectorFromString("activate"))
        }
    }
    func hotspot() -> Bool? {
        for key in ["currentScanResult","currentKnownNetworkProfile"] {
            if let n = field(field(client,key),"isPersonalHotspot") as? NSNumber { return n.boolValue }
        }
        return nil
    }
}

func relativeAge(_ elapsed: TimeInterval) -> String {
    let seconds = max(0, Int(elapsed))
    switch seconds {
    case 0: return "just now"
    case 1..<60: return String(seconds) + "s ago"
    case 60..<3600: return String(seconds / 60) + " min ago"
    case 3600..<86400: return String(seconds / 3600) + " hr ago"
    default: return String(seconds / 86400) + "d ago"
    }
}

struct Reading {
    var observedSince: Date?
    mutating func timestamp(after prior: Reading, now: Date) {
        guard active, cached else { observedSince = nil; return }
        let same = prior.active && prior.cached && prior.lastName == lastName &&
            prior.lastBars == lastBars && prior.lastRadio == lastRadio
        observedSince = same ? (prior.observedSince ?? now) : now
    }
    static let networks = [1:"1x",2:"GPRS",3:"EDGE",4:"3G",6:"4G",7:"LTE",8:"5G"]
    var lastBars: Int?
    var lastRadio: Int?
    var bars: Int? {
        guard active, let n = signal.bars ?? lastBars, (0...4).contains(n) else { return nil }
        return n
    }
    var radio: String? {
        guard active else { return nil }
        return signal.radio ?? lastRadio.flatMap { Self.networks[$0] }
    }
    var cached: Bool {
        (signal.bars == nil && bars != nil) || (signal.radio == nil && radio != nil)
    }

    var cache = ""
    var lastName = ""

    var active = false
    var device = ""
    var direct = "Unavailable"
    var accessibility = "Permission needed"
    var signal = Signal("")
}

func inspect(_ wifi: Bool, _ trusted: Bool) -> Reading {
    var result = Reading()
    guard wifi else {
        result.accessibility = "Waiting for Wi-Fi"
        return result
    }
    let interface = CWWiFiClient.shared().interface()
    let tether = field(interface, "lastTetherDeviceJoined")
    let name = interface?.ssid()
    let lastName = field(tether,"deviceName") as? String
    let current = interface?.cachedScanResults()?.first { $0.bssid != nil && $0.bssid == interface?.bssid() }
    let hotspot = (field(current,"isPersonalHotspot") as? NSNumber)?.boolValue == true
    let associated = Association.shared.hotspot()
    result.active = associated ?? (name != nil && current?.ssid == name && hotspot)
    if associated == false {
        result.direct = "Ordinary Wi-Fi"
        result.accessibility = "No hotspot"
        return result
    }
    if result.active {
        result.device = name ?? ""
        result.lastName = lastName ?? ""
        if let tether {
            // Keep unmatched cache data out of the status item on a known mismatch.
            if name == nil || (lastName != nil && lastName == name) {
                result.lastBars = (field(tether,"signalStrength") as? NSNumber)?.intValue
                result.lastRadio = (field(tether,"networkType") as? NSNumber)?.intValue
            }
            func raw(_ key: String) -> String {
                (field(tether,key) as? NSNumber)?.stringValue ?? "—"
            }
            result.cache = "Signal " + raw("signalStrength") + "   ·   Radio code " + raw("networkType") + "   ·   Battery " + raw("batteryLife")
        }
    }
    result.direct = interface == nil ? "Interface unavailable" : tether == nil ? "No tether record" :
        (name == nil ? "SSID unavailable" : (name == lastName ? "Device name matched" : "Device unverified"))
    guard trusted else { return result }
    var count = 0
    var rows = [String]()
    var lastError: AXError?
    func get(_ e: AXUIElement, _ key: String) -> AnyObject? {
        var value: CFTypeRef?
        let code = AXUIElementCopyAttributeValue(e,key as CFString,&value)
        if code == .cannotComplete || code == .apiDisabled { lastError = code }
        return value
    }
    func visit(_ e: AXUIElement, _ depth: Int) {
        guard depth < 15, count < 300 else { return }
        count += 1
        let id = get(e,"AXIdentifier") as? String ?? ""
        let label = ["AXTitle","AXDescription","AXValue","AXHelp","AXValueDescription"].compactMap { get(e,$0) as? String }.joined(separator:" ")
        let lower = label.lowercased()
        if result.active && !result.lastName.isEmpty && lower.contains(result.lastName.lowercased()) &&
            lower.contains("personal hotspot") && !lower.contains("not connected") && !lower.contains("disconnected") &&
            lower.range(of:#"\bconnected\b"#,options:.regularExpression) != nil {
            result.device = result.lastName
        }
        if associated == nil && id == "wifi-current-network-hotspot" { result.active = true }
        if id == "wifi-current-network-name", lower.hasSuffix(" connected") {
            result.device = String(label.dropLast(10))
        }
        if lower.contains("personal hotspot") || lower.contains("cellular") || lower.contains("mobile signal") {
            rows.append(String(label.prefix(160)))
            if lower.contains("personal hotspot"), lower.range(of:#"\bconnected\b"#,options:.regularExpression) != nil,
               !lower.contains("not connected"), !lower.contains("disconnected") {
                result.active = true
                let reading = Signal(label)
                result.signal.bars = reading.bars ?? result.signal.bars
                result.signal.radio = reading.radio ?? result.signal.radio
                result.signal.battery = reading.battery ?? result.signal.battery
            }
        }
        for child in get(e,"AXChildren") as? [AXUIElement] ?? [] { visit(child,depth+1) }
    }
    for bundle in ["com.apple.controlcenter","com.apple.systempreferences"] {
        guard let app = NSRunningApplication.runningApplications(withBundleIdentifier:bundle).first else { continue }
        let root = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(root,0.3)
        for window in get(root,"AXWindows") as? [AXUIElement] ?? [] { visit(window,0) }
        if bundle == "com.apple.controlcenter", let bar = get(root,"AXExtrasMenuBar"), CFGetTypeID(bar) == AXUIElementGetTypeID() {
            visit(bar as! AXUIElement,0)
        }
    }
    result.accessibility = rows.isEmpty ? (lastError.map { "AX error \($0.rawValue)" } ?? "No cellular label in \(count) elements") : rows.prefix(3).joined(separator:" · ")
    return result
}

struct AutoRefresh {
    var delay = 0
    mutating func next(active: Bool, changed: Bool) -> Int? {
        guard active else { delay = 0; return nil }
        delay = changed || delay == 0 ? 2 : 5
        return delay
    }
}

final class Monitor: NSObject, ObservableObject, CWEventDelegate {
    @Published var mode = "Auto · waiting"
    private var cadence = AutoRefresh()
    private var timer: Timer?
    private var settle = false
    private var asleep = false
    func linkDidChangeForWiFiInterface(withName name: String) {
        DispatchQueue.main.async { self.reset() }
    }
    func ssidDidChangeForWiFiInterface(withName name: String) {
        DispatchQueue.main.async { self.reset() }
    }
    @Published var data = Reading()
    @Published var path = "Checking…"
    @Published var time = "Waiting for first sample"
    @Published var login = SMAppService.mainApp.status == .enabled
    @Published var problem = ""
    @Published var trusted = AXIsProcessTrusted()
    var changed: () -> Void = {}
    private let network = NWPathMonitor()
    private var generation = 0
    private var busy = false
    private var wifi = false
    override init() {
        super.init()
        let client = CWWiFiClient.shared()
        client.delegate = self
        for event in [CWEventType.linkDidChange, .ssidDidChange] {
            do { try client.startMonitoringEvent(with: event) }
            catch { NSLog("Wi-Fi event unavailable: %@", error.localizedDescription) }
        }
        network.pathUpdateHandler = { [weak self] p in
            DispatchQueue.main.async {
                guard let self else { return }
                self.wifi = p.status == .satisfied && p.usesInterfaceType(.wifi)
                self.path = self.wifi ? (p.isExpensive ? "Wi-Fi · metered" : "Wi-Fi") : "No active Wi-Fi path"
                self.reset()
            }
        }
        network.start(queue:.main)
        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(forName:NSWorkspace.didWakeNotification,object:nil,queue:.main) { [weak self] _ in
            self?.asleep = false
            self?.reset()
        }
        center.addObserver(forName:NSWorkspace.willSleepNotification,object:nil,queue:.main) { [weak self] _ in
            self?.asleep = true
            self?.reset()
        }
    }
    func reset() {
        generation += 1
        timer?.invalidate()
        cadence = AutoRefresh()
        settle = wifi && !asleep
        mode = settle ? "Auto · checking" : "Auto · paused"
        data = Reading()
        changed()
        refresh()
    }
    func refresh() {
        guard !asleep else { return }
        trusted = AXIsProcessTrusted()
        guard !busy else { return }
        timer?.invalidate()
        busy = true
        let token = generation, connected = wifi, allowed = trusted
        DispatchQueue.global(qos:.utility).async {
            let sample = inspect(connected,allowed)
            DispatchQueue.main.async {
                self.busy = false
                guard token == self.generation else { self.refresh(); return }
                let prior = self.data
                let different = prior.cache != sample.cache || prior.signal.bars != sample.signal.bars ||
                    prior.signal.radio != sample.signal.radio || prior.device != sample.device
                // Allow the Wi-Fi association to settle once, then wait for an event.
                let retry = self.settle && !sample.active && sample.direct != "Ordinary Wi-Fi"
                self.settle = false
                let next = self.cadence.next(active: sample.active, changed: different) ?? (retry ? 2 : nil)
                if let seconds = next {
                    self.mode = "Auto · next check in " + String(seconds) + "s"
                    self.timer = Timer.scheduledTimer(withTimeInterval:Double(seconds), repeats:false) { [weak self] _ in self?.refresh() }
                } else { self.mode = "Auto · waiting for connection change" }
                var stamped = sample
                stamped.timestamp(after: prior, now: Date())
                self.data = stamped
                self.time = Date().formatted(date:.omitted,time:.standard)
                self.changed()
            }
        }
    }
}

struct Panel: View {
    @ObservedObject var monitor: Monitor
    var compact = false
    var show: () -> Void
    @AppStorage("radio") var radio = true
    @AppStorage("battery") var battery = true
    @AppStorage("animate") var animate = true
    private func option(_ title:String, _ symbol:String, _ value:Binding<Bool>) -> some View {
        HStack(spacing:9) {
            Image(systemName:symbol).frame(width:18).foregroundStyle(.secondary).accessibilityHidden(true)
            Text(title)
            Spacer()
            Toggle(title,isOn:value).labelsHidden().toggleStyle(.switch).controlSize(compact ? .small : .regular)
        }
    }
    private var options: some View {
        VStack(spacing:compact ? 8 : 10) {
            option(compact ? "Network label" : "Show network beside bars","textformat",Binding(get:{radio},set:{ radio = $0; monitor.changed() }))
            option(compact ? "iPhone battery" : "Show iPhone battery when available","battery.75",$battery)
                .help("Only shown when a verified battery reading is available")
            option("Animate popover","sparkles",$animate)
            option("Launch at login","power",Binding(get:{monitor.login},set:{ on in
                do {
                    if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                    monitor.problem = SMAppService.mainApp.status == .requiresApproval ? "Approve in Login Items." : ""
                } catch { monitor.problem = error.localizedDescription }
                monitor.login = SMAppService.mainApp.status == .enabled || SMAppService.mainApp.status == .requiresApproval
            }))
            if !monitor.problem.isEmpty { Text(monitor.problem).font(.caption).foregroundStyle(.orange) }
        }.padding(compact ? 4 : 12).background(.primary.opacity(compact ? 0 : 0.055),in:RoundedRectangle(cornerRadius:12))
    }
    var body: some View {
        let d = monitor.data
        VStack(alignment:.leading,spacing:13) {
            HStack(spacing:9) {
                Image(nsImage: NSImage(named:"Logo") ?? NSApp.applicationIconImage).resizable().interpolation(.high).frame(width:34,height:34).accessibilityHidden(true)
                VStack(alignment:.leading,spacing:1) {
                    Text(compact ? "CellBar" : "CellBar Settings").font(.headline)
                    Text(d.active ? (d.device.isEmpty ? "Personal Hotspot" : d.device) : "Waiting for hotspot")
                        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                Button { monitor.refresh() } label: {
                    Image(systemName:"arrow.clockwise").frame(width:26,height:26).background(.primary.opacity(0.07),in:Circle())
                }.buttonStyle(.plain).help("Refresh readings").accessibilityLabel("Refresh")
            }
            if compact {
                VStack(alignment:.leading,spacing:10) {
                    HStack(alignment:.center,spacing:12) {
                        HStack(alignment:.bottom,spacing:3) {
                            ForEach(0..<4,id: \.self) { n in
                                RoundedRectangle(cornerRadius:2)
                                    .fill(n < (d.bars ?? 0) ? Color.accentColor : Color.primary.opacity(0.14))
                                    .frame(width:6,height:CGFloat(8+n*6))
                            }
                        }.accessibilityHidden(true)
                        Text(d.bars.map { "\($0) of 4 bars" } ?? "Unavailable").font(.headline)
                        Spacer()
                        if let network = d.radio {
                            Text(network).font(.system(size:17,weight:.semibold,design:.rounded))
                        }
                    }
                    if battery, let level = d.signal.battery {
                        Label("iPhone battery  \(level)%", systemImage:"battery.100")
                    }
                    if let since = d.observedSince {
                        TimelineView(.periodic(from: since, by: 1)) { tick in
                            Text("Hotspot reading · first seen " + relativeAge(tick.date.timeIntervalSince(since)))
                                .font(.caption).monospacedDigit().foregroundStyle(.secondary)
                        }.help("When CellBar first saw these cached values during this connection. The phone’s measurement time is unknown.")
                    }
                }.padding(13).background(.primary.opacity(0.055),in:RoundedRectangle(cornerRadius:13))
                options
                Divider()
                HStack {
                    Button(action:show) {
                        Label("CellBar Settings…",systemImage:"gearshape").frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle())
                    }.buttonStyle(.plain).keyboardShortcut(",",modifiers:.command)
                    Button { NSApp.terminate(nil) } label: { Image(systemName:"power").frame(width:24,height:22) }
                        .buttonStyle(.plain).help("Quit CellBar").accessibilityLabel("Quit CellBar")
                }
            } else {
                options
                DisclosureGroup("Diagnostics") {
                    LabeledContent("Connection",value:monitor.path)
                    LabeledContent("Cellular signal",value:d.bars.map { "\($0) of 4" } ?? "Unavailable")
                    LabeledContent("Network",value:d.radio ?? "Unavailable")
                GroupBox {
                    VStack(alignment:.leading,spacing:8) {
                        LabeledContent("Accessibility",value:monitor.trusted ? "Granted" : "Permission needed")
                        Text("CellBar checks hotspot labels in Control Centre and Wi-Fi Settings. Accessibility grants broader access to your Mac. Readings stay local.").foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                        if !monitor.trusted {
                            Button("Request Accessibility access…") {
                                let opts = ["AXTrustedCheckOptionPrompt":true] as CFDictionary
                                _ = AXIsProcessTrustedWithOptions(opts)
                                monitor.refresh()
                            }.buttonStyle(.borderedProminent)
                        }
                        Divider()
                        if !d.cache.isEmpty {
                            Text("Last tether record · unverified").font(.caption.bold()).foregroundStyle(.orange)
                            Text(d.cache).monospacedDigit()
                            Text("May be stale. Radio codes are not network names.").font(.caption).foregroundStyle(.secondary)
                        }
                        Text("CoreWLAN  ·  " + d.direct)
                        Text("Accessibility  ·  " + (monitor.trusted && d.accessibility == "Permission needed" ? "Checking…" : d.accessibility)).lineLimit(4)
                        Text(monitor.mode + "   ·   Last check " + monitor.time).font(.caption).foregroundStyle(.secondary)
                    }.padding(6)
                }
                }
                Divider()
                HStack {
                    Button("Wi-Fi Settings…") { NSWorkspace.shared.open(URL(string:"x-apple.systempreferences:com.apple.wifi-settings-extension")!) }
                    Spacer()
                    Text("v0.1.0 (8)").font(.caption).foregroundStyle(.secondary)
                    Button("Quit") { NSApp.terminate(nil) }
                }
            }
        }.padding(compact ? 16 : 20).frame(width:compact ? 320 : 440).background(.regularMaterial)
    }
}

final class Delegate: NSObject, NSApplicationDelegate {
    let monitor = Monitor()
    let item = NSStatusBar.system.statusItem(withLength:NSStatusItem.variableLength)
    let pop = NSPopover()
    var window: NSWindow!
    func applicationDidFinishLaunching(_ notification:Notification) {
        item.isVisible = false
        item.button?.target = self
        item.button?.action = #selector(toggle)
        monitor.changed = { [weak self] in self?.update() }
        let panel = Panel(monitor:monitor,show:show)
        window = NSWindow(contentViewController:NSHostingController(rootView:panel))
        window.title = "CellBar Settings"
        window.styleMask = [.titled,.closable,.miniaturizable]
        window.isReleasedWhenClosed = false
        window.center()
        pop.behavior = .transient
        pop.contentViewController = NSHostingController(rootView:Panel(monitor:monitor,compact:true,show:show))
        // Preview the new panel once on the first connected launch.
    }
    func show() {
        pop.performClose(nil)
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps:true)
    }
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool)->Bool { show(); return true }
    @objc func toggle() {
        if pop.isShown { pop.performClose(nil) }
        else if let button = item.button {
            pop.animates = UserDefaults.standard.bool(forKey:"animate")
            pop.show(relativeTo:button.bounds,of:button,preferredEdge:.minY)
        }
    }
    func update() {
        let data = monitor.data
        guard data.active, let bars = data.bars else {
            pop.performClose(nil); item.isVisible = false; return
        }
        let image = NSImage(size:NSSize(width:19,height:15),flipped:false) { _ in
            for i in 0..<4 {
                NSColor.black.withAlphaComponent(i < bars ? 1 : 0.25).setFill()
                NSBezierPath(roundedRect:NSRect(x:CGFloat(i*5),y:1,width:3.5,height:CGFloat(4+i*3)),xRadius:1,yRadius:1).fill()
            }
            return true
        }
        image.isTemplate = true
        item.button?.image = image
        item.button?.imagePosition = .imageLeading
        item.button?.title = UserDefaults.standard.bool(forKey:"radio") ? (data.radio.map{" "+$0} ?? "") : ""
        let details = "CellBar · " + String(bars) + " of 4 bars" + (data.radio.map { " · " + $0 } ?? "") + (data.cached ? " · Cached hotspot reading" : "")
        item.button?.toolTip = details
        item.button?.setAccessibilityLabel(details)
        item.button?.font = .menuBarFont(ofSize: 12)
        item.isVisible = true
        if !UserDefaults.standard.bool(forKey:"previewedBuild8"), let button = item.button {
            UserDefaults.standard.set(true,forKey:"previewedBuild8")
            DispatchQueue.main.async { [weak self] in
                guard let self, self.item.isVisible, !self.pop.isShown else { return }
                self.pop.show(relativeTo:button.bounds,of:button,preferredEdge:.minY)
            }
        }
    }
}
if CommandLine.arguments.contains("--test") {
    precondition(Signal("Signal Strength: 3 of 3 bars").bars == nil)
    precondition(Signal("Cellular signal strength: 0 of 4 bars").bars == 0)
    let s = Signal("Mobile data signal: 3/4 5G Battery: 87%")
    precondition(s.bars == 3 && s.radio == "5G" && s.battery == 87)
    var reading = Reading()
    reading.lastBars = 4
    reading.lastRadio = 8
    precondition(reading.bars == nil && reading.radio == nil)
    reading.active = true
    precondition(reading.bars == 4 && reading.radio == "5G" && reading.cached)
    reading.lastRadio = 5
    reading.lastBars = 5
    precondition(reading.bars == nil && reading.radio == nil)
    for n in 0...4 { reading.lastBars = n; precondition(reading.bars == n) }
    reading.signal = Signal("Cellular signal: 1/4 4G")
    precondition(reading.bars == 1 && reading.radio == "4G" && !reading.cached)
    let now = Date()
    var first = Reading()
    first.active = true
    first.lastBars = 4
    first.timestamp(after: Reading(), now: now)
    var next = first
    next.timestamp(after: first, now: now.addingTimeInterval(5))
    precondition(next.observedSince == now && relativeAge(5) == "5s ago" && relativeAge(60) == "1 min ago")
    next.lastBars = 3
    next.timestamp(after:first, now:now.addingTimeInterval(6))
    precondition(next.observedSince == now.addingTimeInterval(6))
    next.active = false
    next.timestamp(after:first, now:now)
    precondition(next.observedSince == nil)
    var schedule = AutoRefresh()
    for expected in [2,5,5,5,5,5] { precondition(schedule.next(active:true,changed:false) == expected) }
    precondition(schedule.next(active:true,changed:true) == 2)
    precondition(schedule.next(active:false,changed:false) == nil)
    precondition(schedule.next(active:true,changed:false) == 2)
    print("Signal and Auto checks passed")
    exit(0)
}
UserDefaults.standard.register(defaults:["radio":true,"battery":true,"animate":true])
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let delegate = Delegate()
app.delegate = delegate
app.run()

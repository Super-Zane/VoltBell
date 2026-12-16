import Cocoa
import IOKit.ps
import AVFoundation
import UserNotifications

let checking = CommandLine.arguments.contains("--check")
let chinese = Locale.preferredLanguages.first?.hasPrefix("zh") == true
func tr(_ a:String,_ b:String)->String { chinese ? a : b }
let names = [tr("轻度提醒","Early reminder"),tr("电量偏低","Low battery"),tr("建议充电","Connect power soon"),tr("请接通电源","Connect power"),tr("电量严重不足","Critical battery")]
let id = "local.luckysuzhan.VoltBell"
let agent = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/LaunchAgents/\(id).plist")
func battery()->(Int,Bool)? {
    guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
          let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else {return nil}
    for source in list {
        guard let d = IOPSGetPowerSourceDescription(info,source)?.takeUnretainedValue() as? [String:Any],
              d[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
              let n = d[kIOPSCurrentCapacityKey] as? Int, let m = d[kIOPSMaxCapacityKey] as? Int, m>0,
              let state = d[kIOPSPowerSourceStateKey] as? String else {continue}
        var ac = state == kIOPSACPowerValue
        let s = IOServiceGetMatchingService(kIOMainPortDefault,IOServiceMatching("AppleSmartBattery"))
        if s != 0 {
            defer { IOObjectRelease(s) }
            if let external = IORegistryEntryCreateCFProperty(s,"ExternalConnected" as CFString,kCFAllocatorDefault,0)?.takeRetainedValue() as? Bool { ac = external }
        }
        return (100*n/m,ac)
    }
    return nil
}
func label(_ s:String,_ size:CGFloat=13,_ weight:NSFont.Weight = .regular,_ color:NSColor = .labelColor)->NSTextField {
    let v = NSTextField(labelWithString:s)
    v.font = .systemFont(ofSize:size,weight:weight)
    v.textColor = color
    return v
}
func row(_ views:[NSView],_ vertical:Bool=false,_ spacing:CGFloat?=nil,_ alignment:NSLayoutConstraint.Attribute?=nil)->NSStackView {
    let r = NSStackView(views:views); r.orientation = vertical ? .vertical : .horizontal
    r.spacing = spacing ?? (vertical ? 14 : 10)
    r.alignment = alignment ?? (vertical ? .centerX : .centerY)
    return r
}
func mounted(_ w:NSWindow,_ stack:NSStackView,_ padding:NSEdgeInsets = .init(top:24,left:26,bottom:22,right:26)){
    stack.edgeInsets = padding
    w.contentView = stack
    w.setContentSize(NSSize(width:stack.fittingSize.width+48,height:stack.fittingSize.height+24))
    w.center()
    w.isReleasedWhenClosed = false
}
func gauge(_ percent:Int,_ tint:NSColor,_ width:CGFloat)->NSImage {
    NSImage(size:NSSize(width:width,height:width*0.52),flipped:false){ rect in
        let ctx = NSGraphicsContext.current!.cgContext
        ctx.saveGState(); defer { ctx.restoreGState() }
        ctx.scaleBy(x:width/100,y:width/100)
        func path(_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat,_ r:CGFloat)->NSBezierPath {
            NSBezierPath(roundedRect:NSRect(x:x,y:y,width:w,height:h),xRadius:r,yRadius:r)
        }
        tint.setStroke(); tint.setFill()
        let outline = path(3,3,85,46,11); outline.lineWidth = 5; outline.stroke()
        path(93,17,7,18,3).fill()
        tint.withAlphaComponent(0.14).setFill(); path(9,9,73,34,6).fill()
        if percent > 0 { tint.setFill(); path(9,9,max(5,CGFloat(percent)*0.73),34,5).fill() }
        return true
    }
}
func capsuleBattery(_ percent:Int,_ ac:Bool)->NSImage {
    let w: CGFloat = ac ? 34 : 28
    let h: CGFloat = 14
    let img = NSImage(size:NSSize(width:w,height:h),flipped:false) { _ in
        let ctx = NSGraphicsContext.current!.cgContext
        let bodyW: CGFloat = w - 3.5
        let bodyRect = NSRect(x:0.5,y:1,width:bodyW,height:h-2)
        let bodyPath = NSBezierPath(roundedRect:bodyRect,xRadius:3.5,yRadius:3.5)
        // Translucent battery body background
        NSColor.black.withAlphaComponent(0.38).setFill()
        bodyPath.fill()
        // Terminal nub on right
        let nub = NSBezierPath(roundedRect:NSRect(x:bodyW+1.2,y:(h-5)/2,width:2.0,height:5),xRadius:1,yRadius:1)
        NSColor.black.withAlphaComponent(0.48).setFill()
        nub.fill()
        // Filled charge level clipped inside body
        ctx.saveGState()
        bodyPath.addClip()
        let fillW = max(2, bodyW * CGFloat(max(0,min(100,percent))) / 100.0)
        NSColor.black.setFill()
        NSRect(x:bodyRect.minX,y:bodyRect.minY,width:fillW,height:bodyRect.height).fill()
        // Knock out percentage text (+ bolt if AC) cleanly
        ctx.setBlendMode(.destinationOut)
        let text = ac ? "\(percent)⚡" : "\(percent)"
        let fontSize: CGFloat = percent >= 100 ? 7.5 : 8.5
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize:fontSize,weight:.bold),
            .foregroundColor: NSColor.black
        ]
        let s = NSAttributedString(string:text,attributes:attrs)
        let sz = s.size()
        s.draw(at:NSPoint(x:bodyRect.minX + (bodyW - sz.width)/2, y:bodyRect.minY + (bodyRect.height - sz.height)/2 + 0.3))
        ctx.restoreGState()
        return true
    }
    img.isTemplate = true
    return img
}
func card(_ view:NSView,_ padH:CGFloat=18,_ padV:CGFloat=14,_ radius:CGFloat=14)->NSBox {
    let box = NSBox(); box.boxType = .custom; box.titlePosition = .noTitle
    box.borderWidth = 1; box.borderColor = NSColor.separatorColor.withAlphaComponent(0.55)
    box.cornerRadius = radius
    box.fillColor = NSColor.controlBackgroundColor.withAlphaComponent(0.72)
    box.contentViewMargins = NSSize(width:padH,height:padV)
    box.contentView = view
    box.widthAnchor.constraint(equalTo: view.widthAnchor,constant:padH*2+2).isActive = true
    box.heightAnchor.constraint(equalTo: view.heightAnchor,constant:padV*2+2).isActive = true
    return box
}
func pill(_ view:NSView,_ tint:NSColor = .controlBackgroundColor)->NSBox {
    let box = NSBox(); box.boxType = .custom; box.titlePosition = .noTitle
    box.borderWidth = 1; box.borderColor = NSColor.separatorColor.withAlphaComponent(0.45)
    box.cornerRadius = 12
    box.fillColor = tint
    box.contentViewMargins = NSSize(width:12,height:7)
    box.contentView = view
    box.widthAnchor.constraint(equalTo: view.widthAnchor,constant:26).isActive = true
    box.heightAnchor.constraint(equalTo: view.heightAnchor,constant:16).isActive = true
    return box
}
class App:NSObject,NSApplicationDelegate,UNUserNotificationCenterDelegate,NSMenuDelegate {
    let bar = NSStatusBar.system.statusItem(withLength:NSStatusItem.variableLength)
    let menu = NSMenu()
    let live = NSImageView()
    let palette:[NSColor] = [.systemTeal,.systemBlue,.systemIndigo,.systemOrange,.systemRed]
    let panel = NSPanel(contentRect:.zero,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
    let panelGlass = NSVisualEffectView()
    let icon = NSImageView()
    let value = label("",30,.bold)
    let title = label("",15,.semibold)
    let subtitle = label("",12,.regular,.secondaryLabelColor)
    let prefs = NSWindow(contentRect:.zero,styleMask:[.titled,.closable,.fullSizeContentView],backing:.buffered,defer:false)
    var mute:NSButton!, simLabel = label(""), auth = label("",11,.medium,.secondaryLabelColor)
    var opts = Options(), cycle = Cycle(), real = Cycle()
    var sim:(Int,Bool)?, last:(Int,Bool)?, player:AVAudioPlayer?, timer:Timer?
    var source:CFRunLoopSource?, sleeping = false
    let defaults = UserDefaults(suiteName:id)!
    func button(_ s:String,_ action:Selector,_ tag:Int=0,_ symbol:String?=nil)->NSButton {
        let b = NSButton(title:s,target:self,action:action)
        b.tag = tag
        b.bezelStyle = .rounded
        if let symbol, let img = NSImage(systemSymbolName:symbol,accessibilityDescription:nil) {
            b.image = img
            b.imagePosition = .imageLeading
        }
        return b
    }
    func ensureStatusItemVisible() {
        bar.autosaveName = "VoltBellStatusItem"
        bar.behavior = []
        bar.isVisible = true
        bar.menu = menu
    }
    func cornerMask(_ radius: CGFloat) -> NSImage {
        let size = radius * 2 + 2
        let img = NSImage(size: NSSize(width: size, height: size), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            return true
        }
        img.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        img.resizingMode = .stretch
        return img
    }
    var panelCorner: String { opts.corner ?? "bottomRight" }
    var menuIconStyle: String { opts.menuIcon ?? "charger" }
    func positionPanel() {
        let screen = NSScreen.main ?? NSScreen.screens.first
        guard let visible = screen?.visibleFrame else { return }
        let margin: CGFloat = 16
        let x: CGFloat
        let y: CGFloat
        switch panelCorner {
        case "topLeft":
            x = visible.minX + margin
            y = visible.maxY - panel.frame.height - margin
        case "topRight":
            x = visible.maxX - panel.frame.width - margin
            y = visible.maxY - panel.frame.height - margin
        case "bottomLeft":
            x = visible.minX + margin
            y = visible.minY + margin
        default: // bottomRight
            x = visible.maxX - panel.frame.width - margin
            y = visible.minY + margin
        }
        panel.setFrameOrigin(NSPoint(x: x, y: y))
    }
    func save(){
        guard !checking else{return}
        defaults.set(try? JSONEncoder().encode(sim == nil ? cycle : real),forKey:"cycle")
        defaults.set(try? JSONEncoder().encode(opts),forKey:"options")
    }
    func applicationDidFinishLaunching(_ notification:Notification){
        if checking { test(); exit(0) }
        if NSRunningApplication.runningApplications(withBundleIdentifier:Bundle.main.bundleIdentifier!).count > 1 { exit(0) }
        let decoder = JSONDecoder()
        opts = (try? decoder.decode(Options.self,from:defaults.data(forKey:"options") ?? Data())) ?? Options()
        cycle = (try? decoder.decode(Cycle.self,from:defaults.data(forKey:"cycle") ?? Data())) ?? Cycle()
        if opts.tones?.contains("Ocean-power-unplug") == true { opts.tones = selections; save() }
        menu.delegate = self
        ensureStatusItemVisible()
        if !CommandLine.arguments.contains("--background") { settings() }
        buildPanel()
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        func status() {
            center.getNotificationSettings { s in
                self.defaults.set(s.authorizationStatus.rawValue,forKey:"notificationStatus")
            }
        }
        status()
        center.requestAuthorization(options:[.alert]) { _,_ in status(); DispatchQueue.main.async { self.check() } }
        source = IOPSNotificationCreateRunLoopSource({ _ in app.check() },nil)?.takeRetainedValue()
        if let source { CFRunLoopAddSource(CFRunLoopGetMain(),source,.commonModes) }
        let nc = NSWorkspace.shared.notificationCenter
        nc.addObserver(self,selector:#selector(wake),name:NSWorkspace.didWakeNotification,object:nil)
        nc.addObserver(self,selector:#selector(sleepNow),name:NSWorkspace.willSleepNotification,object:nil)
        check()
    }
    func userNotificationCenter(_ center:UNUserNotificationCenter,willPresent notification:UNNotification,withCompletionHandler done:@escaping (UNNotificationPresentationOptions)->Void){ done([.banner,.list]) }
    @objc func sleepNow(){ sleeping = true; timer?.invalidate(); player?.stop(); save() }
    @objc func wake(){ sleeping = false; ensureStatusItemVisible(); check() }
    func play(_ i:Int){
        player?.stop()
        let key = selections[i]
        player = Library.tones.first(where:{$0.key == key})?.load() ?? (try? AVAudioPlayer(data:wave(i)))
        player?.volume = Float(opts.volumes[i])/100
        if !checking { let ok = player?.play() ?? false; if sim != nil { defaults.set("level=\(i) playing=\(ok) panel=\(panel.isVisible)",forKey:"lastPreview")
            if sequence != nil {
                var log = defaults.stringArray(forKey:"demoLog") ?? []
                log.append("\(sim!.0)% \(player?.url?.lastPathComponent ?? "fallback") playing=\(ok) volume=\(opts.volumes[i]) panel=\(panel.isVisible)")
                defaults.set(log,forKey:"demoLog")
            } } }
    }
    var edge = PowerEdge()
    @objc func check(){
        guard !sleeping else{return}
        ensureStatusItemVisible()
        timer?.invalidate()
        var delay = 90.0
        defer {
            if !checking {
                let t = Timer(timeInterval:delay,repeats:false){ [weak self] _ in self?.check() }
                t.tolerance = delay >= 90 ? 4 : 0.1
                RunLoop.main.add(t,forMode:.common); timer = t
            }
        }
        let physical = checking ? nil : battery()
        let disconnected = physical.map { edge.observe($0.1) } ?? false
        if sim != nil && physical?.1 == true { real = Cycle() }
        guard let reading = sim ?? physical else { delay = 5; return }
        let (p,ac) = reading, now = Date().timeIntervalSince1970
        let old = cycle
        let (notice,tone) = cycle.update(p,ac,opts,now)
        let warn = cycle.warning
        if ac && last?.1 != true {
            player?.stop()
            if !checking && sim == nil { UNUserNotificationCenter.current().removeAllDeliveredNotifications() }
        }
        if !checking && sim == nil && (last?.0 != p || last?.1 != ac) {
            defaults.set(ProcessInfo.processInfo.processIdentifier,forKey:"readingPID")
            defaults.set("\(p)% AC=\(ac) events=\(source != nil)",forKey:"lastReading")
        }
        if !checking { defaults.set(sim != nil,forKey:"simulating") }
        last = reading
        let prefix = sim == nil ? "" : tr("模拟 ","Test ")
        let color:NSColor = warn == 4 ? .systemRed : .systemOrange
        switch menuIconStyle {
        case "capsule":
            bar.button?.image = capsuleBattery(p, ac)
            bar.button?.imagePosition = .imageLeading
            bar.button?.contentTintColor = warn >= 3 ? color : nil
            bar.button?.font = .monospacedDigitSystemFont(ofSize:12,weight:.semibold)
            bar.button?.title = prefix.isEmpty ? (warn >= 3 ? " !" : "") : " " + prefix
        case "bolt":
            bar.button?.image = NSImage(systemSymbolName: ac ? "bolt.fill" : "bolt", accessibilityDescription:"VoltBell")
            bar.button?.imagePosition = .imageLeading
            bar.button?.contentTintColor = warn >= 3 ? color : nil
            bar.button?.font = .monospacedDigitSystemFont(ofSize:12,weight:warn >= 3 ? .semibold : .regular)
            bar.button?.title = " " + prefix + (warn >= 3 ? "! \(p)%" : "\(p)%")
        case "bell":
            bar.button?.image = NSImage(systemSymbolName: warn >= 3 ? "bell.badge.fill" : "bell.fill", accessibilityDescription:"VoltBell")
            bar.button?.imagePosition = .imageLeading
            bar.button?.contentTintColor = warn >= 3 ? color : nil
            bar.button?.font = .monospacedDigitSystemFont(ofSize:12,weight:warn >= 3 ? .semibold : .regular)
            bar.button?.title = " " + prefix + (warn >= 3 ? "! \(p)%" : "\(p)%")
        default: // charger
            bar.button?.image = NSImage(systemSymbolName: ac ? "powerplug.fill" : "powerplug", accessibilityDescription:"VoltBell")
            bar.button?.imagePosition = .imageLeading
            bar.button?.contentTintColor = warn >= 3 ? color : nil
            bar.button?.font = .monospacedDigitSystemFont(ofSize:12,weight:warn >= 3 ? .semibold : .regular)
            bar.button?.title = " " + prefix + (warn >= 3 ? "! \(p)%" : "\(p)%")
        }
        bar.button?.toolTip = "\(p)% " + (ac ? tr("外接电源","External power") : tr("电池供电","On battery"))
        live.image = gauge(p,ac ? .systemGreen : warn >= 3 ? color : .systemTeal,40)
        simLabel.stringValue = prefix + (bar.button?.toolTip ?? "")
        if warn >= 3 && opts.visual && !cycle.hidden {
            title.stringValue = prefix + names[warn]
            subtitle.stringValue = warn == 4
                ? tr("电量极低，请立即接通电源","Critically low — plug in immediately")
                : tr("电量偏低，建议尽快接通电源","Battery is running low")
            value.stringValue = "\(p)%"; value.textColor = color
            icon.image = gauge(p,color,58)
            panelGlass.layer?.borderColor = color.withAlphaComponent(0.45).cgColor
            mute.title = muteText
            mute.image = NSImage(systemSymbolName: cycle.quiet ? "speaker.wave.2.fill" : "speaker.slash.fill", accessibilityDescription: nil)
            if !panel.isVisible {
                positionPanel()
                panel.orderFrontRegardless()
                panel.invalidateShadow()
            }
        } else { panel.orderOut(nil) }
        if let notice, !checking {
            let content = UNMutableNotificationContent()
            content.title = prefix + names[notice]
            let thumbnail = NSImage(size:NSSize(width:124,height:124),flipped:false) { _ in
                gauge(p,self.palette[notice],112).draw(at:NSPoint(x:6,y:33),from:.zero,operation:.sourceOver,fraction:1)
                return true
            }
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("VoltBell-\(UUID().uuidString).png")
            if let tiff = thumbnail.tiffRepresentation, let png = NSBitmapImageRep(data:tiff)?.representation(using:.png,properties:[:]),
               (try? png.write(to:url)) != nil, let attachment = try? UNNotificationAttachment(identifier:"battery",url:url) {
                content.attachments = [attachment]
            }
            content.body = tr("电池剩余 ","Battery remaining ") + "\(p)%"
            UNUserNotificationCenter.current().add(.init(identifier:sim == nil ? "battery" : "simulation",content:content,trigger:nil)) { error in
                try? FileManager.default.removeItem(at:url)
                self.defaults.set(error?.localizedDescription ?? "accepted attachments=\(content.attachments.count)",forKey:"delivery")
            }
        }
        let unplugPlayed = disconnected && playDisconnect()
        if !unplugPlayed, let tone { play(tone) }
        if warn >= 3 && opts.sound && !cycle.quiet && opts.seconds[warn-3] > 0 { delay = min(delay,max(0.2,cycle.next-now)) }
        if old.next != cycle.next || old.reached != cycle.reached || old.warning != warn || (ac && (old.quiet || old.hidden)) || sim != nil { save() }
    }
    var muteText:String { cycle.quiet ? tr("恢复本轮声音","Resume sound") : tr("本轮静音","Mute this cycle") }
    func buildPanel(){
        panel.isFloatingPanel = true; panel.level = .floating; panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary,.ignoresCycle]
        panel.isOpaque = false; panel.backgroundColor = .clear; panel.hasShadow = true
        panel.isMovableByWindowBackground = true; panel.isReleasedWhenClosed = false
        panelGlass.material = .hudWindow
        panelGlass.blendingMode = .behindWindow
        panelGlass.state = .active
        panelGlass.maskImage = cornerMask(18)
        panelGlass.wantsLayer = true
        panelGlass.layer?.cornerRadius = 18
        panelGlass.layer?.masksToBounds = true
        panelGlass.layer?.borderWidth = 1.5
        panelGlass.layer?.borderColor = NSColor.systemOrange.withAlphaComponent(0.45).cgColor

        value.font = .monospacedDigitSystemFont(ofSize:28,weight:.bold)
        icon.image = gauge(20,.systemOrange,58)
        mute = button(muteText,#selector(toggle),0,"speaker.slash.fill")
        let hideBtn = button(tr("收至菜单栏","Minimize"),#selector(hide),0,"menubar.arrow.up.rectangle")

        let textCol = row([title,subtitle],true,3,.leading)
        let topRow = row([icon,textCol,NSView(),value],false,12,.centerY)
        let sep = NSBox(); sep.boxType = .separator
        let btnRow = row([mute!,hideBtn],false,10,.centerY)
        let content = row([topRow,sep,btnRow],true,12,.centerX)
        content.translatesAutoresizingMaskIntoConstraints = false
        content.edgeInsets = .init(top:16,left:18,bottom:14,right:18)
        panelGlass.subviews.forEach { $0.removeFromSuperview() }
        panelGlass.addSubview(content)
        NSLayoutConstraint.activate([
            content.leadingAnchor.constraint(equalTo: panelGlass.leadingAnchor),
            content.trailingAnchor.constraint(equalTo: panelGlass.trailingAnchor),
            content.topAnchor.constraint(equalTo: panelGlass.topAnchor),
            content.bottomAnchor.constraint(equalTo: panelGlass.bottomAnchor),
            topRow.widthAnchor.constraint(equalTo: content.widthAnchor, constant: -36),
            sep.widthAnchor.constraint(equalTo: content.widthAnchor, constant: -36)
        ])
        panel.contentView = panelGlass
        panel.setContentSize(.init(width:340,height:132))
        positionPanel()
        panel.invalidateShadow()
    }
    @objc func toggle(){
        cycle.quiet.toggle(); player?.stop(); save(); check()
    }
    @objc func hide(){ cycle.hidden = true; save(); check() }
    @objc func show(){ cycle.hidden = false; save(); check() }
    @objc func quit(){ save(); NSApp.terminate(nil) }
    func menuNeedsUpdate(_ menu:NSMenu){
        menu.removeAllItems()
        func add(_ s:String,_ a:Selector?){
            let item = menu.addItem(withTitle:s,action:a,keyEquivalent:""); item.target = self
        }
        add(simLabel.stringValue,nil)
        if cycle.warning >= 3 && opts.visual { add(cycle.hidden ? tr("显示警告","Show warning") : tr("收至菜单栏","Minimize"),cycle.hidden ? #selector(show) : #selector(hide)) }
        if last?.1 == false { add(muteText,#selector(toggle)) }
        if sim != nil { add(tr("结束模拟","End simulation"),#selector(end)) }
        menu.addItem(.separator())
        add(tr("设置…","Settings…"),#selector(settings)); add(tr("退出 VoltBell","Quit VoltBell"),#selector(quit))
    }
    @objc func preview(_ b:NSButton){ play(b.tag) }
    func applicationShouldHandleReopen(_ sender:NSApplication, hasVisibleWindows flag:Bool)->Bool {
        settings(); return true
    }
    var sequence:Timer?
    @objc func demo(){
        sequence?.invalidate()
        defaults.removeObject(forKey:"demoLog")
        trigger(5)
        var step = 0
        let t = Timer(timeInterval:6,repeats:true) { [weak self] t in
            guard let self else { t.invalidate(); return }
            if step == 5 { self.end(); return }
            self.trigger(step)
            step += 1
        }
        sequence = t
        RunLoop.main.add(t,forMode:.common)
        t.fire()
    }
    @objc func simulate(_ b:NSButton){
        sequence?.invalidate()
        trigger(b.tag)
    }
    func trigger(_ i:Int){
        if sim == nil { real = cycle; cycle = Cycle() }
        if i == 5 { cycle = Cycle() }
        sim = (i >= 5 ? 100 : opts.levels[i] - (i>=3 ? 1 : 0),i == 6)
        check()
    }
    @objc func end(){
        sequence?.invalidate(); sequence = nil
        if sim != nil { sim = nil; cycle = real; player?.stop(); last = nil
            if !checking { UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers:["simulation"]) }
            check()
        }
    }
    @objc func chooseCorner(_ sender:NSPopUpButton) {
        guard let key = sender.selectedItem?.representedObject as? String else { return }
        opts.corner = key
        save()
        if panel.isVisible { positionPanel() }
    }
    @objc func chooseMenuIcon(_ sender:NSPopUpButton) {
        guard let key = sender.selectedItem?.representedObject as? String else { return }
        opts.menuIcon = key
        save()
        check()
    }
    @objc func volume(_ b:NSSlider){ opts.volumes[b.tag] = b.integerValue; b.toolTip = "\(b.integerValue)%"; save() }
    @objc func change(_ b:NSButton){
        switch b.tag {
        case 4:
            opts.unplugSound = b.state == .on
            if b.state == .off && player?.url?.lastPathComponent == "Ocean-power-unplug.wav" { player?.stop() }
        case 0: opts.sound = b.state == .on; player?.stop()
        case 1: opts.visual = b.state == .on
        case 2:
            do {
                if b.state == .on {
                    let dict:[String:Any] = [
                        "Label":id,
                        "ProgramArguments":[Bundle.main.executablePath!,"--background"],
                        "RunAtLoad":true,
                        "KeepAlive":["SuccessfulExit":false]
                    ]
                    try PropertyListSerialization.data(fromPropertyList:dict,format:.xml,options:0).write(to:agent,options:.atomic)
                } else { try FileManager.default.removeItem(at:agent) }
            } catch { b.state = b.state == .on ? .off : .on; NSAlert(error:error).runModal() }
        default: opts = Options(); cycle.warning = -1; cycle.next = 0; settings()
        }
        save(); check()
    }
    var fields = [NSTextField]()
    @objc func intervalChanged(_ sender:NSComboBox) {
        guard let v = parseInterval(sender.stringValue), (0...1).contains(sender.tag) else { return }
        opts.seconds[sender.tag] = v
        sender.stringValue = v == 0 ? tr("仅一次","Once") : String(v)
        cycle.warning = -1
        cycle.next = v > 0 ? Date().timeIntervalSince1970 + Double(v) : 1e15
        save(); check()
    }
    func parseInterval(_ raw:String)->Int? {
        let s = raw.trimmingCharacters(in:.whitespacesAndNewlines)
        if s.isEmpty || s == "0" || s == "仅一次" || s.lowercased() == "once" { return 0 }
        guard let v = Int(s), (1...3600).contains(v) else { return nil }
        return v
    }
    @objc func apply(){
        let levels = fields.prefix(5).map{$0.integerValue}
        let intervals = fields.suffix(2).compactMap{parseInterval($0.stringValue)}
        guard levels[0] <= 99, levels[4] >= 1, (1...4).allSatisfy({levels[$0-1]>levels[$0]}), levels[3]-levels[4]>=2,
              intervals.count == 2 else {
            let alert = NSAlert(); alert.messageText = tr("阈值须从 99 到 1 递减，末两档至少相差 2。间隔为 1–3600 秒，或输入 0 / 仅一次。","Use descending levels 99–1, last two separated by ≥2. Intervals 1–3600 s, or 0 / Once."); alert.runModal(); return
        }
        opts.levels = levels; opts.seconds = intervals
        let idx = last.map{$0.0 < levels[4]} == true ? 1 : 0
        cycle.warning = -1
        cycle.next = opts.seconds[idx] > 0 ? Date().timeIntervalSince1970 + Double(opts.seconds[idx]) : 1e15
        save(); check(); settings()
    }
    @objc func permissions(){
        NSWorkspace.shared.open(URL(string:"x-apple.systempreferences:com.apple.Notifications-Settings.extension")!)
    }
    @objc func settings(){
        prefs.title = tr("VoltBell 设置","VoltBell Settings")
        prefs.titlebarAppearsTransparent = true
        prefs.titleVisibility = .hidden
        prefs.backgroundColor = .windowBackgroundColor
        fields = opts.levels.map { n in
            let f = NSTextField(string:String(n))
            f.alignment = .center
            f.font = .monospacedDigitSystemFont(ofSize:13,weight:.medium)
            f.bezelStyle = .roundedBezel
            f.widthAnchor.constraint(equalToConstant:48).isActive = true
            return f
        } + opts.seconds.enumerated().map { idx, n in
            let f = NSComboBox()
            f.tag = idx
            f.isEditable = true
            f.completes = false
            f.usesDataSource = false
            f.addItems(withObjectValues: [tr("仅一次","Once"), "15", "30", "60", "120", "300"])
            f.stringValue = n == 0 ? tr("仅一次","Once") : String(n)
            f.alignment = .center
            f.font = .monospacedDigitSystemFont(ofSize:12,weight:.medium)
            f.placeholderString = tr("仅一次","Once")
            f.toolTip = tr("下拉选择「仅一次」或常用秒数，也可手动输入 1–3600 秒","Pick Once or a preset, or type 1–3600 s")
            f.target = self
            f.action = #selector(intervalChanged)
            f.widthAnchor.constraint(equalToConstant:84).isActive = true
            return f
        }
        func box(_ s:String,_ on:Bool,_ i:Int)->NSButton {
            let b = NSButton(checkboxWithTitle:s,target:self,action:#selector(change)); b.state = on ? .on : .off; b.tag = i; return b
        }
        let grid = NSGridView()
        grid.columnSpacing = 16; grid.rowSpacing = 14; grid.yPlacement = .center
        grid.addRow(with:[tr("提醒级别","Alert"),tr("阈值","Level"),tr("间隔（秒）","Repeat"),tr("提示音","Sound"),tr("音量","Volume"),"",""].map{label($0,11,.semibold,.secondaryLabelColor)})
        for i in 0..<5 {
            let slider = NSSlider(value:Double(opts.volumes[i]),minValue:0,maxValue:100,target:self,action:#selector(volume))
            slider.tag = i; slider.widthAnchor.constraint(equalToConstant:104).isActive = true
            let name = label(names[i],13,i>=3 ? .semibold : .regular, i>=3 ? (i==3 ? .systemOrange : .systemRed) : .labelColor)
            let mark = NSImageView(); mark.image = gauge(opts.levels[i],palette[i],28)
            let previewButton = button(tr("试听","Play"),#selector(preview),i,"play.fill")
            previewButton.contentTintColor = palette[i]
            let testButton = button(tr("模拟","Test"),#selector(simulate),i)
            let cmp = label(i<3 ? "≤":"<",12,.medium,.secondaryLabelColor)
            let repeatCell: NSView = i<3 ? label(tr("仅一次","Once"),12,.regular,.secondaryLabelColor) : fields[i+2]
            grid.addRow(with:[row([mark,name],false,8),row([cmp,fields[i]],false,5),repeatCell,picker(i),slider,previewButton,testButton])
        }
        let logo = NSImageView()
        logo.image = NSImage(contentsOfFile:Bundle.main.path(forResource:"VoltBell",ofType:"icns") ?? "")
        logo.imageScaling = .scaleProportionallyUpOrDown
        logo.widthAnchor.constraint(equalToConstant:48).isActive = true
        logo.heightAnchor.constraint(equalToConstant:48).isActive = true
        let versionBadge = label("v1.14",11,.semibold,.secondaryLabelColor)
        let titleStack = row([row([label("VoltBell",22,.bold),versionBadge],false,8,.lastBaseline),label(tr("电池电量守护与分档提醒","Smart battery monitor & alerts"),12,.regular,.secondaryLabelColor)],true,2,.leading)
        simLabel.font = .monospacedDigitSystemFont(ofSize:13,weight:.semibold)
        let statusPill = pill(row([live,simLabel],false,8))
        let header = row([logo,titleStack,NSView(),statusPill],false,12,.centerY)

        let cornerPicker = NSPopUpButton(frame:.zero,pullsDown:false)
        for (key, caption) in [
            ("bottomRight", tr("右下角","Bottom Right")),
            ("topRight", tr("右上角","Top Right")),
            ("topLeft", tr("左上角","Top Left")),
            ("bottomLeft", tr("左下角","Bottom Left"))
        ] {
            let item = NSMenuItem(title:caption,action:nil,keyEquivalent:"")
            item.representedObject = key
            cornerPicker.menu?.addItem(item)
        }
        if let item = cornerPicker.itemArray.first(where:{$0.representedObject as? String == panelCorner}) {
            cornerPicker.select(item)
        }
        cornerPicker.target = self; cornerPicker.action = #selector(chooseCorner)

        let iconPicker = NSPopUpButton(frame:.zero,pullsDown:false)
        for (key, caption) in [
            ("charger", tr("充电器","Charger")),
            ("capsule", tr("胶囊电池","Capsule battery")),
            ("bolt", tr("闪电","Bolt")),
            ("bell", tr("铃铛","Bell"))
        ] {
            let item = NSMenuItem(title:caption,action:nil,keyEquivalent:"")
            item.representedObject = key
            iconPicker.menu?.addItem(item)
        }
        if let item = iconPicker.itemArray.first(where:{$0.representedObject as? String == menuIconStyle}) {
            iconPicker.select(item)
        }
        iconPicker.target = self; iconPicker.action = #selector(chooseMenuIcon)

        let togglesRow1 = row([
            box(tr("声音提醒","Sound"),opts.sound,0),
            box(tr("视觉提醒","Visuals"),opts.visual,1),
            box(tr("拔电提示音","Unplug sound"),opts.unplugSound == true,4),
            box(tr("登录时启动","Open at login"),FileManager.default.fileExists(atPath:agent.path),2)
        ],false,20)
        let togglesRow2 = row([
            label(tr("浮窗位置","Alert corner"),12,.medium,.secondaryLabelColor),
            cornerPicker,
            NSView(),
            label(tr("菜单栏图标","Menu bar icon"),12,.medium,.secondaryLabelColor),
            iconPicker
        ],false,10)
        let togglesCard = card(row([togglesRow1,togglesRow2],true,10,.leading),18,12,12)

        let group = card(grid,18,16,14)
        let applyButton = button(tr("应用阈值和间隔","Apply levels & intervals"),#selector(apply),0,"checkmark.circle.fill")
        applyButton.keyEquivalent = "\r"
        applyButton.bezelColor = .controlAccentColor
        let actionRow = row([button(tr("恢复默认参数","Reset defaults"),#selector(change),3,"arrow.counterclockwise"),NSView(),applyButton],false,10)

        let simCard = card(row([
            label(tr("模拟测试","Simulation"),12,.semibold,.secondaryLabelColor),
            NSView(),
            button(tr("五档演示","Demo all"),#selector(demo),0,"sparkles"),
            button(tr("正常电量","New cycle"),#selector(simulate),5),
            button(tr("模拟接电","Test AC"),#selector(simulate),6),
            button(tr("结束模拟","End test"),#selector(end))
        ],false,8),16,10,12)

        let footerRow = row([
            auth,
            NSView(),
            button(tr("通知设置…","Notifications…"),#selector(permissions),0,"bell.badge"),
            button(tr("退出 VoltBell","Quit VoltBell"),#selector(quit),0,"power")
        ],false,10)

        let stack = row([header,togglesCard,group,actionRow,simCard,footerRow],true,14,.centerX)
        header.widthAnchor.constraint(equalTo:group.widthAnchor).isActive = true
        togglesCard.widthAnchor.constraint(equalTo:group.widthAnchor).isActive = true
        actionRow.widthAnchor.constraint(equalTo:group.widthAnchor).isActive = true
        simCard.widthAnchor.constraint(equalTo:group.widthAnchor).isActive = true
        footerRow.widthAnchor.constraint(equalTo:group.widthAnchor).isActive = true

        prefs.initialFirstResponder = grid
        mounted(prefs,stack,.init(top:34,left:24,bottom:20,right:24))
        prefs.makeFirstResponder(nil)
        if !checking {
            UNUserNotificationCenter.current().getNotificationSettings { s in DispatchQueue.main.async {
                let ok = s.authorizationStatus == .authorized
                self.auth.stringValue = ok ? tr("● 系统通知已允许","● Notifications allowed") : tr("● 请在系统设置中允许 VoltBell 通知","● Allow VoltBell in System Settings")
                self.auth.textColor = ok ? .systemGreen : .systemOrange
            }}
            NSApp.activate(ignoringOtherApps:true); prefs.makeKeyAndOrderFront(nil); prefs.makeFirstResponder(nil)
        }
    }
    func test(){
        var c = Cycle()
        func feed(_ n:Int,_ t:Double,_ ac:Bool=false)->(Int?,Int?){ c.update(n,ac,opts,t) }
        precondition(feed(80,0) == (nil,nil))
        for i in 0..<3 {
            let n = opts.levels[i]
            precondition(feed(n,1) == (i,i))
            _ = feed(n+1,2); precondition(feed(n,3) == (nil,nil))
        }
        precondition(feed(20,4).1 == nil && feed(19,5).1 == 3)
        _ = feed(20,6); precondition(feed(19,64).1 == nil && feed(19,65).1 == 3)
        c.quiet = true
        c = try! JSONDecoder().decode(Cycle.self,from:JSONEncoder().encode(c))
        precondition(feed(9,70).1 == nil && c.warning == 4 && c.quiet)
        c.quiet = false
        precondition(feed(10,84).1 == nil && feed(9,85).1 == 4)
        c.quiet = true; _ = feed(9,86,true); precondition(!c.quiet && c.reached == -1)
        precondition(feed(29,87) == (2,2) && feed(40,88).0 == nil)
        var onceOpts = opts; onceOpts.seconds = [0,0]
        var onceCycle = Cycle()
        precondition(onceCycle.update(19,false,onceOpts,10).tone == 3)
        precondition(onceCycle.update(19,false,onceOpts,500).tone == nil)
        precondition(onceCycle.update(9,false,onceOpts,600).tone == 4)
        precondition(onceCycle.update(9,false,onceOpts,1200).tone == nil)
        precondition(parseInterval("0") == 0 && parseInterval("") == 0 && parseInterval("仅一次") == 0 && parseInterval("Once") == 0 && parseInterval("60") == 60 && parseInterval("-1") == nil)
        buildPanel(); settings(); settings()
        sim = (80,false); check(); sleepNow(); sim = (9,false); wake()
        precondition(bar.isVisible)
        precondition(panel.isVisible && cycle.warning == 4 && cycle.reached == 4)
        if let visible = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame {
            precondition(abs(panel.frame.maxX - (visible.maxX - 16)) < 2)
            precondition(abs(panel.frame.minY - (visible.minY + 16)) < 2)
        }
        hide(); precondition(!panel.isVisible); show(); toggle(); precondition(cycle.quiet && panel.isVisible)
        sim = (9,true); check(); precondition(!panel.isVisible && !cycle.quiet)
        for i in 0..<5 { play(i); precondition(player?.url?.lastPathComponent == Library.original[i]+".wav") }
        opts.tones = ["Ocean-0","Ocean-deleted","Ocean-2","Ocean-3","Ocean-4"]
        precondition(selections == Library.original)
        opts.tones = nil
        testSounds()
        print("PASS levels, bounce, cadence, mute, Codable, AC, skipped levels, panel(top-right), persistent menubar, sleep/wake handlers, settings, 5 audio decodes",battery() as Any)
    }
}
if CommandLine.arguments.count == 3 {
    let file = URL(fileURLWithPath:CommandLine.arguments[2])
    if CommandLine.arguments[1] == "--write-cycle" {
        var c = Cycle()
        _ = c.update(19,false,Options(),1)
        c.quiet = true; c.hidden = true
        try JSONEncoder().encode(c).write(to:file,options:.withoutOverwriting)
        exit(0)
    }
    if CommandLine.arguments[1] == "--read-cycle" {
        var c = try JSONDecoder().decode(Cycle.self,from:Data(contentsOf:file))
        precondition(c.quiet && c.hidden && c.reached == 3)
        precondition(c.update(9,false,Options(),70).tone == nil && c.warning == 4 && !c.hidden)
        print("PASS cross-process cycle persistence")
        exit(0)
    }
}
let application = NSApplication.shared
let app = App()
application.delegate = app
application.run()

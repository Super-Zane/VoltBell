import Cocoa
import AVFoundation

struct Tone {
    let group:String
    let key:String
    let title:String
    let url:URL?
    let synth:Int?
    func load() -> AVAudioPlayer? {
        if let synth { return try? AVAudioPlayer(data:wave(synth)) }
        guard let url else {return nil}
        return try? AVAudioPlayer(contentsOf:url)
    }
}
enum Library {
    static let original = ["Desk-dialog-warning","Desk-dialog-warning","Desk-dialog-warning","Ocean-dialog-warning","Ocean-Battery-Caution"]
    static let tones:[Tone] = {
        var list = [Tone]()
        func add(_ group:String,_ key:String,_ name:String) {
            list.append(Tone(group:group,key:key,title:name,url:Bundle.main.url(forResource:key,withExtension:"wav"),synth:nil))
        }
        let battery = tr("低电量与电源","Battery & power")
        add(battery,"Ocean-Battery-Caution",tr("Ocean · 低电量","Ocean · Caution"))
        add(battery,"Ocean-1",tr("Ocean · 极低电量","Ocean · Low"))

        add(battery,"Ocean-dialog-warning",tr("Ocean · 警告","Ocean · Warning"))
        add(battery,"Oxygen-caution",tr("Oxygen · 低电量","Oxygen · Caution"))
        add(battery,"Oxygen-low",tr("Oxygen · 极低电量","Oxygen · Low"))
        let folder = URL(fileURLWithPath:"/System/Library/Sounds")
        for url in ((try? FileManager.default.contentsOfDirectory(at:folder,includingPropertiesForKeys:nil)) ?? []).sorted(by:{$0.path < $1.path}) where ["aiff","aif","caf","wav"].contains(url.pathExtension.lowercased()) {
            list.append(Tone(group:"macOS",key:"sys:"+url.lastPathComponent,title:url.deletingPathExtension().lastPathComponent,url:url,synth:nil))
        }
        for (id,caption) in [("bell",tr("铃声","Bell")),("complete",tr("完成","Complete")),("device-removed",tr("断开设备","Disconnected")),("dialog-information",tr("信息","Info")),("dialog-warning",tr("警示","Warning")),("message",tr("消息","Message"))] {
            add("Freedesktop","Desk-"+id,caption)
        }
        for i in 0..<5 {
            list.append(Tone(group:"VoltBell",key:"synth-\(i)",title:tr("电子降调 ","Downshift ")+String(i+1),url:nil,synth:i))
        }
        return list
    }()
}
extension App {
    var selections:[String] {
        guard let a = opts.tones, a.count == 5 else { return Library.original }
        return a.enumerated().map { i,key in Library.tones.contains(where:{$0.key == key}) ? key : Library.original[i] }
    }
    func picker(_ i:Int) -> NSPopUpButton {
        let b = NSPopUpButton(frame:.zero,pullsDown:false)
        b.tag = i
        b.setAccessibilityLabel(names[i]+tr("提示音"," sound"))
        b.widthAnchor.constraint(equalToConstant:165).isActive = true
        var previous = ""
        for tone in Library.tones {
            if previous != tone.group {
                if !previous.isEmpty { b.menu?.addItem(.separator()) }
                b.menu?.addItem(.sectionHeader(title:tone.group))
                previous = tone.group
            }
            let item = NSMenuItem(title:tone.title,action:nil,keyEquivalent:"")
            item.representedObject = tone.key
            b.menu?.addItem(item)
        }
        let key = selections[i]
        if let item = b.itemArray.first(where:{$0.representedObject as? String == key}) { b.select(item) }
        b.target = self; b.action = #selector(chooseTone)
        return b
    }
    @objc func chooseTone(_ sender:NSPopUpButton) {
        guard let key = sender.selectedItem?.representedObject as? String else {return}
        var a = selections
        a[sender.tag] = key
        opts.tones = a
        save()
    }
    func testSounds() {
        precondition(!Library.tones.contains(where:{$0.key == "Ocean-power-unplug"}))
        var edge = PowerEdge()
        precondition(!edge.observe(false))
        precondition(!edge.observe(true))
        precondition(edge.observe(false))
        precondition(!edge.observe(false))
        precondition(!edge.observe(true) && edge.observe(false))
        precondition(!playDisconnect())
        opts.unplugSound = true
        opts = try! JSONDecoder().decode(Options.self,from:JSONEncoder().encode(opts))
        cycle.quiet = true
        precondition(!playDisconnect())
        cycle.quiet = false
        opts.sound = false
        precondition(!playDisconnect())
        opts.sound = true
        precondition(playDisconnect() && player?.url?.lastPathComponent == "Ocean-power-unplug.wav")
        opts.unplugSound = false
        precondition(!playDisconnect())
        print("PASS unplug toggle, mute, unplug edges, dedicated audio decode and exclusion")
        for t in Library.tones {
            guard let audio = t.load(),audio.duration > 0 else {fatalError(t.key)}
        }
        for i in 0..<5 {
            let b = picker(i)
            let key = Library.tones[i+10].key
            b.select(b.itemArray.first(where:{$0.representedObject as? String == key})!)
            chooseTone(b)
            play(i)
            precondition(player?.url == Library.tones[i+10].url)
        }
        opts = try! JSONDecoder().decode(Options.self,from:JSONEncoder().encode(opts))
        for i in 0..<5 { precondition(picker(i).selectedItem?.representedObject as? String == Library.tones[i+10].key) }
        print("PASS",Library.tones.count,"sounds, 5 selections and restore")
    }
}

struct PowerEdge {
    private var previous:Bool?
    mutating func observe(_ external:Bool)->Bool {
        defer { previous = external }
        return previous == true && !external
    }
}
extension App {
    func playDisconnect()->Bool {
        guard opts.unplugSound == true, opts.sound, !cycle.quiet, let url = Bundle.main.url(forResource:"Ocean-power-unplug",withExtension:"wav"),
              let cue = try? AVAudioPlayer(contentsOf:url) else { return false }
        player?.stop()
        player = cue
        cue.volume = 0.4
        return checking || cue.play()
    }
}

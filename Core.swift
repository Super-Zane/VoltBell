import Foundation
struct Options: Codable {
    var unplugSound: Bool? = nil
    var corner: String? = nil
    var menuIcon: String? = nil
    var tones: [String]?
    var levels = [50,40,30,20,10]
    var seconds = [60,15]
    var volumes = [100,100,100,44,65]
    var sound = true, visual = true
}
struct Cycle: Codable {
    var reached = -1, warning = -1
    var quiet = false, hidden = false
    var next = 0.0
    // Optional for compatibility with cycles saved by earlier releases.
    var inFlight: Int? = nil
    mutating func update(_ percent:Int, _ plugged:Bool, _ o:Options, _ time:Double,
                         resuming:Bool = false) -> (notice:Int?, tone:Int?) {
        if plugged { self = Cycle(); return (nil,nil) }
        let level = o.levels.indices.last { $0 < 3 ? percent <= o.levels[$0] : percent < o.levels[$0] } ?? -1
        let fresh = level > reached
        reached = max(reached,level)
        // Send a banner on entry, independent of audio and of the floating panel.
        let notice = fresh && o.visual ? level : nil
        var play = fresh && level < 3
        // Two percentage points of recovery are required to leave a warning.
        if level > warning && level >= 3 {
            warning = level
            hidden = false
            if fresh { next = time }
        } else if warning >= 3 && percent >= o.levels[warning]+2 {
            warning = level >= 3 ? level : -1
            if warning == 3 { next = o.seconds[0] > 0 ? time + Double(o.seconds[0]) : 1e15 }
        }
        if resuming {
            // Recover only the interrupted sound, never replay an old level or bypass mute.
            if let pending = inFlight, pending >= 0, pending == max(level,warning),
               !quiet, o.sound {
                if warning >= 3 { next = time } else { play = true }
            }
            inFlight = nil
        }
        if warning >= 3 {
            // A backwards wall-clock correction must not postpone a repeating alert for hours.
            let period = o.seconds[warning-3]
            if period > 0 && next > time + Double(period) + 1 { next = time }
        }
        if warning >= 3 && time >= next {
            let sec = o.seconds[warning-3]
            next = sec > 0 ? time + Double(sec) : 1e15
            play = true
        }
        return (notice, play && !quiet && o.sound ? max(level,warning) : nil)
    }
}
struct SimulationLimit {
    var until: Double?
    mutating func extend(at now:Double) { until = now + 90 }
    func mustReturn(at now:Double, physical:(Int,Bool)?, warning:Int) -> Bool {
        if let (percent,ac) = physical, !ac && percent < warning { return true }
        return until.map { now >= $0 } ?? false
    }
}

func wave(_ i:Int) -> Data {
    let notes = [[560,390],[590,365],[610,410,295],[600,405,270],[630,465,345,245]][i]
    let step = [0.185,0.177,0.148,0.137,0.105][i]
    let n = Int(44100*step)
    var pcm = [Int16]()
    for (k,hz) in notes.enumerated() {
        let tail = k == notes.count-1
        let count = tail ? n+2750 : n
        for j in 0..<count {
            let x = Double(j)/Double(count-1)
            let drop = tail ? 0.31 : 0.16
            let phase = 2*Double.pi*Double(hz)*Double(j)/44100*(1-drop*x/2)
            let attack = min(1,x*16)
            let release = min(1,(1-x)*3.6)
            let env = attack*attack*release*release*exp(-1.4*x)
            let tone = sin(phase)+0.125*sin(2*phase)+0.045*sin(3*phase)
            pcm.append(Int16((tail ? 9600 : 11900)*env*tone))
        }
    }
    return wav(pcm)
}
func wav(_ pcm:[Int16]) -> Data {
    var d = Data()
    func tag(_ s:String){ d.append(contentsOf:s.utf8) }
    func put(_ x:Int,_ size:Int=4){ var v = UInt32(x).littleEndian; withUnsafeBytes(of:&v){ d.append(contentsOf:$0.prefix(size)) } }
    tag("RIFF"); put(36+pcm.count*2); tag("WAVEfmt "); put(16); put(1,2); put(1,2)
    put(44100); put(88200); put(2,2); put(16,2); tag("data"); put(pcm.count*2)
    pcm.withUnsafeBytes { d.append(contentsOf:$0) }
    return d
}

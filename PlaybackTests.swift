import Foundation

@main
struct PlaybackTests {
    static func wait(_ seconds: Double = 5, until done: () -> Bool) {
        let deadline = Date().addingTimeInterval(seconds)
        while !done() && Date() < deadline { RunLoop.current.run(until: Date().addingTimeInterval(0.02)) }
        precondition(done(), "playback state timed out")
    }

    static func main() throws {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at: dir, withIntermediateDirectories: false)
        defer { try? fm.removeItem(at: dir) }
        let file = dir.appendingPathComponent("retry.wav")
        let sample = URL(fileURLWithPath:"Audio/Ocean-Battery-Caution.wav")
        let missing = dir.appendingPathComponent("missing.wav")
        var events = [String]()
        let recovering = Playback(url: file, retryDelay: 0.3)
        recovering.volume = 0
        recovering.onResult = { events.append($0) }
        precondition(recovering.play())
        wait { recovering.result.hasPrefix("retry") }
        try fm.copyItem(at:sample,to:file)
        wait { recovering.result.hasPrefix("completed") || recovering.result.hasPrefix("failed") }
        print("recovery",events)
        precondition(recovering.result == "completed attempt=2 exit=0")
        let pids = events.flatMap { $0.split(separator:" ") }.filter { $0.hasPrefix("pid=") }
        precondition(Set(pids).count == 2)
        let broken = Playback(url:missing,retryDelay:0.08)
        broken.volume = 0
        broken.play()
        wait { broken.result.hasPrefix("failed") }
        precondition(broken.attempts == 2)
        let cancel = Playback(url:missing,retryDelay:0.2)
        cancel.volume = 0
        cancel.play()
        wait { cancel.result.hasPrefix("retry") }
        cancel.stop()
        RunLoop.current.run(until:Date().addingTimeInterval(0.4))
        precondition(cancel.attempts == 1 && cancel.result == "cancelled")
        let live = Playback(url:sample)
        live.volume = 0
        live.play()
        RunLoop.current.run(until:Date().addingTimeInterval(0.15))
        live.stop()
        RunLoop.current.run(until:Date().addingTimeInterval(0.12))
        precondition(live.attempts == 1 && live.result == "cancelled")
        let hanging = Playback(url:sample,timeout:0.15,retryDelay:0.05)
        hanging.volume = 0
        hanging.play()
        wait { hanging.result.hasPrefix("failed") }
        precondition(hanging.result == "failed attempt=2 timeout")
        let synth = Playback(url:nil,data:wave(2))
        synth.volume = 0
        synth.play()
        wait { synth.result.hasPrefix("completed") }
        precondition(Playback.interruption(elapsed:0.1,duration:1.5,before:33,after:33) == "short-playback")
        precondition(Playback.interruption(elapsed:1.6,duration:1.5,before:33,after:nil) == "output-changed")
        precondition(Playback.interruption(elapsed:1.6,duration:1.5,before:33,after:33) == nil)
        let helper = URL(fileURLWithPath:"build/VoltBell.app/Contents/Helpers/VoltBellAudio")
        precondition(fm.isExecutableFile(atPath:helper.path))
        let short = URL(fileURLWithPath:"Audio/Desk-dialog-warning.wav")
        var reads:[UInt32] = [1157,1200,1200,1210,1210,1210]
        var trace = [String]()
        let reroute = Playback(url:short,retryDelay:0.05,fallback:helper,route:{reads.removeFirst()})
        reroute.onResult = {trace.append($0)}
        reroute.volume = 0
        reroute.play()
        wait(10) { reroute.result.hasPrefix("completed") || reroute.result.hasPrefix("failed") }
        print("route test",trace)
        precondition(reads.isEmpty && reroute.result == "completed attempt=3 exit=0")
        precondition(trace.filter{$0 == "retry output-changed"}.count == 2)
        precondition(trace.contains{$0.contains("backend=AVAudioPlayer")})
        let exhausted = Playback(url:missing,retryDelay:0.05,fallback:helper)
        exhausted.volume = 0
        exhausted.play()
        wait { exhausted.result.hasPrefix("failed") }
        precondition(exhausted.attempts == 3)
        let muteAtBackup = Playback(url:missing,retryDelay:0.15,fallback:helper)
        muteAtBackup.volume = 0
        muteAtBackup.play()
        wait { muteAtBackup.attempts == 2 && muteAtBackup.result.hasPrefix("retry") }
        muteAtBackup.stop()
        RunLoop.current.run(until:Date().addingTimeInterval(0.35))
        precondition(muteAtBackup.attempts == 2 && muteAtBackup.result == "cancelled")
        print("PASS changed or lost devices, early exit, isolated fallback, bounded failure, cancel before fallback")
        print("PASS fresh process, second attempt recovery, bounded failure, stop during retry and playback, timeout, generated tone")
    }
}

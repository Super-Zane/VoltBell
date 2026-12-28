import Foundation
import CoreAudio
import AVFoundation

// Device IDs are read for the duration of one play only. A route change can
// interrupt a sound even when the player reports success. Never set an output.
func defaultOutput() -> AudioDeviceID? {
    var address = AudioObjectPropertyAddress(mSelector:kAudioHardwarePropertyDefaultOutputDevice,
        mScope:kAudioObjectPropertyScopeGlobal,mElement:kAudioObjectPropertyElementMain)
    var device = AudioDeviceID(kAudioObjectUnknown)
    var size = UInt32(MemoryLayout<AudioDeviceID>.size)
    guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject),&address,0,nil,&size,&device) == noErr,
          device != kAudioObjectUnknown else { return nil }
    return device
}

final class Playback {
    let url: URL?
    private let data: Data?
    private var temporary: URL?
    private var current: Process?
    private var generation = 0
    private(set) var attempts = 0
    private(set) var result = "ready"
    var onResult: ((String) -> Void)?
    var volume: Float = 1
    private let timeout: TimeInterval
    private let retryDelay: TimeInterval
    private let fallback: URL?
    private let route: () -> AudioDeviceID?
    private var expected: Double = 0

    init(url: URL?, data: Data? = nil, timeout: TimeInterval = 4.25, retryDelay: TimeInterval = 0.8,
         fallback: URL? = nil, route: @escaping () -> AudioDeviceID? = defaultOutput) {
        self.url = url
        self.data = data
        self.timeout = timeout
        self.retryDelay = retryDelay
        self.fallback = fallback
        self.route = route
    }

    private func report(_ state: String) {
        result = state
        onResult?(state)
    }
    private func cleanUp() {
        if let temporary { try? FileManager.default.removeItem(at: temporary) }
        temporary = nil
    }
    func stop() {
        generation += 1
        if let current, current.isRunning { current.terminate() }
        current = nil
        cleanUp()
        if result.hasPrefix("started") || result.hasPrefix("retry") { report("cancelled") }
    }
    deinit { onResult = nil; stop() }

    @discardableResult
    func play() -> Bool {
        stop()
        attempts = 0
        let file: URL
        if let url {
            file = url
        } else if let data {
            file = FileManager.default.temporaryDirectory.appendingPathComponent("VoltBell-\(UUID().uuidString).wav")
            do { try data.write(to: file, options: .withoutOverwriting); temporary = file }
            catch { report("failed writing audio"); return false }
        } else { report("failed missing audio"); return false }
        expected = 0
        if let f = try? AVAudioFile(forReading:file), f.fileFormat.sampleRate > 0 {
            expected = Double(f.length)/f.fileFormat.sampleRate
        }
        return start(file, generation)
    }

    static func interruption(elapsed:Double, duration:Double, before:AudioDeviceID?, after:AudioDeviceID?) -> String? {
        if let before, after != before { return "output-changed" }
        if elapsed < duration * 0.75 { return "short-playback" }
        return nil
    }

    private func start(_ file: URL, _ ticket: Int) -> Bool {
        attempts += 1
        let task = Process()
        let backup = attempts == 3 ? fallback : nil
        task.executableURL = backup ?? URL(fileURLWithPath:"/usr/bin/afplay")
        task.arguments = ["-v", String(min(1, max(0, volume))), file.path]
        task.standardInput = FileHandle.nullDevice
        task.standardOutput = FileHandle.nullDevice
        task.standardError = FileHandle.nullDevice
        let output = route()
        let began = ProcessInfo.processInfo.systemUptime
        task.terminationHandler = { [weak self] finished in
            let elapsed = ProcessInfo.processInfo.systemUptime - began
            let status = finished.terminationStatus
            DispatchQueue.main.async { [weak self] in
                guard let self, self.generation == ticket, self.current === finished else { return }
                self.current = nil
                if status != 0 {
                    self.failure(file,ticket,"exit=\(status)")
                } else if let problem = Self.interruption(elapsed:elapsed,duration:self.expected,before:output,after:self.route()) {
                    self.failure(file,ticket,problem)
                } else {
                    self.cleanUp()
                    self.report("completed attempt=\(self.attempts) exit=0")
                }
            }
        }
        current = task
        do { try task.run() }
        catch { current = nil; failure(file,ticket,"launch"); return false }
        report("started attempt=\(attempts) pid=\(task.processIdentifier) backend=\(backup == nil ? "afplay" : "AVAudioPlayer")")
        DispatchQueue.main.asyncAfter(deadline:.now()+timeout) { [weak self, weak task] in
            guard let self, let task, self.generation == ticket, self.current === task, task.isRunning else { return }
            self.current = nil
            task.terminate()
            self.failure(file,ticket,"timeout")
        }
        return true
    }

    private func failure(_ file: URL, _ ticket: Int, _ reason: String) {
        guard attempts < (fallback == nil ? 2 : 3) else {
            cleanUp(); report("failed attempt=\(attempts) \(reason)"); return
        }
        report("retry \(reason)")
        DispatchQueue.main.asyncAfter(deadline:.now()+retryDelay) { [weak self] in
            guard let self, self.generation == ticket else { return }
            _ = self.start(file,ticket)
        }
    }
}

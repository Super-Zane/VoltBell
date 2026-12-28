// A one-shot decoder running outside the menu app and afplay.
// It cannot change the system volume or output. It exits only on completion,
// a reported failure, or the parent's timeout.
import Foundation
import AVFoundation

final class Completion: NSObject, AVAudioPlayerDelegate {
    var status: Int32?
    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        status = flag ? 0 : 4
    }
    func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
        status = 5
    }
}

@main struct AudioFallback {
    static func main() {
        let args = CommandLine.arguments
        guard args.count == 4, args[1] == "-v", let gain = Float(args[2]), (0...1).contains(gain),
              let player = try? AVAudioPlayer(contentsOf: URL(fileURLWithPath:args[3])) else { exit(2) }
        let completion = Completion()
        player.delegate = completion
        player.volume = gain
        guard player.prepareToPlay(), player.play() else { exit(3) }
        let deadline = ProcessInfo.processInfo.systemUptime + 4
        withExtendedLifetime(player) {
            while completion.status == nil && ProcessInfo.processInfo.systemUptime < deadline {
                RunLoop.main.run(until:Date(timeIntervalSinceNow:0.025))
            }
        }
        exit(completion.status ?? 6)
    }
}

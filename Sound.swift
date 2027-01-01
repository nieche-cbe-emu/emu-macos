import AVFoundation
import Foundation

final class AudioOut {
    private var midi: AVMIDIPlayer?
    private var sample: AVAudioPlayer?
    private var curPath: String?
    private var looping = false
    private var paused = false
    private var epoch = 0
    private var bgm: URL?
    private var bgmPaused = false

    var enabled = true {
        didSet {
            guard enabled != oldValue else { return }
            if !enabled {
                halt()
            } else if let b = bgm, !bgmPaused {
                play(b, loop: true)
            }
        }
    }
    var volume: Float = 0.7 {
        didSet { sample?.volume = volume }
    }

    var held = false {
        didSet {
            guard held != oldValue, enabled else { return }
            if held { pause() } else if !bgmPaused { resume() }
        }
    }

    func handle(_ event: [String: Any]) {
        switch event["op"] as? String {
        case "play":
            guard let path = event["path"] as? String else { return }
            let url = URL(fileURLWithPath: path), loop = event["loop"] as? Bool ?? false
            bgm = loop ? url : nil
            bgmPaused = false
            guard enabled else { return }
            play(url, loop: loop)
            if held { pause() }
        case "stop":
            bgm = nil
            if enabled { silence() }
        case "pause":
            bgmPaused = true
            if enabled { pause() }
        case "resume":
            bgmPaused = false
            guard enabled, !held else { return }
            if curPath == nil, let b = bgm { play(b, loop: true) } else { resume() }
        default:
            break
        }
    }

    private func play(_ url: URL, loop: Bool) {
        if curPath == url.path, let p = sample {
            paused = false
            p.numberOfLoops = loop ? -1 : 0
            p.currentTime = 0
            p.play()
            return
        }
        halt()
        curPath = url.path
        looping = loop
        let ext = url.pathExtension.lowercased()
        if ext == "mid" || ext == "midi" {
            guard let p = try? AVMIDIPlayer(contentsOf: url, soundBankURL: nil) else { return }
            p.prepareToPlay()
            midi = p
            runMidi(p)
        } else {
            guard let p = try? AVAudioPlayer(contentsOf: url) else { return }
            p.numberOfLoops = loop ? -1 : 0
            p.volume = volume
            p.prepareToPlay()
            p.play()
            sample = p
        }
    }

    private func runMidi(_ p: AVMIDIPlayer) {
        epoch += 1
        let mine = epoch
        p.play { [weak self] in
            DispatchQueue.main.async {
                guard let s = self, s.epoch == mine, s.looping, s.midi === p else { return }
                p.currentPosition = 0
                s.runMidi(p)
            }
        }
    }

    private func pause() {
        guard !paused else { return }
        if let p = midi, p.isPlaying {
            epoch += 1
            paused = true
            p.stop()
        } else if let p = sample, p.isPlaying {
            paused = true
            p.pause()
        }
    }

    private func resume() {
        guard paused else { return }
        paused = false
        if let p = midi {
            runMidi(p)
        } else {
            sample?.play()
        }
    }

    private func silence() {
        guard let p = sample else {
            halt()
            return
        }
        paused = false
        p.pause()
        p.currentTime = 0
    }

    func stop() {
        bgm = nil
        halt()
    }

    private func halt() {
        epoch += 1
        paused = false
        midi?.stop(); midi = nil
        sample?.stop(); sample = nil
        curPath = nil
    }
}

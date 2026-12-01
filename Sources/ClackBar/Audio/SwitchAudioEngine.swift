import AVFoundation
import Carbon.HIToolbox
import Foundation

public final class SwitchAudioEngine {
    private final class Voice {
        let player = AVAudioPlayerNode()
        let varispeed = AVAudioUnitVarispeed()
    }

    private struct LoadedPackBuffers {
        let pack: SwitchPack
        var downBuffers: [KeySoundCategory: [AVAudioPCMBuffer]] = [:]
        var upBuffers: [KeySoundCategory: [AVAudioPCMBuffer]] = [:]
    }

    public static let voiceCount = 24
    private static let engineSampleRate: Double = 48_000.0

    private var engine: AVAudioEngine?
    private let stereoFormat: AVAudioFormat
    private var voices: [Voice] = []
    private var nextVoiceIndex: Int = 0
    private let lock = NSLock()

    private let packManager: SoundPackManager
    private var cachedPacks: [String: LoadedPackBuffers] = [:]
    private var activePackID: String = ""
    private var previewTask: Task<Void, Never>?
    private var configObserver: NSObjectProtocol?
    private let audioEnabled: Bool

    public init(packManager: SoundPackManager = .shared, startAudioHardware: Bool = true) {
        self.packManager = packManager
        self.audioEnabled = startAudioHardware
        self.stereoFormat = AVAudioFormat(
            standardFormatWithSampleRate: Self.engineSampleRate,
            channels: 2
        )!

        if startAudioHardware {
            let eng = AVAudioEngine()
            self.engine = eng
            setupAudioGraph(eng)
            startEngineIfNeeded()
            configObserver = NotificationCenter.default.addObserver(
                forName: .AVAudioEngineConfigurationChange,
                object: eng,
                queue: .main
            ) { [weak self] _ in
                self?.handleAudioConfigurationChange()
            }
        }
    }

    deinit {
        previewTask?.cancel()
        if let obs = configObserver {
            NotificationCenter.default.removeObserver(obs)
        }
        if let eng = engine, eng.isRunning {
            eng.stop()
        }
    }

    private func setupAudioGraph(_ eng: AVAudioEngine) {
        voices.reserveCapacity(Self.voiceCount)
        for _ in 0..<Self.voiceCount {
            let voice = Voice()
            eng.attach(voice.player)
            eng.attach(voice.varispeed)
            eng.connect(voice.player, to: voice.varispeed, format: stereoFormat)
            eng.connect(voice.varispeed, to: eng.mainMixerNode, format: stereoFormat)
            voices.append(voice)
        }
        eng.mainMixerNode.outputVolume = 1.0
        eng.prepare()
    }

    private func startEngineIfNeeded() {
        guard audioEnabled, let eng = engine else { return }
        if !eng.isRunning {
            do {
                try eng.start()
                for voice in voices where !voice.player.isPlaying {
                    voice.player.play()
                }
            } catch {
                // Temporarily unavailable audio output device
            }
        }
    }

    private func handleAudioConfigurationChange() {
        lock.lock()
        defer { lock.unlock() }
        startEngineIfNeeded()
    }

    /// Preloads all WAV buffers for a switch pack into RAM so keystrokes incur zero disk I/O.
    @discardableResult
    public func preloadPack(id: String) -> Bool {
        lock.lock()
        if cachedPacks[id] != nil {
            activePackID = id
            lock.unlock()
            return true
        }
        lock.unlock()

        guard let pack = packManager.pack(withID: id) else { return false }

        var loaded = LoadedPackBuffers(pack: pack)
        for category in KeySoundCategory.allCases {
            let group = pack.samples.group(for: category)
            loaded.downBuffers[category] = group.down.compactMap { fileName in
                guard let url = packManager.sampleURL(packID: pack.id, fileName: fileName) else { return nil }
                return loadStereoBuffer(from: url)
            }
            loaded.upBuffers[category] = group.up.compactMap { fileName in
                guard let url = packManager.sampleURL(packID: pack.id, fileName: fileName) else { return nil }
                return loadStereoBuffer(from: url)
            }
        }

        lock.lock()
        cachedPacks[pack.id] = loaded
        activePackID = pack.id
        lock.unlock()
        return true
    }

    public func loadedBufferCount(for packID: String, category: KeySoundCategory, phase: KeyStrokePhase) -> Int {
        lock.lock()
        defer { lock.unlock() }
        guard let loaded = cachedPacks[packID] else { return 0 }
        switch phase {
        case .down:
            return loaded.downBuffers[category]?.count ?? 0
        case .up:
            return loaded.upBuffers[category]?.count ?? 0
        }
    }

    public func playKeyEvent(
        keyCode: UInt16,
        phase: KeyStrokePhase,
        settings: SettingsStore,
        overridePackID: String? = nil
    ) {
        let packID = overridePackID ?? settings.selectedSwitchID
        if phase == .up && !settings.playKeyRelease {
            return
        }
        if KeyCodeMapper.isModifierKey(keyCode) && !settings.playModifierKeys {
            return
        }

        let mapped = KeyCodeMapper.map(keyCode: keyCode)

        // Ensure pack is loaded
        lock.lock()
        if cachedPacks[packID] == nil {
            lock.unlock()
            _ = preloadPack(id: packID)
            lock.lock()
        }

        guard let packBuffers = cachedPacks[packID] ?? cachedPacks.values.first else {
            lock.unlock()
            return
        }

        let candidates: [AVAudioPCMBuffer]? = {
            switch phase {
            case .down:
                return packBuffers.downBuffers[mapped.category] ?? packBuffers.downBuffers[.alpha]
            case .up:
                return packBuffers.upBuffers[mapped.category] ?? packBuffers.upBuffers[.alpha]
            }
        }()

        guard let buffers = candidates, !buffers.isEmpty else {
            lock.unlock()
            return
        }

        let bufferIndex = mapped.variantSeed % buffers.count
        let buffer = buffers[bufferIndex]

        // Calculate natural playback rate (tone shift + row cavity + micro random variation)
        let variationSpan = Float(max(0.0, min(0.12, settings.pitchVariation)))
        let jitter = variationSpan > 0 ? Float.random(in: -variationSpan...variationSpan) : 0.0
        let rawRate = Float(settings.toneShift) * (1.0 + mapped.rowToneOffset + jitter)
        let clampedRate = max(0.5, min(2.0, rawRate))

        // Calculate volume
        let phaseGain: Float = (phase == .up) ? Float(settings.releaseVolumeMultiplier) : 1.0
        let volumeJitter = Float.random(in: 0.94...1.0)
        let volume = max(0.0, min(1.5, Float(settings.masterVolume) * phaseGain * volumeJitter))

        // Calculate subtle keyboard spatial pan
        let pan = max(-1.0, min(1.0, mapped.horizontalPosition * Float(settings.spatialPanning)))

        if audioEnabled, let eng = engine, !voices.isEmpty {
            let voice = voices[nextVoiceIndex]
            nextVoiceIndex = (nextVoiceIndex + 1) % voices.count

            if !eng.isRunning {
                startEngineIfNeeded()
            }
            voice.varispeed.rate = clampedRate
            voice.player.volume = volume
            voice.player.pan = pan
            if !voice.player.isPlaying {
                voice.player.play()
            }
            voice.player.scheduleBuffer(buffer, at: nil, options: .interrupts, completionHandler: nil)
        }
        lock.unlock()
    }

    /// Plays a realistic multi-key typing cadence to audition a switch pack immediately.
    public func playPreviewSequence(packID: String, settings: SettingsStore) {
        previewTask?.cancel()
        _ = preloadPack(id: packID)

        let sequence: [(keyCode: UInt16, holdMs: UInt64, gapMs: UInt64)] = [
            (UInt16(kVK_ANSI_T), 52, 65),
            (UInt16(kVK_ANSI_H), 48, 58),
            (UInt16(kVK_ANSI_O), 55, 72),
            (UInt16(kVK_ANSI_C), 46, 54),
            (UInt16(kVK_ANSI_K), 54, 85),
            (UInt16(kVK_Space), 62, 92),
            (UInt16(kVK_ANSI_O), 50, 62),
            (UInt16(kVK_ANSI_N), 56, 88),
            (UInt16(kVK_Return), 68, 40)
        ]

        previewTask = Task { [weak self] in
            guard let self else { return }
            for step in sequence {
                if Task.isCancelled { return }
                self.playKeyEvent(keyCode: step.keyCode, phase: .down, settings: settings, overridePackID: packID)
                try? await Task.sleep(nanoseconds: step.holdMs * 1_000_000)
                if Task.isCancelled { return }
                self.playKeyEvent(keyCode: step.keyCode, phase: .up, settings: settings, overridePackID: packID)
                try? await Task.sleep(nanoseconds: step.gapMs * 1_000_000)
            }
        }
    }

    private func loadStereoBuffer(from url: URL) -> AVAudioPCMBuffer? {
        guard let file = try? AVAudioFile(forReading: url) else { return nil }
        let srcFormat = file.processingFormat
        let frameCount = AVAudioFrameCount(file.length)
        guard frameCount > 0,
              let srcBuffer = AVAudioPCMBuffer(pcmFormat: srcFormat, frameCapacity: frameCount) else {
            return nil
        }
        do {
            try file.read(into: srcBuffer)
        } catch {
            return nil
        }

        // Fast path when sample rate matches 48 kHz
        if abs(srcFormat.sampleRate - Self.engineSampleRate) < 1.0,
           let srcChannels = srcBuffer.floatChannelData,
           let dstBuffer = AVAudioPCMBuffer(pcmFormat: stereoFormat, frameCapacity: srcBuffer.frameLength),
           let dstChannels = dstBuffer.floatChannelData {
            let frames = Int(srcBuffer.frameLength)
            dstBuffer.frameLength = srcBuffer.frameLength
            if srcFormat.channelCount == 1 {
                memcpy(dstChannels[0], srcChannels[0], frames * MemoryLayout<Float>.size)
                memcpy(dstChannels[1], srcChannels[0], frames * MemoryLayout<Float>.size)
            } else {
                memcpy(dstChannels[0], srcChannels[0], frames * MemoryLayout<Float>.size)
                memcpy(dstChannels[1], srcChannels[1], frames * MemoryLayout<Float>.size)
            }
            return dstBuffer
        }

        // General path via AVAudioConverter if a custom WAV has a different sample rate
        guard let converter = AVAudioConverter(from: srcFormat, to: stereoFormat) else { return nil }
        let ratio = Self.engineSampleRate / srcFormat.sampleRate
        let outCapacity = AVAudioFrameCount(Double(srcBuffer.frameLength) * ratio + 64)
        guard let outBuffer = AVAudioPCMBuffer(pcmFormat: stereoFormat, frameCapacity: outCapacity) else {
            return nil
        }

        var didSupply = false
        var convError: NSError?
        converter.convert(to: outBuffer, error: &convError) { _, outStatus in
            if didSupply {
                outStatus.pointee = .endOfStream
                return nil
            }
            didSupply = true
            outStatus.pointee = .haveData
            return srcBuffer
        }
        return convError == nil && outBuffer.frameLength > 0 ? outBuffer : nil
    }
}

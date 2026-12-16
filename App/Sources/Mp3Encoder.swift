import AVFoundation

/// mp4의 음성을 LAME으로 MP3(VBR V2)로 인코딩한다. AVAssetReader가 PCM으로 풀어 주고 LAME이 압축한다.
enum Mp3Encoder {
    static func encode(from video: URL, to output: URL) async throws {
        let asset = AVURLAsset(url: video)
        guard let track = try await asset.loadTracks(withMediaType: .audio).first else {
            throw Merger.MergeError(message: "음성 트랙을 찾을 수 없습니다")
        }
        let reader = try AVAssetReader(asset: asset)
        let out = AVAssetReaderTrackOutput(track: track, outputSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM, AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false, AVSampleRateKey: 44100, AVNumberOfChannelsKey: 2,
        ])
        reader.add(out)
        guard reader.startReading() else {
            throw Merger.MergeError(message: "음성을 읽을 수 없습니다: \(reader.error?.localizedDescription ?? "")")
        }
        guard let lame = lame_init() else { throw Merger.MergeError(message: "MP3 인코더를 시작할 수 없습니다") }
        defer { lame_close(lame) }
        lame_set_in_samplerate(lame, 44100); lame_set_num_channels(lame, 2)
        lame_set_VBR(lame, vbr_mtrh); lame_set_VBR_q(lame, 2)
        guard lame_init_params(lame) >= 0 else { throw Merger.MergeError(message: "MP3 인코더 설정 실패") }

        FileManager.default.createFile(atPath: output.path, contents: nil)
        let fh = try FileHandle(forWritingTo: output)
        defer { try? fh.close() }

        while let buf = out.copyNextSampleBuffer() {
            guard let block = CMSampleBufferGetDataBuffer(buf) else { continue }
            let length = CMBlockBufferGetDataLength(block)
            let frames = Int32(length / 4)   // 16비트 x 2채널
            guard frames > 0 else { continue }
            var pcm = [Int16](repeating: 0, count: Int(frames) * 2)
            pcm.withUnsafeMutableBytes { _ = CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: Int(frames) * 4, destination: $0.baseAddress!) }
            var mp3 = [UInt8](repeating: 0, count: Int(Double(frames) * 1.25) + 7200)
            let n = lame_encode_buffer_interleaved(lame, &pcm, frames, &mp3, Int32(mp3.count))
            if n < 0 { throw Merger.MergeError(message: "MP3 인코딩 실패 (\(n))") }
            if n > 0 { try fh.write(contentsOf: mp3[0..<Int(n)]) }
        }
        if reader.status == .failed {
            throw Merger.MergeError(message: "음성 읽기 실패: \(reader.error?.localizedDescription ?? "")")
        }
        var tail = [UInt8](repeating: 0, count: 7200)
        let n = lame_encode_flush(lame, &tail, Int32(tail.count))
        if n > 0 { try fh.write(contentsOf: tail[0..<Int(n)]) }
    }
}

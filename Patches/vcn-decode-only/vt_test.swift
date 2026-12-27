import AVFoundation
import VideoToolbox
import CoreVideo
import Foundation

func runDecode(_ path: String, maxFrames: Int = 300) -> Int32 {
    let url = URL(fileURLWithPath: path)
    let asset = AVURLAsset(url: url)
    let sem = DispatchSemaphore(value: 0)
    var result: Int32 = 0
    Task {
        do {
            let tracks = try await asset.loadTracks(withMediaType: .video)
            guard let track = tracks.first else { print("DECODE: no video track"); result = 2; sem.signal(); return }
            let reader = try AVAssetReader(asset: asset)
            let out = AVAssetReaderTrackOutput(track: track, outputSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA])
            reader.add(out)
            guard reader.startReading() else { print("DECODE: startReading failed \(String(describing: reader.error))"); result = 3; sem.signal(); return }
            var n = 0
            let t0 = CFAbsoluteTimeGetCurrent()
            while n < maxFrames, let sb = out.copyNextSampleBuffer() {
                n += 1
                _ = sb
            }
            let dt = CFAbsoluteTimeGetCurrent() - t0
            print(String(format: "DECODE: frames=%d status=%d dt=%.3fs err=%@", n, reader.status.rawValue, dt, String(describing: reader.error)))
            if reader.status != .completed && n == 0 { result = 4 }
        } catch {
            print("DECODE: exception \(error)")
            result = 5
        }
        sem.signal()
    }
    sem.wait()
    return result
}

func makePixelBuffer(_ pool: CVPixelBufferPool, _ w: Int, _ h: Int, _ idx: Int) -> CVPixelBuffer? {
    var pb: CVPixelBuffer?
    CVPixelBufferPoolCreatePixelBuffer(kCFAllocatorDefault, pool, &pb)
    guard let buf = pb else { return nil }
    CVPixelBufferLockBaseAddress(buf, [])
    if let base = CVPixelBufferGetBaseAddress(buf) {
        let bpr = CVPixelBufferGetBytesPerRow(buf)
        let ptr = base.assumingMemoryBound(to: UInt8.self)
        for y in 0..<h {
            let row = ptr + y * bpr
            for x in 0..<w {
                row[x*4+0] = UInt8((x + idx * 7) & 0xFF)
                row[x*4+1] = UInt8((y + idx * 5) & 0xFF)
                row[x*4+2] = UInt8((idx * 11) & 0xFF)
                row[x*4+3] = 255
            }
        }
    }
    CVPixelBufferUnlockBaseAddress(buf, [])
    return buf
}

func runEncode(_ outPath: String, seconds: Double = 2.0, w: Int = 1280, h: Int = 800) -> Int32 {
    let url = URL(fileURLWithPath: outPath)
    try? FileManager.default.removeItem(at: url)
    guard let writer = try? AVAssetWriter(outputURL: url, fileType: .mp4) else { print("ENCODE: writer create failed"); return 2 }
    let settings: [String: Any] = [
        AVVideoCodecKey: AVVideoCodecType.h264,
        AVVideoWidthKey: w,
        AVVideoHeightKey: h,
        AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 3_600_000, AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel]
    ]
    let input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
    input.expectsMediaDataInRealTime = false
    let attrs: [String: Any] = [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        kCVPixelBufferWidthKey as String: w,
        kCVPixelBufferHeightKey as String: h,
        kCVPixelBufferIOSurfacePropertiesKey as String: [:]
    ]
    let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: attrs)
    guard writer.canAdd(input) else { print("ENCODE: cannot add input"); return 3 }
    writer.add(input)
    guard writer.startWriting() else { print("ENCODE: startWriting failed \(String(describing: writer.error))"); return 4 }
    writer.startSession(atSourceTime: .zero)
    let fps = 30
    let total = Int(seconds * Double(fps))
    var i = 0
    let sem = DispatchSemaphore(value: 0)
    var result: Int32 = 0
    input.requestMediaDataWhenReady(on: DispatchQueue(label: "enc")) {
        while input.isReadyForMoreMediaData && i < total {
            let t = CMTime(value: CMTimeValue(i), timescale: CMTimeScale(fps))
            if let pool = adaptor.pixelBufferPool, let pb = makePixelBuffer(pool, w, h, i) {
                if !adaptor.append(pb, withPresentationTime: t) {
                    print("ENCODE: append failed at \(i): \(String(describing: writer.error))")
                    result = 5
                    break
                }
            } else {
                print("ENCODE: no pixel buffer at \(i)")
                result = 6
                break
            }
            i += 1
        }
        if i >= total || result != 0 {
            input.markAsFinished()
            writer.finishWriting {
                print("ENCODE: frames=\(i) status=\(writer.status.rawValue) err=\(String(describing: writer.error))")
                if writer.status != .completed { result = 7 }
                sem.signal()
            }
        }
    }
    sem.wait()
    return result
}

func runTranscode(_ inPath: String, _ outPath: String) -> Int32 {
    let inURL = URL(fileURLWithPath: inPath)
    let outURL = URL(fileURLWithPath: outPath)
    try? FileManager.default.removeItem(at: outURL)
    let asset = AVURLAsset(url: inURL)
    let sem = DispatchSemaphore(value: 0)
    var result: Int32 = 0
    Task {
        do {
            let tracks = try await asset.loadTracks(withMediaType: .video)
            guard let track = tracks.first else { print("TRANSCODE: no video track"); result = 2; sem.signal(); return }
            let reader = try AVAssetReader(asset: asset)
            let out = AVAssetReaderTrackOutput(track: track, outputSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA])
            reader.add(out)
            guard reader.startReading() else { print("TRANSCODE: reader start failed \(String(describing: reader.error))"); result = 3; sem.signal(); return }
            guard let writer = try? AVAssetWriter(outputURL: outURL, fileType: .mp4) else { print("TRANSCODE: writer create failed"); result = 4; sem.signal(); return }
            let settings: [String: Any] = [
                AVVideoCodecKey: AVVideoCodecType.h264,
                AVVideoWidthKey: 1280,
                AVVideoHeightKey: 800,
                AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 3_600_000, AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel]
            ]
            let input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
            input.expectsMediaDataInRealTime = false
            let attrs: [String: Any] = [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: 1280,
                kCVPixelBufferHeightKey as String: 800,
                kCVPixelBufferIOSurfacePropertiesKey as String: [:]
            ]
            let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: attrs)
            guard writer.canAdd(input) else { print("TRANSCODE: cannot add input"); result = 5; sem.signal(); return }
            writer.add(input)
            guard writer.startWriting() else { print("TRANSCODE: writer start failed \(String(describing: writer.error))"); result = 6; sem.signal(); return }
            writer.startSession(atSourceTime: .zero)
            var n = 0
            while let sb = out.copyNextSampleBuffer() {
                while !input.isReadyForMoreMediaData { usleep(1000) }
                if let img = CMSampleBufferGetImageBuffer(sb) {
                    if !adaptor.append(img, withPresentationTime: CMSampleBufferGetPresentationTimeStamp(sb)) {
                        print("TRANSCODE: append failed at \(n): \(String(describing: writer.error))")
                        result = 7
                        break
                    }
                }
                n += 1
            }
            input.markAsFinished()
            await writer.finishWriting()
            print("TRANSCODE: frames=\(n) reader=\(reader.status.rawValue) writer=\(writer.status.rawValue) rerr=\(String(describing: reader.error)) werr=\(String(describing: writer.error))")
            if writer.status != .completed { result = 8 }
        } catch {
            print("TRANSCODE: exception \(error)")
            result = 9
        }
        sem.signal()
    }
    sem.wait()
    return result
}

let args = CommandLine.arguments
if args.count < 2 {
    print("usage: vt_test decode <file> | encode <out.mp4> [sec] | transcode <in> <out.mp4>")
    exit(1)
}
switch args[1] {
case "decode":
    guard args.count >= 3 else { exit(1) }
    print("HW AV1 decode supported: \(VTIsHardwareDecodeSupported(kCMVideoCodecType_AV1))")
    print("HW H264 decode supported: \(VTIsHardwareDecodeSupported(kCMVideoCodecType_H264))")
    exit(runDecode(args[2]))
case "encode":
    guard args.count >= 3 else { exit(1) }
    let sec = args.count >= 4 ? (Double(args[3]) ?? 2.0) : 2.0
    exit(runEncode(args[2], seconds: sec))
case "transcode":
    guard args.count >= 4 else { exit(1) }
    exit(runTranscode(args[2], args[3]))
default:
    print("unknown cmd")
    exit(1)
}

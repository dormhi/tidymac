import Foundation
import Darwin

/// Talks to the `TidymacBrain` helper process, starting it on demand.
///
/// The model never runs inside the app process: the helper exits on its own after 30 s idle, so the app's own
/// footprint stays at its idle level no matter how much the model used.
actor BrainWorkerClient {
    static let shared = BrainWorkerClient()

    enum Failure: Error, CustomStringConvertible {
        case helperMissing(String), launchFailed(String), noResponse, worker(String)
        var description: String {
            switch self {
            case .helperMissing(let p): return "brain helper not found (\(p))"
            case .launchFailed(let e): return "brain helper failed to start: \(e)"
            case .noResponse: return "brain helper stopped without answering"
            case .worker(let e): return e
            }
        }
    }

    private struct Request: Encodable {
        var model: String
        var system: String
        var user: String
        var maxTokens: Int
        var stopAfterJSON: Bool
    }

    private struct Response: Decodable {
        var text: String?
        var error: String?
        var millis: Int
    }

    private var process: Process?
    private var input: FileHandle?
    private var output: FileHandle?
    private var buffer = Data()

    /// Seconds the helper stays alive without requests (passed to it as TIDY_BRAIN_IDLE).
    var idleSeconds = 30
    func setIdleSeconds(_ s: Int) { idleSeconds = s }

    /// The helper's pid while it runs (for memory measurements).
    var helperPID: Int32? { process?.isRunning == true ? process?.processIdentifier : nil }

    nonisolated static var helperPath: String {
        let exe = Bundle.main.executableURL ?? URL(fileURLWithPath: CommandLine.arguments[0])
        return exe.deletingLastPathComponent().appendingPathComponent("TidymacBrain").path
    }

    func generate(model: String, system: String, user: String, maxTokens: Int, stopAfterJSON: Bool) async throws -> String {
        // One retry: the helper may have exited (idle) between our check and the write.
        for attempt in 0..<2 {
            try ensureRunning()
            do {
                let req = Request(model: model, system: system, user: user, maxTokens: maxTokens, stopAfterJSON: stopAfterJSON)
                var line = try JSONEncoder().encode(req)
                line.append(0x0A)
                try input?.write(contentsOf: line)
                let reply = try await readLine()
                let res = try JSONDecoder().decode(Response.self, from: reply)
                if let e = res.error { throw Failure.worker(e) }
                return res.text ?? ""
            } catch let e as Failure {
                if case .worker = e { throw e }
                stop()
                if attempt == 1 { throw e }
            } catch {
                stop()
                if attempt == 1 { throw error }
            }
        }
        throw Failure.noResponse
    }

    /// Ends the helper now (its memory is freed immediately).
    func stop() {
        try? input?.close()
        if let p = process, p.isRunning { p.terminate() }
        process = nil
        input = nil
        output = nil
        buffer.removeAll()
    }

    private func ensureRunning() throws {
        if let p = process, p.isRunning { return }
        stop()
        let path = Self.helperPath
        guard FileManager.default.isExecutableFile(atPath: path) else { throw Failure.helperMissing(path) }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        var env = ProcessInfo.processInfo.environment
        env["TIDY_BRAIN_IDLE"] = String(idleSeconds)
        p.environment = env
        let inPipe = Pipe(), outPipe = Pipe()
        p.standardInput = inPipe
        p.standardOutput = outPipe
        p.standardError = FileHandle.nullDevice
        p.qualityOfService = .userInitiated
        do { try p.run() } catch { throw Failure.launchFailed("\(error)") }
        process = p
        input = inPipe.fileHandleForWriting
        output = outPipe.fileHandleForReading
    }

    private func readLine() async throws -> Data {
        while true {
            if let nl = buffer.firstIndex(of: 0x0A) {
                let line = buffer[buffer.startIndex..<nl]
                buffer.removeSubrange(buffer.startIndex...nl)
                return Data(line)
            }
            guard let out = output else { throw Failure.noResponse }
            let chunk: Data = await withCheckedContinuation { cont in
                DispatchQueue.global(qos: .userInitiated).async { cont.resume(returning: out.availableData) }
            }
            if chunk.isEmpty { throw Failure.noResponse }  // EOF: the helper exited
            buffer.append(chunk)
        }
    }
}

/// Physical memory footprint (what Activity Monitor's "Memory" column shows) of this or another process.
enum MemoryFootprint {
    static func current() -> UInt64 { of(getpid()) ?? 0 }

    static func of(_ pid: Int32) -> UInt64? {
        var info = rusage_info_v4()
        let rc = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, RUSAGE_INFO_V4, $0) }
        }
        return rc == 0 ? info.ri_phys_footprint : nil
    }
}

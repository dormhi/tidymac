import Foundation
import Darwin
import CLlama

/// Runs Tidymac's own language model (a GGUF file) through llama.cpp.
///
/// Memory rules (v2.5 requirement):
/// - Nothing is loaded until the first `generate`. The llama.cpp dylibs are opened with `dlopen` at that point,
///   so an idle app (menu bar, monitoring) never pays for them.
/// - The model and its context are freed again after `idleUnloadAfter` seconds without work.
/// All llama.cpp calls run on one serial queue.
final class LlamaRuntime: @unchecked Sendable {
    static let shared = LlamaRuntime()

    enum Failure: Error, CustomStringConvertible {
        case libraryMissing(String), symbolMissing(String), modelMissing(String), loadFailed, contextFailed
        case tokenizeFailed, decodeFailed(Int32)

        var description: String {
            switch self {
            case .libraryMissing(let p): return "llama.cpp library not found (\(p))"
            case .symbolMissing(let s): return "llama.cpp symbol missing: \(s)"
            case .modelMissing(let p): return "model file not found (\(p))"
            case .loadFailed: return "model could not be loaded"
            case .contextFailed: return "model context could not be created"
            case .tokenizeFailed: return "prompt could not be tokenized"
            case .decodeFailed(let c): return "decode failed (\(c))"
            }
        }
    }

    /// Seconds of inactivity after which the model is unloaded.
    var idleUnloadAfter: TimeInterval = 30
    /// Context window in tokens. Prompts are short (one path or one disk summary), so this stays small.
    var contextTokens: UInt32 = 4096

    private let queue = DispatchQueue(label: "tidymac.llama", qos: .userInitiated)
    private var api: API?
    private var model: OpaquePointer?
    private var ctx: OpaquePointer?
    private var vocab: OpaquePointer?
    private var loadedPath: String?
    private var idleTimer: DispatchSourceTimer?

    var isLoaded: Bool { queue.sync { model != nil } }

    /// Runs one chat turn and returns the assistant text (thinking disabled, greedy decoding).
    func generate(modelPath: String, system: String, user: String, maxTokens: Int = 256,
                  stopAfterJSON: Bool = false) async throws -> String {
        try await withCheckedThrowingContinuation { cont in
            queue.async {
                do {
                    self.cancelIdleTimer()
                    try self.ensureLoaded(modelPath)
                    let text = try self.run(system: system, user: user, maxTokens: maxTokens, stopAfterJSON: stopAfterJSON)
                    self.scheduleIdleUnload()
                    cont.resume(returning: text)
                } catch {
                    self.scheduleIdleUnload()
                    cont.resume(throwing: error)
                }
            }
        }
    }

    /// Blocking variant for the worker process, which handles one request at a time.
    func generateBlocking(modelPath: String, system: String, user: String, maxTokens: Int = 256,
                          stopAfterJSON: Bool = false) throws -> String {
        try queue.sync {
            try ensureLoaded(modelPath)
            return try run(system: system, user: user, maxTokens: maxTokens, stopAfterJSON: stopAfterJSON)
        }
    }

    /// Frees the model and context right away (the dylibs stay mapped; their pages are clean and shared).
    func unload() {
        queue.sync { self.freeModel() }
    }

    // MARK: - Loading

    private func ensureLoaded(_ path: String) throws {
        if model != nil, loadedPath == path { return }
        freeModel()
        let api = try loadAPI()
        guard FileManager.default.fileExists(atPath: path) else { throw Failure.modelMissing(path) }

        var mp = api.modelDefaultParams()
        mp.n_gpu_layers = 99
        mp.load_mode = LLAMA_LOAD_MODE_MMAP  // weights stay file-backed, not counted as dirty memory
        guard let m = path.withCString({ api.loadModel($0, mp) }) else { throw Failure.loadFailed }

        var cp = api.contextDefaultParams()
        cp.n_ctx = contextTokens
        cp.n_batch = 512
        cp.n_ubatch = 512
        let threads = Int32(max(2, min(4, ProcessInfo.processInfo.activeProcessorCount / 2)))
        cp.n_threads = threads
        cp.n_threads_batch = threads
        cp.no_perf = true
        guard let c = api.initContext(m, cp) else {
            api.freeModel(m)
            throw Failure.contextFailed
        }
        model = m
        ctx = c
        vocab = api.modelVocab(m)
        loadedPath = path
    }

    private func freeModel() {
        guard let api else { return }
        if let ctx { api.freeContext(ctx) }
        if let model { api.freeModel(model) }
        ctx = nil
        model = nil
        vocab = nil
        loadedPath = nil
    }

    private func loadAPI() throws -> API {
        if let api { return api }
        let candidates = [
            ProcessInfo.processInfo.environment["TIDY_LLAMA_DIR"],
            Bundle.main.privateFrameworksPath,
            URL(fileURLWithPath: CommandLine.arguments[0]).resolvingSymlinksInPath()
                .deletingLastPathComponent().appendingPathComponent("../Frameworks").standardized.path,
        ].compactMap { $0 }.map { $0 + "/libllama.1.dylib" }
        guard let libPath = candidates.first(where: { FileManager.default.fileExists(atPath: $0) }),
              let handle = dlopen(libPath, RTLD_NOW | RTLD_LOCAL) else {
            throw Failure.libraryMissing(candidates.joined(separator: ", "))
        }
        let api = try API(handle)
        api.logSet({ _, _, _ in }, nil)  // keep llama.cpp quiet
        api.backendInit()
        self.api = api
        return api
    }

    // MARK: - Generation

    private func run(system: String, user: String, maxTokens: Int, stopAfterJSON: Bool) throws -> String {
        guard let api, let ctx, let vocab else { throw Failure.loadFailed }
        api.memoryClear(api.getMemory(ctx), true)

        // ChatML with an empty thinking block: the fine-tuned model answers directly.
        let prompt = "<|im_start|>system\n\(system)<|im_end|>\n<|im_start|>user\n\(user)<|im_end|>\n"
            + "<|im_start|>assistant\n<think>\n\n</think>\n\n"
        var tokens = try tokenize(prompt, api: api, vocab: vocab)
        let budget = Int(contextTokens) - maxTokens - 8
        if tokens.count > budget { tokens = Array(tokens.suffix(max(1, budget))) }

        var i = 0
        while i < tokens.count {
            let n = min(512, tokens.count - i)
            let rc = tokens.withUnsafeMutableBufferPointer { buf in
                api.decode(ctx, api.batchGetOne(buf.baseAddress! + i, Int32(n)))
            }
            if rc != 0 { throw Failure.decodeFailed(rc) }
            i += n
        }

        let nVocab = Int(api.vocabTokens(vocab))
        var out: [UInt8] = []
        var depth = 0
        var started = false
        var inString = false
        var escaped = false
        var piece = [CChar](repeating: 0, count: 64)
        for _ in 0..<maxTokens {
            guard let logits = api.logitsIth(ctx, -1) else { break }
            var best: Int32 = 0
            var bestValue = -Float.infinity
            for t in 0..<nVocab where logits[t] > bestValue {
                bestValue = logits[t]
                best = Int32(t)
            }
            if api.isEOG(vocab, best) { break }

            var len = api.tokenToPiece(vocab, best, &piece, Int32(piece.count), 0, false)
            if len < 0 {
                piece = [CChar](repeating: 0, count: Int(-len))
                len = api.tokenToPiece(vocab, best, &piece, Int32(piece.count), 0, false)
            }
            let bytes = piece.prefix(Int(max(0, len))).map { UInt8(bitPattern: $0) }
            out.append(contentsOf: bytes)

            if stopAfterJSON {
                for b in bytes {
                    if inString {
                        if escaped { escaped = false } else if b == 0x5C { escaped = true } else if b == 0x22 { inString = false }
                    } else if b == 0x22 { inString = true
                    } else if b == 0x7B { depth += 1; started = true
                    } else if b == 0x7D { depth -= 1 }
                }
                if started && depth <= 0 { break }
            }

            var next = best
            let rc = api.decode(ctx, api.batchGetOne(&next, 1))
            if rc != 0 { throw Failure.decodeFailed(rc) }
        }
        return String(decoding: out, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func tokenize(_ text: String, api: API, vocab: OpaquePointer) throws -> [llama_token] {
        let utf8Count = Int32(text.utf8.count)
        var tokens = [llama_token](repeating: 0, count: Int(utf8Count) + 16)
        var n = api.tokenize(vocab, text, utf8Count, &tokens, Int32(tokens.count), false, true)
        if n < 0 {
            tokens = [llama_token](repeating: 0, count: Int(-n))
            n = api.tokenize(vocab, text, utf8Count, &tokens, Int32(tokens.count), false, true)
        }
        guard n > 0 else { throw Failure.tokenizeFailed }
        return Array(tokens.prefix(Int(n)))
    }

    // MARK: - Idle unload

    private func scheduleIdleUnload() {
        cancelIdleTimer()
        let t = DispatchSource.makeTimerSource(queue: queue)
        t.schedule(deadline: .now() + idleUnloadAfter)
        t.setEventHandler { [weak self] in
            self?.freeModel()
            self?.cancelIdleTimer()
        }
        t.resume()
        idleTimer = t
    }

    private func cancelIdleTimer() {
        idleTimer?.cancel()
        idleTimer = nil
    }
}

// MARK: - dlsym table

private struct API {
    let backendInit: @convention(c) () -> Void
    let logSet: @convention(c) (ggml_log_callback?, UnsafeMutableRawPointer?) -> Void
    let modelDefaultParams: @convention(c) () -> llama_model_params
    let contextDefaultParams: @convention(c) () -> llama_context_params
    let loadModel: @convention(c) (UnsafePointer<CChar>?, llama_model_params) -> OpaquePointer?
    let freeModel: @convention(c) (OpaquePointer?) -> Void
    let initContext: @convention(c) (OpaquePointer?, llama_context_params) -> OpaquePointer?
    let freeContext: @convention(c) (OpaquePointer?) -> Void
    let modelVocab: @convention(c) (OpaquePointer?) -> OpaquePointer?
    let vocabTokens: @convention(c) (OpaquePointer?) -> Int32
    let tokenize: @convention(c) (OpaquePointer?, UnsafePointer<CChar>?, Int32, UnsafeMutablePointer<llama_token>?, Int32, Bool, Bool) -> Int32
    let tokenToPiece: @convention(c) (OpaquePointer?, llama_token, UnsafeMutablePointer<CChar>?, Int32, Int32, Bool) -> Int32
    let batchGetOne: @convention(c) (UnsafeMutablePointer<llama_token>?, Int32) -> llama_batch
    let decode: @convention(c) (OpaquePointer?, llama_batch) -> Int32
    let logitsIth: @convention(c) (OpaquePointer?, Int32) -> UnsafeMutablePointer<Float>?
    let isEOG: @convention(c) (OpaquePointer?, llama_token) -> Bool
    let getMemory: @convention(c) (OpaquePointer?) -> OpaquePointer?
    let memoryClear: @convention(c) (OpaquePointer?, Bool) -> Void

    init(_ h: UnsafeMutableRawPointer) throws {
        func sym<T>(_ name: String, _: T.Type) throws -> T {
            guard let p = dlsym(h, name) else { throw LlamaRuntime.Failure.symbolMissing(name) }
            return unsafeBitCast(p, to: T.self)
        }
        backendInit = try sym("llama_backend_init", (@convention(c) () -> Void).self)
        logSet = try sym("llama_log_set", (@convention(c) (ggml_log_callback?, UnsafeMutableRawPointer?) -> Void).self)
        modelDefaultParams = try sym("llama_model_default_params", (@convention(c) () -> llama_model_params).self)
        contextDefaultParams = try sym("llama_context_default_params", (@convention(c) () -> llama_context_params).self)
        loadModel = try sym("llama_model_load_from_file", (@convention(c) (UnsafePointer<CChar>?, llama_model_params) -> OpaquePointer?).self)
        freeModel = try sym("llama_model_free", (@convention(c) (OpaquePointer?) -> Void).self)
        initContext = try sym("llama_init_from_model", (@convention(c) (OpaquePointer?, llama_context_params) -> OpaquePointer?).self)
        freeContext = try sym("llama_free", (@convention(c) (OpaquePointer?) -> Void).self)
        modelVocab = try sym("llama_model_get_vocab", (@convention(c) (OpaquePointer?) -> OpaquePointer?).self)
        vocabTokens = try sym("llama_vocab_n_tokens", (@convention(c) (OpaquePointer?) -> Int32).self)
        tokenize = try sym("llama_tokenize", (@convention(c) (OpaquePointer?, UnsafePointer<CChar>?, Int32, UnsafeMutablePointer<llama_token>?, Int32, Bool, Bool) -> Int32).self)
        tokenToPiece = try sym("llama_token_to_piece", (@convention(c) (OpaquePointer?, llama_token, UnsafeMutablePointer<CChar>?, Int32, Int32, Bool) -> Int32).self)
        batchGetOne = try sym("llama_batch_get_one", (@convention(c) (UnsafeMutablePointer<llama_token>?, Int32) -> llama_batch).self)
        decode = try sym("llama_decode", (@convention(c) (OpaquePointer?, llama_batch) -> Int32).self)
        logitsIth = try sym("llama_get_logits_ith", (@convention(c) (OpaquePointer?, Int32) -> UnsafeMutablePointer<Float>?).self)
        isEOG = try sym("llama_vocab_is_eog", (@convention(c) (OpaquePointer?, llama_token) -> Bool).self)
        getMemory = try sym("llama_get_memory", (@convention(c) (OpaquePointer?) -> OpaquePointer?).self)
        memoryClear = try sym("llama_memory_clear", (@convention(c) (OpaquePointer?, Bool) -> Void).self)
    }
}

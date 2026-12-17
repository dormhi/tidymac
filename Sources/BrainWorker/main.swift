// TidymacBrain: the helper process that runs Tidymac's language model.
//
// The app starts it only when the model is needed and talks to it over stdin/stdout, one JSON object per line.
// It exits after `TIDY_BRAIN_IDLE` seconds (default 30) without a request, or when stdin closes, so every byte the
// model, Metal and llama.cpp used goes back to the system. A crash here never takes the app down.
import Foundation

struct Request: Decodable {
    var model: String
    var system: String
    var user: String
    var maxTokens: Int?
    var stopAfterJSON: Bool?
}

struct Response: Encodable {
    var text: String?
    var error: String?
    var millis: Int
}

setvbuf(stdout, nil, _IOLBF, 0)
signal(SIGPIPE, SIG_IGN)

let idleLimit = Double(ProcessInfo.processInfo.environment["TIDY_BRAIN_IDLE"] ?? "") ?? 30
let lock = NSLock()
nonisolated(unsafe) var lastActivity = Date()
nonisolated(unsafe) var busy = false

Thread.detachNewThread {
    while true {
        Thread.sleep(forTimeInterval: 1)
        lock.lock()
        let idleFor = Date().timeIntervalSince(lastActivity)
        let working = busy
        lock.unlock()
        if !working && idleFor > idleLimit { exit(0) }
    }
}

let encoder = JSONEncoder()
while let line = readLine(strippingNewline: true) {
    guard !line.isEmpty else { continue }
    lock.lock(); busy = true; lock.unlock()
    let start = Date()
    var response: Response
    do {
        let req = try JSONDecoder().decode(Request.self, from: Data(line.utf8))
        let text = try LlamaRuntime.shared.generateBlocking(modelPath: req.model, system: req.system, user: req.user,
                                                            maxTokens: req.maxTokens ?? 256,
                                                            stopAfterJSON: req.stopAfterJSON ?? false)
        response = Response(text: text, error: nil, millis: Int(Date().timeIntervalSince(start) * 1000))
    } catch {
        response = Response(text: nil, error: "\(error)", millis: Int(Date().timeIntervalSince(start) * 1000))
    }
    if let data = try? encoder.encode(response), let s = String(data: data, encoding: .utf8) {
        print(s)
    }
    lock.lock(); busy = false; lastActivity = Date(); lock.unlock()
}
exit(0)

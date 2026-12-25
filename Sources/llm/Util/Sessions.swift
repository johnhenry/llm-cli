import Foundation

/// A running llm process that `llm ps` lists and `llm stop` can stop.
struct Session: Equatable {
    enum Kind: Equatable {
        case server(port: String)
        case chat
        case tools
        case generate
    }

    let pid: pid_t
    let kind: Kind

    /// What a command line (without the program name) is running, if it is a session.
    static func kind(of arguments: [String]) -> Kind? {
        switch arguments.first {
        case "serve", "s":
            let option = arguments.lastIndex { $0 == "--port" || $0 == "-p" }
            let port = option.flatMap { $0 + 1 < arguments.count ? arguments[$0 + 1] : nil }
            return .server(port: port ?? "8765")
        case "chat", "c", "run":
            return .chat
        case "tools", "t":
            return .tools
        case "generate", "gen", "g":
            return .generate
        default:
            return nil
        }
    }

    /// The other llm sessions of this user.
    ///
    /// Looks at the program and its arguments, not at the text of the command
    /// line: "vllm serve" and "vim llm serve.md" are not ours to stop.
    static func running() -> [Session] {
        var pids = [pid_t](repeating: 0, count: Int(proc_listallpids(nil, 0)) + 64)
        let count = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.stride))

        return pids.prefix(Int(max(count, 0))).sorted().compactMap { pid in
            guard pid > 0, pid != getpid(),
                  let (program, arguments) = commandLine(of: pid),
                  URL(fileURLWithPath: program).lastPathComponent == "llm",
                  let kind = kind(of: arguments) else {
                return nil
            }
            return Session(pid: pid, kind: kind)
        }
    }

    /// The program path and its arguments; nil for processes of other users.
    static func commandLine(of pid: pid_t) -> (program: String, arguments: [String])? {
        var name = [CTL_KERN, KERN_PROCARGS2, pid]
        var size = 0
        guard sysctl(&name, 3, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var buffer = [UInt8](repeating: 0, count: size)
        guard sysctl(&name, 3, &buffer, &size, nil, 0) == 0,
              size > MemoryLayout<Int32>.size else { return nil }

        // Layout: argc, program path, NUL padding, argv[0], argv[1], ...
        let argc = Int(buffer.withUnsafeBytes { $0.loadUnaligned(as: Int32.self) })
        var rest = buffer[MemoryLayout<Int32>.size..<size]

        func nextString() -> String {
            let bytes = rest.prefix { $0 != 0 }
            rest = rest.dropFirst(bytes.count + 1)
            return String(decoding: bytes, as: UTF8.self)
        }

        let program = nextString()
        rest = rest.drop { $0 == 0 }
        guard argc > 0 else { return (program, []) }
        _ = nextString() // argv[0]
        return (program, (0..<argc - 1).map { _ in nextString() })
    }

    func stop() -> Bool {
        kill(pid, SIGTERM) == 0
    }
}

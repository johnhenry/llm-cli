import Foundation

enum Editor {
    /// Opens a file in $EDITOR (nano if unset) and waits; returns the exit status.
    ///
    /// Not `Process`: it starts the child in a new process group, and a child
    /// outside the terminal's foreground group is stopped when it reads a key.
    static func open(
        _ file: URL,
        editor: String = ProcessInfo.processInfo.environment["EDITOR"] ?? ""
    ) throws -> Int32 {
        // The value may be a path, perhaps with a space in it, or a command
        // with arguments ("code --wait"), which sh splits the way git does.
        let script = """
        if [ -f "$2" ] && [ -x "$2" ]; then "$2" "$1"; else eval "${2:-nano} \\"\\$1\\""; fi
        """
        let arguments = ["sh", "-c", script, "sh", file.path, editor]
        var argv: [UnsafeMutablePointer<CChar>?] = arguments.map { strdup($0) } + [nil]
        defer { argv.forEach { free($0) } }

        // Swift runs async code on threads that block signals. The editor would
        // inherit that and miss Ctrl-C, Ctrl-Z and window size changes.
        var attributes: posix_spawnattr_t?
        posix_spawnattr_init(&attributes)
        defer { posix_spawnattr_destroy(&attributes) }
        var noSignals = sigset_t()
        sigemptyset(&noSignals)
        posix_spawnattr_setsigmask(&attributes, &noSignals)
        var defaults = sigset_t()
        sigemptyset(&defaults)
        sigaddset(&defaults, SIGINT)
        sigaddset(&defaults, SIGQUIT)
        posix_spawnattr_setsigdefault(&attributes, &defaults)
        posix_spawnattr_setflags(&attributes, Int16(POSIX_SPAWN_SETSIGMASK | POSIX_SPAWN_SETSIGDEF))

        // Ctrl-C belongs to the editor while it is open
        let previousInterrupt = signal(SIGINT, SIG_IGN)
        let previousQuit = signal(SIGQUIT, SIG_IGN)
        defer {
            signal(SIGINT, previousInterrupt)
            signal(SIGQUIT, previousQuit)
        }

        var pid: pid_t = 0
        let error = posix_spawn(&pid, "/bin/sh", nil, &attributes, &argv, environ)
        guard error == 0 else {
            throw POSIXError(POSIXErrorCode(rawValue: error) ?? .EINVAL)
        }

        var status: Int32 = 0
        while waitpid(pid, &status, 0) == -1 {
            guard errno == EINTR else {
                throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EINVAL)
            }
        }
        let endedBy = status & 0x7f
        return endedBy == 0 ? (status >> 8) & 0xff : 128 + endedBy
    }
}

import Foundation

enum Editor {
    /// Opens a file in $EDITOR (nano if unset) and waits; returns the exit status.
    ///
    /// Not `Process`: it starts the child in a new process group, and a child
    /// outside the terminal's foreground group is stopped when it reads a key.
    static func open(_ file: URL) throws -> Int32 {
        // Through sh, because $EDITOR may hold arguments: "code --wait"
        let arguments = ["sh", "-c", "${EDITOR:-nano} \"$1\"", "sh", file.path]
        var argv: [UnsafeMutablePointer<CChar>?] = arguments.map { strdup($0) } + [nil]
        defer { argv.forEach { free($0) } }

        var pid: pid_t = 0
        let error = posix_spawn(&pid, "/bin/sh", nil, nil, &argv, environ)
        guard error == 0 else {
            throw POSIXError(POSIXErrorCode(rawValue: error) ?? .EINVAL)
        }

        var status: Int32 = 0
        while waitpid(pid, &status, 0) == -1 {
            guard errno == EINTR else {
                throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EINVAL)
            }
        }
        let signal = status & 0x7f
        return signal == 0 ? (status >> 8) & 0xff : 128 + signal
    }
}

import Foundation
import SwaypadCore

// Run by coding agents' hooks. Anything printed could end up in the agent's context and a
// failing status could block it, so this prints nothing and always exits 0.
signal(SIGPIPE, SIG_IGN)
signal(SIGALRM) { _ in _exit(0) }
alarm(2)

let agent = CommandLine.arguments.dropFirst().first.flatMap(HookIntake.agent(argument:))
if let agent {
    var input = Data()
    var truncated = false
    var chunk = [UInt8](repeating: 0, count: 1 << 16)
    while true {
        let n = read(STDIN_FILENO, &chunk, chunk.count)
        if n <= 0 { break }
        // Keep draining past the limit so the agent's write never fails.
        if input.count + n <= HookIntake.maxInput { input.append(contentsOf: chunk[0..<n]) } else { truncated = true }
    }
    let home = ProcessInfo.processInfo.environment["HOME"].map { URL(fileURLWithPath: $0) } ?? FileManager.default.homeDirectoryForCurrentUser
    HookIntake.record(agent: agent, input: input, truncated: truncated, support: EnginePaths(home: home, helper: home).support,
                      environment: ProcessInfo.processInfo.environment)
}
exit(0)

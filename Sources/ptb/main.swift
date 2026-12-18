import Foundation
import PTBControl

signal(SIGPIPE, SIG_IGN)
let run = PTBCommandLine.main(arguments: Array(CommandLine.arguments.dropFirst()),
                              environment: ProcessInfo.processInfo.environment)
FileHandle.standardOutput.write(Data(run.out.utf8))
FileHandle.standardError.write(Data(run.err.utf8))
exit(run.code)

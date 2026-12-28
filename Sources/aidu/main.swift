import AiduCore
import Darwin
import Foundation

let arguments = Array(CommandLine.arguments.dropFirst())
if arguments == [AppleIntelligence.sizeArgument] { AppleIntelligence.printSizeAndExit() }

let command: Command
switch Command.parse(arguments) {
case .run(let parsed): command = parsed
case .help:
    print(Command.help)
    exit(0)
case .version:
    print(version)
    exit(0)
case .mistake(let text):
    fputs(text + "\n", stderr)
    exit(2)
}

let report = Terminal.whileWaiting("Adding it up…") { Footprint.measureEverything(askedBy: Bundle.main.executableURL) }
print(try command.text(for: report, in: Terminal.style))

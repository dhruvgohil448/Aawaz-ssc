// Run from the repository root with swift Tools/Awaaz.swift help.
import Foundation

struct Failure: Error, CustomStringConvertible {
    let description: String
    init(_ message: String) { description = message }
}

let files = FileManager.default
let root = URL(fileURLWithPath: files.currentDirectoryPath)
let build = root.appendingPathComponent(".build")
let project = ["-project", "Awaaz.xcodeproj", "-scheme", "Awaaz"]
#if arch(arm64)
let mac = "platform=macOS,arch=arm64"
#else
let mac = "platform=macOS,arch=x86_64"
#endif
let signing = ["CODE_SIGN_IDENTITY=-", "CODE_SIGN_STYLE=Manual"]

@discardableResult
func run(_ executable: String, _ arguments: [String], capture: Bool = false, log: URL? = nil) throws -> String {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: executable)
    process.arguments = arguments
    var environment = ProcessInfo.processInfo.environment
    let xcode = "/Applications/Xcode.app/Contents/Developer"
    if environment["DEVELOPER_DIR"] == nil, files.fileExists(atPath: xcode),
       (try? files.destinationOfSymbolicLink(atPath: "/var/db/xcode_select_link"))?.contains("CommandLineTools") == true {
        environment["DEVELOPER_DIR"] = xcode
    }
    process.environment = environment
    let pipe = Pipe()
    if capture { process.standardOutput = pipe }
    if let log {
        guard files.createFile(atPath: log.path, contents: nil) else { throw Failure("Cannot create \(log.path)") }
        let handle = try FileHandle(forWritingTo: log)
        process.standardOutput = handle
        process.standardError = handle
    }
    try process.run()
    let output = capture ? String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self) : ""
    process.waitUntilExit()
    guard process.terminationStatus == 0 else {
        throw Failure("\(arguments.first ?? executable) failed (\(process.terminationStatus)) \(log?.path ?? output)")
    }
    return output
}

func xcode(_ args: [String], log: URL? = nil) throws {
    try run("/usr/bin/xcrun", ["xcodebuild"] + project + args, log: log)
}

// Overlay Vision imports in a separate test bundle. Never mutate the shipping library.
func stage(_ media: URL) throws {
    let source = root.appendingPathComponent("Awaaz/Media")
    try files.createDirectory(at: media, withIntermediateDirectories: true)
    for name in ["Everyday.txt", "Signs", "Letters"] {
        try files.copyItem(at: source.appendingPathComponent(name), to: media.appendingPathComponent(name))
    }
    let manifest = media.appendingPathComponent("Signs/dictionary.json")
    guard var entries = try JSONSerialization.jsonObject(with: Data(contentsOf: manifest)) as? [String:[String:Any]] else {
        throw Failure("Invalid dictionary")
    }
    var imported = 0
    for folder in ["Signs","Letters"] {
        let inputs = build.appendingPathComponent("Vision/" + folder)
        guard files.fileExists(atPath: inputs.path) else { continue }
        for input in try files.contentsOfDirectory(at: inputs, includingPropertiesForKeys: nil) where input.pathExtension == "pose" {
            let output = media.appendingPathComponent(folder).appendingPathComponent(input.lastPathComponent)
            let data = try Data(contentsOf: input)
            let count = data.count / 264
            guard files.fileExists(atPath: output.path), data.count % 264 == 0,
                  folder == "Letters" ? count == 1 : count > 1 else { throw Failure("Invalid track \(input.path)") }
            if folder == "Signs" {
                let name = input.deletingPathExtension().lastPathComponent
                let keys = entries.keys.filter { entries[$0]?["name"] as? String == name }
                guard !keys.isEmpty else { throw Failure("Unknown sign \(name)") }
                for key in keys { entries[key]?["count"] = count }
            }
            try data.write(to: output, options: .atomic)
            imported += 1
        }
    }
    guard imported > 0 else { throw Failure("Import at least one Vision track first") }
    try JSONSerialization.data(withJSONObject: entries, options: [.prettyPrinted,.sortedKeys,.withoutEscapingSlashes]).write(to: manifest)
    print("Checking \(imported) Vision replacements in \(media.path)")
}

func check(_ playback: Bool, vision: Bool = false) throws {
    let dir = build.appendingPathComponent(vision ? "VisionReview-" + UUID().uuidString : "Checks")
    try files.createDirectory(at: dir, withIntermediateDirectories: true)
    let media = dir.appendingPathComponent("Media")
    let source = root.appendingPathComponent("Awaaz/Media")
    if vision {
        try stage(media)
    } else if !files.fileExists(atPath: media.path) {
        try files.createSymbolicLink(at: media, withDestinationURL: source)
    } else if media.resolvingSymlinksInPath().path != source.resolvingSymlinksInPath().path {
        throw Failure("Unexpected media path at \(media.path)")
    }
    let tool = dir.appendingPathComponent(playback ? "Playback" : "TranslationTests")
    let names = ["Phrases", "MotionTrack", "Languages", "SignMatcher"] + (playback ? ["ReadAloud", "LanguageInput", "Components"] : [])
    var args = ["swiftc", "-module-cache-path", build.appendingPathComponent("Checks/Modules").path]
    if playback { args += ["-D", "PLAYBACK_CHECK"] }
    args += names.map { "Awaaz/\($0).swift" }
    args += [playback ? "Tests/Playback.swift" : "Tests/main.swift", "-o", tool.path]
    try run("/usr/bin/xcrun", args)
    try run(tool.path, [])
}

func test(_ arguments: [String]) throws {
    let targets = arguments.filter { !$0.hasPrefix("--only=") }
    let selected = arguments.filter { $0.hasPrefix("--only=") }.map {
        "-only-testing:AwaazUITests/AwaazUITests/" + $0.dropFirst(7)
    }
    guard !targets.isEmpty else { throw Failure("Specify mac or a simulator UUID") }
    let out = build.appendingPathComponent("QA-" + UUID().uuidString)
    try files.createDirectory(at: out, withIntermediateDirectories: true)
    print(out.path)
    var failures = [String]()
    for target in targets {
        guard target == "mac" || UUID(uuidString: target) != nil else { throw Failure("Expected mac or simulator UUID") }
        let isMac = target == "mac"
        let log = out.appendingPathComponent(target + ".log")
        let destination = isMac ? mac : "platform=iOS Simulator,id=" + target
        let args = ["-destination", destination, "-jobs", "2", "-derivedDataPath",
                    isMac ? ".build/RedesignMac" : ".build/RedesignSim", "-parallel-testing-enabled", "NO",
                    "-resultBundlePath", out.appendingPathComponent(target + ".xcresult").path]
        let options = isMac ? signing : ["-collect-test-diagnostics", "never"]
        do { try xcode(args + options + selected + ["test"], log: log) }
        catch { failures.append(String(describing: error)) }
        for line in try String(contentsOf: log, encoding: .utf8).split(separator: "\n")
            where line.contains("error:") || line.hasPrefix("Test Case") || line.contains("** TEST") {
            print(line.prefix(245))
        }
    }
    if !failures.isEmpty { throw Failure(failures.joined(separator: "\n")) }
}

func verify(_ path: String) throws {
    var app = URL(fileURLWithPath: path)
    if app.pathExtension == "xcarchive" { app.appendPathComponent("Products/Applications/Awaaz.app") }
    let desktop = files.fileExists(atPath: app.appendingPathComponent("Contents").path)
    let resources = desktop ? app.appendingPathComponent("Contents/Resources") : app
    let binary = app.appendingPathComponent(desktop ? "Contents/MacOS/Awaaz" : "Awaaz")
    let info = app.appendingPathComponent(desktop ? "Contents/Info.plist" : "Info.plist")
    let privacy = resources.appendingPathComponent("PrivacyInfo.xcprivacy")
    try run("/usr/bin/plutil", ["-lint", info.path, privacy.path])
    let plist = try PropertyListSerialization.propertyList(from: Data(contentsOf: info), format: nil) as? [String: Any]
    for key in ["CFBundleIdentifier","NSCameraUsageDescription","NSMicrophoneUsageDescription","NSSpeechRecognitionUsageDescription"] {
        guard let value = plist?[key] as? String, !value.isEmpty else { throw Failure("Missing \(key)") }
    }
    let media = root.appendingPathComponent("Awaaz/Media")
    for name in ["PrivacyInfo.xcprivacy", "Credits.txt", "Everyday.txt", "Signs", "Letters"] {
        let source = name == "PrivacyInfo.xcprivacy" ? root.appendingPathComponent("Awaaz") : media
        try run("/usr/bin/diff", ["-rq", "-x", ".DS_Store", source.appendingPathComponent(name).path, resources.appendingPathComponent(name).path])
    }
    // Xcode re-encodes PNGs, so compare decoded dimensions and transparency.
    func properties(_ url: URL) throws -> [Substring] {
        let output = try run("/usr/bin/sips", ["-g","pixelWidth","-g","pixelHeight","-g","hasAlpha",url.path], capture: true)
        let values = output.split(separator: "\n").dropFirst()
        guard values.count == 3, !output.contains("<nil>") else { throw Failure("Invalid image \(url.path)") }
        return Array(values)
    }
    for name in ["Pair.png","Mira.png"] {
        guard try properties(media.appendingPathComponent(name)) == properties(resources.appendingPathComponent(name)) else {
            throw Failure("Mismatched image \(name)")
        }
    }
    for name in try files.subpathsOfDirectory(atPath: app.path) {
        let lower = name.lowercased()
        if lower.contains("whisper") || lower.contains("mediapipe") || lower.contains(".mlmodel") ||
            [".py",".sh",".bin",".mlpackage",".framework",".webp",".mp3",".xctest"].contains(where: lower.hasSuffix) {
            throw Failure("Unexpected embedded item \(name)")
        }
    }
    let links = try run("/usr/bin/xcrun", ["otool", "-L", binary.path], capture: true)
    for line in links.split(separator: "\n") where line.first?.isWhitespace == true {
        let path = line.trimmingCharacters(in: .whitespaces)
        guard path.hasPrefix("/System/Library/") || path.hasPrefix("/usr/lib/") else { throw Failure("Unexpected link \(path)") }
    }
    print("Verified resources, permissions, privacy manifest and system library paths.")
}

let help = """
swift Tools/Awaaz.swift run                  Build and open the Mac app
swift Tools/Awaaz.swift check                Run offline motion and language checks
swift Tools/Awaaz.swift check-vision         Test staged poses in a copy of the library
swift Tools/Awaaz.swift playback             Run local audio checks
swift Tools/Awaaz.swift test mac|UUID ...    Run UI tests, optionally with --only=testName
swift Tools/Awaaz.swift verify PATH          Inspect an app or archive
swift Tools/Awaaz.swift release              Build and verify an unsigned iOS app
"""
do {
    let args = Array(CommandLine.arguments.dropFirst())
    switch args.first {
    case "run":
        try xcode(["-configuration","Debug","-destination",mac,"-derivedDataPath",build.path] + signing + ["build"])
        try run("/usr/bin/open", [build.appendingPathComponent("Build/Products/Debug/Awaaz.app").path])
    case "check": try check(false)
    case "check-vision": try check(false, vision: true)
    case "playback": try check(true)
    case "test" where args.count > 1: try test(Array(args.dropFirst()))
    case "verify" where args.count == 2: try verify(args[1])
    case "release":
        let dir = build.appendingPathComponent("RedesignRelease")
        try xcode(["-configuration","Release","-destination","generic/platform=iOS","-derivedDataPath",dir.path,
                   "CODE_SIGNING_ALLOWED=NO","build"])
        try verify(dir.appendingPathComponent("Build/Products/Release-iphoneos/Awaaz.app").path)
    case "help", nil: print(help)
    default: throw Failure(help)
    }
} catch {
    FileHandle.standardError.write(Data("\(error)\n".utf8))
    exit(1)
}

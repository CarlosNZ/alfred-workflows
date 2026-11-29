// Photos Workflow helper: reads the Photos library with PhotoKit for the workflow's
// Script Filters and Grid View, and writes thumbnails to the workflow's cache.
//
// It is an app, not a bare binary, because Photos access is granted per app and Alfred has no
// usage string for Photos. scripts/run-helper.zsh launches it through LaunchServices, so it
// holds its own permission, and reads its stdout from a named pipe.
//
// Usage: photos-workflow <mode> <cache dir> [input] [keyword]
//   albums     Script Filter: albums whose name or folder matches input
//   photos     Script Filter: photos matching input (dates, fav, video, …)
//   grid       Grid View: the photos for input, "album:<id>" or "query:<text>"
//   authorize  asks macOS for access and waits for the answer
//
// keyword is the Script Filter's keyword, used to rerun the search after access is granted.

import Foundation

signal(SIGPIPE, SIG_IGN)

let args = Array(CommandLine.arguments.dropFirst())
guard args.count >= 2 else {
    FileHandle.standardError.write("usage: photos-workflow <mode> <cache dir> [input] [keyword]\n".data(using: .utf8)!)
    exit(64)
}
let mode = args[0]
let cache = Cache(root: args[1])
let input = args.count > 2 ? args[2] : ""
let keyword = args.count > 3 ? args[3] : ""
Log.write("\(mode) '\(input)'")

if mode == "authorize" {
    Log.write("authorize: \(Access.request().rawValue)")
    exit(0)
}

guard Access.granted else {
    Alfred.write(Access.items(rerun: [keyword, input].filter { !$0.isEmpty }.joined(separator: " ")))
    exit(0)
}

switch mode {
case "albums": Albums.run(input, cache: cache)
case "photos": PhotoSearch.run(input, cache: cache)
case "grid": Grid.run(input, cache: cache)
default:
    Alfred.write([Alfred.message("Unknown helper mode “\(mode)”")])
    exit(64)
}
Log.write("done")

import Photos

/// Photos library permission. macOS records it for this helper app, not for Alfred.
enum Access {
    static var status: PHAuthorizationStatus { PHPhotoLibrary.authorizationStatus(for: .readWrite) }
    static var granted: Bool { status == .authorized || status == .limited }

    /// The result shown in place of a search while the helper has no access. Asking is an action
    /// the user takes, not something a Script Filter does: macOS can take a while to show its
    /// prompt, and Alfred would sit waiting for the Script Filter meanwhile.
    /// `rerun` is the search to reopen Alfred on once access is granted.
    static func items(rerun: String) -> [[String: Any]] {
        switch status {
        case .notDetermined:
            return [[
                "title": "Allow access to your photos",
                "subtitle": "↩ to ask macOS, then allow “Photos Workflow” to access your photos",
                "arg": rerun,
                "variables": ["action": "authorize"],
            ]]
        case .restricted:
            return [Alfred.message("Photos access isn’t allowed on this Mac",
                                   "A configuration profile or Screen Time setting blocks it")]
        default:
            return [[
                "title": "Photos access is turned off",
                "subtitle": "↩ to open Privacy & Security settings, then turn on Photos Workflow",
                "arg": "x-apple.systempreferences:com.apple.preference.security?Privacy_Photos",
                "variables": ["action": "settings"],
            ]]
        }
    }

    /// Asks macOS for access (showing its prompt the first time) and waits for the answer.
    static func request() -> PHAuthorizationStatus {
        let done = DispatchSemaphore(value: 0)
        var result = status
        PHPhotoLibrary.requestAuthorization(for: .readWrite) { s in
            result = s
            done.signal()
        }
        done.wait()
        return result
    }
}

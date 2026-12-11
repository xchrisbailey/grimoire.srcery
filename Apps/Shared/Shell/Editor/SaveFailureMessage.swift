import Foundation

/// What went wrong saving `name`, for the banner above the editor and the alert that offers to discard.
func saveFailureMessage(_ error: Error, name: String) -> String {
    let code = (error as? CocoaError)?.code
    if code == .fileWriteNoPermission || code == .fileWriteVolumeReadOnly {
        return String(localized: "Couldn't save \(name). The folder is read-only.")
    }
    return String(localized: "Couldn't save \(name). \(error.localizedDescription)")
}

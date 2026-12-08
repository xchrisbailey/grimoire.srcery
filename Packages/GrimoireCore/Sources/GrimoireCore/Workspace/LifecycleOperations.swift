import Foundation

struct LifecycleOperations {
    private var trashImpl: (URL, (any NSFilePresenter)?) throws -> URL? = {
        try FileOperations.moveToTrash($0, filePresenter: $1)
    }
    private var renameImpl: (URL, String, (any NSFilePresenter)?) throws -> URL = {
        try FileOperations.rename($0, to: $1, filePresenter: $2)
    }
    private var moveImpl: (URL, URL, (any NSFilePresenter)?) throws -> URL = {
        try FileOperations.move($0, into: $1, filePresenter: $2)
    }

    var trash: (URL) throws -> URL? {
        get { { try trashImpl($0, nil) } }
        set { trashImpl = { url, _ in try newValue(url) } }
    }
    var rename: (URL, String) throws -> URL {
        get { { try renameImpl($0, $1, nil) } }
        set { renameImpl = { url, name, _ in try newValue(url, name) } }
    }
    var move: (URL, URL) throws -> URL {
        get { { try moveImpl($0, $1, nil) } }
        set { moveImpl = { url, folder, _ in try newValue(url, folder) } }
    }
    var caseSensitiveNames: (URL) -> Bool? = LifecyclePath.volumeCaseSensitiveNames
    var isSameVolume: (URL, URL) throws -> Bool = {
        try LifecycleIdentity($0).device == LifecycleIdentity($1).device
    }

    func performTrash(_ url: URL, filePresenter: (any NSFilePresenter)? = nil) throws -> URL? {
        try trashImpl(url, filePresenter)
    }

    func performRename(_ url: URL, to name: String, filePresenter: (any NSFilePresenter)? = nil) throws -> URL {
        try renameImpl(url, name, filePresenter)
    }

    func performMove(_ url: URL, into folder: URL, filePresenter: (any NSFilePresenter)? = nil) throws -> URL {
        try moveImpl(url, folder, filePresenter)
    }
}

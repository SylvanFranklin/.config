import CoreServices
import Foundation

enum Dictionary {
    private typealias CopyAvailable = @convention(c) () -> Unmanaged<CFSet>?
    private typealias GetName = @convention(c) (AnyObject) -> Unmanaged<CFString>?
    /// The text of a word's entry; nil = every active dictionary, in the order of Dictionary.app.
    /// Safe on any thread: the word index reads the whole dictionary through it.
    nonisolated static func text(_ word: String, in dict: DCSDictionary?) -> String? {
        let length = (word as NSString).length
        return DCSCopyTextDefinition(dict, word as CFString, CFRange(location: 0, length: length))?
            .takeRetainedValue() as String?
    }

    /// The first installed dictionary whose name contains `name`.
    nonisolated static func find(named name: String) -> DCSDictionary? {
        var found: DCSDictionary?
        let handle = dlopen(nil, RTLD_NOW)
        if let a = dlsym(handle, "DCSCopyAvailableDictionaries"), let n = dlsym(handle, "DCSDictionaryGetName"),
           let all = unsafeBitCast(a, to: CopyAvailable.self)()?.takeRetainedValue() as NSSet? {
            let getName = unsafeBitCast(n, to: GetName.self)
            let named = all.allObjects.map { d in (d as AnyObject, getName(d as AnyObject)?.takeUnretainedValue() as String? ?? "") }
            // Prefer an exact name, then the shortest name containing the text.
            let match = named.first { $0.1 == name }
                ?? named.filter { $0.1.localizedCaseInsensitiveContains(name) }.min { $0.1.count < $1.1.count }
            found = match.map { unsafeBitCast($0.0, to: DCSDictionary.self) }
        }
        return found
    }
}

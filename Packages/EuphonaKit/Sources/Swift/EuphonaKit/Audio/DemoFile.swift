#if DEBUG
import Foundation

public enum DemoFile {
    public static func url(for key: String) -> URL? {
        UserDefaults.standard.string(forKey: key).map { path in
            path.hasPrefix("/") ? URL(filePath: path) : Bundle.main.bundleURL.appending(path: path)
        }
    }
}
#endif

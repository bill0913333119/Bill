import Foundation

/// 本機儲存：偏好設定與最後一次成功取得的匯率，只存在裝置上。
struct LocalStore {
    var directory: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("OneFX", isDirectory: true)
    }()

    enum File: String { case preferences, rates, history }

    private func url(_ file: File) -> URL { directory.appendingPathComponent(file.rawValue + ".json") }

    func load<T: Decodable>(_ type: T.Type, _ file: File) -> T? {
        guard let data = try? Data(contentsOf: url(file)) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    func save<T: Encodable>(_ value: T, _ file: File) {
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try JSONEncoder().encode(value).write(to: url(file), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        } catch {
            NSLog("OneFX 儲存失敗：%@", error.localizedDescription)
        }
    }
}

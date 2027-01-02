import Foundation

// 手动触发的 GitHub Releases 更新检查（不做任何后台静默联网）
enum UpdateCheckResult: Equatable {
    case upToDate(version: String)
    case updateAvailable(version: String, url: String)
    case failed(message: String)
}

enum UpdateChecker {
    private static let latestReleaseAPI = URL(string: "https://api.github.com/repos/dzwin/righty/releases/latest")!

    private struct GitHubRelease: Decodable {
        let tag_name: String
        let html_url: String
    }

    static func checkLatest(currentVersion: String, lang: AppLanguage, completion: @escaping (UpdateCheckResult) -> Void) {
        var request = URLRequest(url: latestReleaseAPI, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("Righty/\(currentVersion)", forHTTPHeaderField: "User-Agent")

        URLSession.shared.dataTask(with: request) { data, response, error in
            let result: UpdateCheckResult
            if let error {
                result = .failed(message: L10n.t("检查失败：\(error.localizedDescription)", "Check failed: \(error.localizedDescription)", lang: lang))
            } else if let http = response as? HTTPURLResponse, http.statusCode != 200 {
                if http.statusCode == 403 || http.statusCode == 429 {
                    result = .failed(message: L10n.t(
                        "GitHub API 请求频率受限（HTTP \(http.statusCode)），请稍后再试或直接访问 GitHub Releases：\n\(VersionCompare.fallbackReleasePageURL)",
                        "GitHub API rate limit reached (HTTP \(http.statusCode)). Try again later or open GitHub Releases:\n\(VersionCompare.fallbackReleasePageURL)",
                        lang: lang
                    ))
                } else if http.statusCode == 404 {
                    result = .failed(message: L10n.t(
                        "暂未找到正式发布版本（HTTP 404），可前往 GitHub Releases 查看：\n\(VersionCompare.fallbackReleasePageURL)",
                        "No published release found (HTTP 404). Visit GitHub Releases:\n\(VersionCompare.fallbackReleasePageURL)",
                        lang: lang
                    ))
                } else {
                    result = .failed(message: L10n.t("检查失败（HTTP \(http.statusCode)）", "Check failed (HTTP \(http.statusCode))", lang: lang))
                }
            } else if let data, let release = try? JSONDecoder().decode(GitHubRelease.self, from: data) {
                let latestTag = release.tag_name.trimmingCharacters(in: .whitespacesAndNewlines)
                if VersionCompare.compare(currentVersion, latestTag) == .orderedAscending {
                    result = .updateAvailable(
                        version: latestTag,
                        url: VersionCompare.sanitizedReleaseURL(release.html_url)
                    )
                } else {
                    result = .upToDate(version: currentVersion)
                }
            } else {
                result = .failed(message: L10n.t("无法解析发布信息", "Could not parse release metadata", lang: lang))
            }
            DispatchQueue.main.async {
                completion(result)
            }
        }.resume()
    }
}

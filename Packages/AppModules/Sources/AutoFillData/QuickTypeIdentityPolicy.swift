import AutoFillContract
import Foundation

/// OS suggestions identify a saved service, not the requesting URL. Only Base Domain rules can
/// be represented by a domain identity; host/port, path, regex and never rules stay in the picker.
public enum QuickTypeIdentityPolicy {
    public static func domain(for uri: String, matchType: AutoFillURIMatchMode?) -> String? {
        guard matchType == nil || matchType == .domain, uri.utf8.count <= 2048,
              let url = URL(string: uri.contains("://") ? uri : "https://" + uri),
              ["http", "https"].contains(url.scheme?.lowercased() ?? ""),
              url.user == nil, url.password == nil,
              let host = url.host?.lowercased(), !host.hasSuffix("."),
              host.split(separator: ".").contains(where: { $0.contains(where: { !$0.isNumber }) }),
              // `URL.host` is Punycode, but the Public Suffix List names internationalized suffixes
              // in Unicode. Looking up the Punycode form would treat `公司.cn` as one owner.
              let unicodeHost = URLComponents(url: url, resolvingAgainstBaseURL: false)?.host?.lowercased(),
              let registrable = PublicSuffixList.bundled.registrableDomain(of: unicodeHost)
        else { return nil }
        let labels = host.split(separator: ".")
        guard labels.count == unicodeHost.split(separator: ".").count else { return nil }
        return labels.suffix(registrable.split(separator: ".").count).joined(separator: ".")
    }
}

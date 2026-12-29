// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import Foundation
import UIKit
import WebOSClient

/// Cached, LAN/self-signed-TLS-aware loader for TV-hosted app icons (`AppInfo.iconURL`).
///
/// Reuses `LocalTLSDelegate` so self-signed certificates are accepted strictly
/// when the URL host is a validated private/link-local IPv4 address.
actor TVAppIconLoader {
    static let shared = TVAppIconLoader()

    private let cache = NSCache<NSURL, UIImage>()
    private var inFlight: [URL: Task<UIImage?, Never>] = [:]
    private var sessionsByHost: [String: URLSession] = [:]

    func image(for url: URL) async -> UIImage? {
        if let cached = cache.object(forKey: url as NSURL) {
            return cached
        }
        if let existing = inFlight[url] {
            return await existing.value
        }

        let task = Task<UIImage?, Never> { [weak self] in
            guard let self else { return nil }
            return await self.fetch(url: url)
        }
        inFlight[url] = task
        let result = await task.value
        inFlight[url] = nil
        if let result {
            cache.setObject(result, forKey: url as NSURL)
        }
        return result
    }

    private func fetch(url: URL) async -> UIImage? {
        guard let scheme = url.scheme?.lowercased(),
              scheme == "https" || scheme == "http" else {
            return nil
        }

        var request = URLRequest(url: url)
        request.timeoutInterval = 6
        request.cachePolicy = .returnCacheDataElseLoad

        let session = session(for: url)
        do {
            let (data, response) = try await session.data(for: request)
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                return nil
            }
            return UIImage(data: data)
        } catch {
            return nil
        }
    }

    private func session(for url: URL) -> URLSession {
        guard url.scheme?.lowercased() == "https",
              let host = url.host,
              IPAddressValidator.isPrivateOrLinkLocalIPv4(host) else {
            return URLSession.shared
        }

        if let existing = sessionsByHost[host] {
            return existing
        }

        let delegate = LocalTLSDelegate(
            allowedLocalHost: host,
            enableTOFUPinning: false
        )
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 6
        configuration.timeoutIntervalForResource = 10
        let created = URLSession(
            configuration: configuration,
            delegate: delegate,
            delegateQueue: nil
        )
        sessionsByHost[host] = created
        return created
    }
}

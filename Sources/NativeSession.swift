import SwiftUI

/// Memory-only reads are owned by account, request path, and session generation.
/// URLSession cancellation releases work; generation checks reject late results.
struct NativeResource {
    var value: JSONValue = .null
    var loadedAt: Date?
    var loading = false
    var error: String?
}

struct ReadIdentity: Hashable {
    let account: String
    let path: String
}

@MainActor
final class NativeSession: ObservableObject {
    let api: API
    @Published private(set) var user: JSONValue = .null
    @Published private(set) var reads: [ReadIdentity: NativeResource] = [:]
    @Published private(set) var checking = false
    @Published var sessionError: String?
    private var generation = UUID()
    // Capture when a form/confirmation opens; recheck before sending a write.
    var authorizationID: UUID { generation }
    private struct PendingRead {
        let id:UUID
        let task:Task<Void,Never>
        var subscribers:Set<UUID>
    }
    private var pending: [ReadIdentity: PendingRead] = [:]
    private var recency:[ReadIdentity:Date] = [:]
    private var sizes:[ReadIdentity:Int] = [:]
    private let maximumEntries = 48
    private let maximumBytes = 16 * 1024 * 1024
    var signedIn: Bool { !user["id"].isNull }
    var owner: String { user["id"].text }

    init(api: API? = nil) { self.api = api ?? API() }

    func restore() async {
        guard !checking else { return }
        checking = true
        let stamp = generation
        defer { checking = false }
        do {
            let result = try await api.request("/api/session")
            guard stamp == generation, !Task.isCancelled else { return }
            try accept(result)
        } catch {
            guard stamp == generation else { return }
            if (error as? APIError)?.status == 401 { clear() }
            else if !Task.isCancelled { sessionError = error.localizedDescription }
        }
    }

    func login(username: String, password: String, captchaID: String, answer: String, remember: Bool) async throws {
        let stamp = generation
        let response = try await api.request("/api/login", body: [
            "username": .string(username.trimmingCharacters(in: .whitespacesAndNewlines)),
            "password": .string(password), "captcha_id": .string(captchaID),
            "captcha_code": .string(answer), "remember": .bool(remember),
        ])
        guard stamp == generation, !Task.isCancelled else { throw CancellationError() }
        try accept(response)
        if remember { try api.persist() } else { SecureSession.clear() }
    }

    func register(_ body:[String:JSONValue]) async throws {
        let stamp = generation
        let response = try await api.request("/api/register",body:body)
        guard stamp == generation,!Task.isCancelled else { throw CancellationError() }
        try accept(response)
        SecureSession.clear()
    }

    // The server invalidates sessions when a password changes. Do not send a
    // second write (logout) using the now invalid cookie.
    func passwordChanged() { clear() }

    private func accept(_ response: JSONValue) throws {
        guard !response["user"]["id"].isNull,
              case .string(let csrf) = response["csrf"], !csrf.isEmpty else {
            throw APIError(status: 0, message: "登录响应不完整，请重试")
        }
        if response["user"]["id"] != user["id"] {
            invalidateReads()
        }
        user = response["user"]
        api.csrf = csrf
        sessionError = nil
    }

    func resource(_ path: String) -> NativeResource {
        reads[ReadIdentity(account: owner, path: path)] ?? NativeResource()
    }

    func load(_ path: String) async {
        guard signedIn,!Task.isCancelled else { return }
        let key = ReadIdentity(account: owner, path: path)
        recency[key] = Date()
        let subscriber = UUID()
        if var existing = pending[key] {
            existing.subscribers.insert(subscriber);pending[key] = existing
            await waitForRead(existing,key:key,subscriber:subscriber);return
        }
        let stamp = generation
        let requestID = UUID()
        reads[key, default: NativeResource()].loading = true
        let work = Task { [weak self] in
            guard let self else { return }
            do {
                let result = try await api.request(path)
                let size = await Self.encodedSize(result)
                guard stamp == generation, owner == key.account, !Task.isCancelled else { return }
                reads[key] = NativeResource(value: result, loadedAt: Date(), loading: false)
                sizes[key] = size
            } catch {
                guard stamp == generation, owner == key.account else { return }
                if !Task.isCancelled {
                    if (error as? APIError)?.status == 401 { clear(); return }
                    reads[key, default: NativeResource()].error = error.localizedDescription
                }
            }
            if stamp == generation,pending[key]?.id == requestID {
                reads[key, default: NativeResource()].loading = false
                pending.removeValue(forKey: key)
                trimReads()
            }
        }
        let read = PendingRead(id:requestID,task:work,subscribers:[subscriber])
        pending[key] = read
        await waitForRead(read,key:key,subscriber:subscriber)
    }

    private nonisolated static func encodedSize(_ value:JSONValue) async -> Int {
        (try? JSONEncoder().encode(value).count) ?? 0
    }

    private func waitForRead(_ read:PendingRead,key:ReadIdentity,subscriber:UUID) async {
        await withTaskCancellationHandler {
            await read.task.value
        } onCancel: {
            Task { @MainActor [weak self] in self?.removeSubscriber(key,id:read.id,subscriber:subscriber) }
        }
        removeSubscriber(key,id:read.id,subscriber:subscriber)
    }
    private func removeSubscriber(_ key:ReadIdentity,id:UUID,subscriber:UUID) {
        guard var read = pending[key],read.id == id else { return }
        read.subscribers.remove(subscriber)
        if read.subscribers.isEmpty {
            read.task.cancel();pending.removeValue(forKey:key);reads[key]?.loading = false
        } else { pending[key] = read }
    }
    private func trimReads() {
        let candidates = reads.keys.filter { pending[$0] == nil }.sorted { (recency[$0] ?? .distantPast) < (recency[$1] ?? .distantPast) }
        var bytes = sizes.values.reduce(0,+)
        for key in candidates {
            guard reads.count > maximumEntries || bytes > maximumBytes else { break }
            bytes -= sizes.removeValue(forKey:key) ?? 0;reads.removeValue(forKey:key);recency.removeValue(forKey:key)
        }
    }

    func load(_ paths: [String]) async {
        await withTaskGroup(of: Void.self) { group in
            for path in paths { group.addTask { await self.load(path) } }
        }
    }

    func loadIfStale(_ paths:[String],maximumAge:TimeInterval = 10) async {
        let now = Date()
        let stale = paths.filter { path in
            let resource = resource(path)
            guard let loadedAt = resource.loadedAt,resource.error == nil else { return true }
            return now.timeIntervalSince(loadedAt) >= maximumAge
        }
        await load(stale)
    }

    func loadWhenReady(_ path:String,maximumWait:TimeInterval = 90) async {
        let stamp = generation
        await loadIfStale([path])
        let deadline = Date().addingTimeInterval(maximumWait)
        while !Task.isCancelled,signedIn,stamp == generation,Date() < deadline {
            let current = resource(path)
            guard current.error == nil,!current.value["ready"].flag,
                  current.value["state"].text == "building" else { return }
            let delay = min(10000,max(1000,current.value["retryAfterMs"].integer ?? 1000))
            do { try await Task.sleep(for:.milliseconds(delay)) } catch { return }
            guard !Task.isCancelled,stamp == generation,Date() < deadline else { return }
            await load(path)
        }
    }

    func refreshConditionLists() async {
        let paths = reads.keys.filter { $0.account == owner && $0.path.hasPrefix("/api/auto-simulation/conditions?") }
            .sorted { (recency[$0] ?? .distantPast) > (recency[$1] ?? .distantPast) }.prefix(2).map(\.path)
        await load(paths)
    }

    /// Writes have exactly one network attempt. On uncertain delivery, show the
    /// error and require reconciliation; never automatically replay a mutation.
    func write(_ path: String, body: [String: JSONValue], method: String = "POST", authorizationID: UUID? = nil) async throws -> JSONValue {
        guard signedIn else { throw CancellationError() }
        if let authorizationID, authorizationID != generation { throw CancellationError() }
        let stamp = generation
        let result: JSONValue
        do { result = try await api.request(path, body: body, method: method) }
        catch {
            if (error as? APIError)?.status == 401, stamp == generation { clear() }
            throw error
        }
        guard stamp == generation else { throw CancellationError() }
        invalidateReads(keepingValues:true)
        return result
    }

    func logout() async throws {
        let stamp = generation
        do { _ = try await api.request("/api/logout", body: [:]) }
        catch { if (error as? APIError)?.status != 401 { throw error } }
        if stamp == generation { clear() }
    }

    private func invalidateReads(keepingValues:Bool = false) {
        // A completed mutation retires in-flight pre-mutation reads as well as
        // account changes. Old cleanup must not remove newer pending work.
        generation = UUID()
        for read in pending.values { read.task.cancel() }
        pending.removeAll()
        if keepingValues {
            for key in reads.keys { reads[key]?.loading = false;reads[key]?.loadedAt = nil }
        } else { reads.removeAll();recency.removeAll();sizes.removeAll() }
    }

    private func clear() {
        invalidateReads()
        user = .null
        api.clear()
        sessionError = nil
    }
}

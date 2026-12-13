#if canImport(AlarmKit)
import ActivityKit
import AlarmKit
import AppIntents
import Foundation
import SwiftUI

/// Bridges SnapWake alarms to the system AlarmKit framework (iOS 26+).
///
/// ## How "the user cannot escape the challenge" is enforced
///
/// iOS gives an app NO callback when it is force-quit, so escape-proofing can
/// never depend on code that runs after a kill. It rests on three layers:
///
/// 1. **Pre-scheduled chain (works with zero processes alive).**
///    Every challenge alarm gets a chain of independent one-shot AlarmKit
///    alarms scheduled up front (`denseOffsets`). The system fires them whether
///    or not the app exists. Only a *completed challenge* cancels them.
///
/// 2. **Stop-intent fast path.** The Stop button runs `SnapWakeOpenAppIntent`.
///    The system launches the app process to run `perform()` even if the app
///    was killed, so `perform()` immediately arms a retry alarm ~10 s out and
///    then opens the app. (Apple documents that stopIntent runs on dismissal,
///    but developers report it is skipped for some dismissal paths — power
///    button on the Lock Screen, swiping the banner while unlocked — which is
///    exactly why layer 1 exists.)
///
/// 3. **Dead-man's-switch while the app is ringing in-app.** While the app owns
///    the audio, the chain is collapsed to a single "sentinel" alarm ~30 s
///    away that a heartbeat keeps pushing forward every 10 s, plus a sparse
///    tail. If the process dies, the heartbeat stops and the sentinel fires
///    within 30 s. If audio stops playing, the heartbeat stops pushing.
///
/// Alarms WITHOUT a challenge get none of this: they behave like a normal alarm.
@available(iOS 26.0, *)
@MainActor
final class AlarmKitScheduler {
    static let shared = AlarmKitScheduler()

    /// AlarmKit ids are UUIDs; this maps them back to SnapWake alarm ids.
    private static let idMapKey = "snapwake_alarmkit_id_map_v1"
    /// Legacy (v1) backup map, only read to clean up alarms scheduled by older builds.
    private static let legacyBackupMapKey = "snapwake_alarmkit_backup_map_v1"
    /// Chain bookkeeping: [snapWakeId: [ChainEntry]] as JSON.
    private static let chainKey = "snapwake_alarmkit_chain_v2"
    /// Everything needed to build an alarm without Flutter/Dart: [snapWakeId: ChainTemplate].
    private static let templateKey = "snapwake_alarmkit_template_v1"
    private static let lastRetryKeyPrefix = "snapwake_alarmkit_last_retry_"

    /// Layer 1: dense chain scheduled with the alarm itself (seconds after trigger).
    private static let denseOffsets: [TimeInterval] =
        [20, 45, 75, 120, 180, 270, 390, 540, 780, 1080, 1500, 2100, 3000]
    /// Layer 3: sparse tail kept while the app is ringing in-app.
    private static let engagedTailOffsets: [TimeInterval] =
        [300, 600, 1200, 1800, 2700, 3600]
    /// How far ahead the heartbeat keeps the sentinel.
    private static let sentinelDelay: TimeInterval = 30
    /// Layer 2: delay of the retry armed by the stop intent.
    private static let retryDelay: TimeInterval = 5
    /// Chain entries firing within this window of "now" belong to the ring in
    /// progress; entries beyond it belong to the next occurrence and are left alone.
    private static let currentRingWindow: TimeInterval = 2 * 3600

    private var observingTask: Task<Void, Never>?
    /// AlarmKit ids we stopped ourselves during handoff — their subsequent
    /// "left alerting" update must not be treated as a user dismissal.
    private var handedOffIds = Set<Alarm.ID>()
    /// The SnapWake alarm currently owned by the in-app ringing flow.
    private var engagedSnapId: String?

    /// Custom payload carried through AlarmKit so the app can restore the
    /// ringing flow (scan challenges, custom sounds) when it opens.
    struct SnapWakeMetadata: AlarmMetadata, Codable, Hashable, Sendable {
        var alarmId: String
        var soundId: String?
        var soundPath: String?
        var challengeType: String?
        var targetObjectId: String?
        var targetObjectName: String?
        var label: String?
        var triggerAtMillis: Int64?
    }

    private struct ChainTemplate: Codable {
        var title: String
        var metadata: SnapWakeMetadata
        var soundName: String?
    }

    private struct ChainEntry: Codable {
        enum Kind: String, Codable { case backup, retry, sentinel }
        var id: String
        var fireAt: TimeInterval
        var kind: Kind
    }

    /// Attached as the stop intent of every challenge alarm.
    ///
    /// The system runs `perform()` in the app's process — launching it first if
    /// the app was killed. The retry is armed BEFORE anything that could fail
    /// or be slow, and uses only AlarmKit + UserDefaults (no Flutter engine).
    struct SnapWakeOpenAppIntent: LiveActivityIntent {
        static var title: LocalizedStringResource = "Open SnapWake"
        static var supportedModes: IntentModes { .foreground(.immediate) }

        @Parameter(title: "alarmID")
        var alarmID: String

        init() { alarmID = "" }
        init(alarmID: String) { self.alarmID = alarmID }

        func perform() async throws -> some IntentResult {
            await AlarmKitScheduler.shared.armImmediateRetry(snapId: alarmID)
            await AlarmNativeManager.shared.handleAlarmIntent(alarmID)
            return .result()
        }
    }

    // MARK: - Authorization

    private func ensureAuthorized() async -> Bool {
        guard let state = try? await AlarmManager.shared.requestAuthorization() else {
            return false
        }
        return state == .authorized
    }

    // MARK: - Scheduling

    /// Schedules the primary AlarmKit alarm (and, for challenge alarms, the
    /// dense backup chain). Returns false when AlarmKit is unavailable /
    /// unauthorized or scheduling fails, so callers can fall back to
    /// UNNotification delivery.
    func scheduleAlarm(
        alarmId: String,
        title: String,
        challengeType: String?,
        targetName: String?,
        soundId: String?,
        soundPath: String?,
        hour: Int,
        minute: Int,
        repeatDays: [Int],
        triggerAtMillis: Int64,
        soundName: String? = nil
    ) async -> Bool {
        guard await ensureAuthorized() else {
            NSLog("[SnapWake/AlarmKit] not authorized")
            return false
        }

        let hasChallenge = challengeType?.isEmpty == false
        let metadata = SnapWakeMetadata(
            alarmId: alarmId,
            soundId: soundId,
            soundPath: soundPath,
            challengeType: challengeType,
            targetObjectId: nil,
            targetObjectName: targetName,
            label: title,
            triggerAtMillis: triggerAtMillis
        )
        let template = ChainTemplate(title: title, metadata: metadata, soundName: soundName)
        let baseDate = Date(timeIntervalSince1970: TimeInterval(triggerAtMillis) / 1000.0)

        let schedule: Alarm.Schedule
        if repeatDays.isEmpty {
            schedule = .fixed(baseDate)
        } else {
            let weekdays = repeatDays.compactMap(Self.localeWeekday(forIsoDay:))
            guard !weekdays.isEmpty else { return false }
            let time = Alarm.Schedule.Relative.Time(hour: hour, minute: minute)
            schedule = .relative(.init(time: time, repeats: .weekly(weekdays)))
        }

        let kitId = alarmKitId(for: alarmId)
        // Re-scheduling an existing id may throw; replace it explicitly. If it
        // was alerting, mark it handed-off so the resulting "left alerting"
        // update isn't treated as a user stop.
        markHandedOffIfAlerting(kitId)
        try? AlarmManager.shared.cancel(id: kitId)
        cancelLegacyBackups(snapId: alarmId)

        saveTemplate(template, for: alarmId)
        do {
            _ = try await AlarmManager.shared.schedule(
                id: kitId,
                configuration: makeConfiguration(template: template, snapId: alarmId, schedule: schedule)
            )
        } catch {
            NSLog("[SnapWake/AlarmKit] primary schedule failed for \(alarmId): \(error)")
            return false
        }

        if hasChallenge {
            // Replace the chain for this occurrence (and anything after it).
            // Entries before `baseDate` belong to a ring that may still be in
            // progress and are cleaned up by completeChallenge().
            let from = baseDate.timeIntervalSince1970 - 1
            removeChainEntries(snapId: alarmId) { $0.fireAt >= from }
            if engagedSnapId == alarmId { engagedSnapId = nil }  // let the heartbeat re-engage
            await scheduleChain(
                snapId: alarmId,
                template: template,
                from: baseDate,
                offsets: Self.denseOffsets,
                kind: .backup
            )
        } else {
            removeChainEntries(snapId: alarmId) { _ in true }
        }

        startObserving()
        return true
    }

    /// Builds the AlarmKit configuration for the primary alarm and every chain
    /// member from the stored template, so it can also be done inside the stop
    /// intent without any Flutter/Dart state.
    private func makeConfiguration(
        template: ChainTemplate,
        snapId: String,
        schedule: Alarm.Schedule
    ) -> AlarmManager.AlarmConfiguration<SnapWakeMetadata> {
        let alert = AlarmPresentation.Alert(
            title: "\(template.title)",
            stopButton: AlarmButton(
                text: "Stop",
                textColor: .white,
                systemImageName: "stop.fill"
            )
        )
        let attributes = AlarmAttributes<SnapWakeMetadata>(
            presentation: AlarmPresentation(alert: alert),
            metadata: template.metadata,
            tintColor: .orange
        )
        let hasChallenge = template.metadata.challengeType?.isEmpty == false
        // On challenge alarms the stop control also opens the app and arms a
        // retry, so the challenge cannot be bypassed from the Lock Screen.
        return AlarmManager.AlarmConfiguration<SnapWakeMetadata>(
            countdownDuration: nil,
            schedule: schedule,
            attributes: attributes,
            stopIntent: hasChallenge ? SnapWakeOpenAppIntent(alarmID: snapId) : nil,
            secondaryIntent: nil,
            sound: template.soundName != nil ? .named(template.soundName!) : .default
        )
    }

    // MARK: - Chain primitives

    /// Schedules one independent one-shot alarm and records it in the chain.
    /// Returns its AlarmKit id, or nil if it could not be scheduled.
    @discardableResult
    private func addChainMember(
        snapId: String,
        template: ChainTemplate,
        fireAt: Date,
        kind: ChainEntry.Kind
    ) async -> String? {
        guard fireAt.timeIntervalSinceNow > 2 else { return nil }
        let id = UUID()
        do {
            _ = try await AlarmManager.shared.schedule(
                id: id,
                configuration: makeConfiguration(
                    template: template,
                    snapId: snapId,
                    schedule: .fixed(fireAt)
                )
            )
        } catch {
            // The OS may refuse when too many alarms are scheduled
            // (maximumLimitReached). Never swallow this silently.
            NSLog("[SnapWake/AlarmKit] chain schedule failed (\(kind.rawValue)) for \(snapId): \(error)")
            return nil
        }
        var chain = loadChain()
        var entries = chain[snapId] ?? []
        // Drop entries that are long gone so the map doesn't grow forever.
        let horizon = Date().timeIntervalSince1970 - 4 * 3600
        entries.removeAll { $0.fireAt < horizon }
        entries.append(ChainEntry(id: id.uuidString, fireAt: fireAt.timeIntervalSince1970, kind: kind))
        chain[snapId] = entries
        saveChain(chain)
        return id.uuidString
    }

    private func scheduleChain(
        snapId: String,
        template: ChainTemplate,
        from base: Date,
        offsets: [TimeInterval],
        kind: ChainEntry.Kind
    ) async {
        for offset in offsets {
            await addChainMember(
                snapId: snapId,
                template: template,
                fireAt: base.addingTimeInterval(offset),
                kind: kind
            )
        }
    }

    /// Cancels in AlarmKit and forgets every chain entry of [snapId] matching [predicate].
    private func removeChainEntries(snapId: String, where predicate: (ChainEntry) -> Bool) {
        var chain = loadChain()
        let entries = chain[snapId] ?? []
        var kept: [ChainEntry] = []
        for entry in entries {
            guard predicate(entry) else {
                kept.append(entry)
                continue
            }
            if let uuid = UUID(uuidString: entry.id) {
                markHandedOffIfAlerting(uuid)
                try? AlarmManager.shared.cancel(id: uuid)
            }
        }
        if kept.isEmpty {
            chain.removeValue(forKey: snapId)
        } else {
            chain[snapId] = kept
        }
        saveChain(chain)
    }

    // MARK: - Layer 2: stop-intent fast path

    /// Arms a one-shot retry [retryDelay] seconds from now. Safe to call from
    /// the stop intent in a freshly launched (or background-launched) process.
    /// Idempotent within a few seconds so the intent and the in-process
    /// observer don't both add one. Returns false if nothing could be armed.
    @discardableResult
    func armImmediateRetry(snapId: String) async -> Bool {
        guard let template = loadTemplate(snapId),
              template.metadata.challengeType?.isEmpty == false
        else { return false }

        let key = Self.lastRetryKeyPrefix + snapId
        let nowTs = Date().timeIntervalSince1970
        if nowTs - UserDefaults.standard.double(forKey: key) < 6 { return true }
        UserDefaults.standard.set(nowTs, forKey: key)

        let id = await addChainMember(
            snapId: snapId,
            template: template,
            fireAt: Date().addingTimeInterval(Self.retryDelay),
            kind: .retry
        )
        if id == nil { UserDefaults.standard.removeObject(forKey: key) }
        NSLog("[SnapWake/AlarmKit] retry armed for \(snapId) at +\(Self.retryDelay)s: ok=\(id != nil)")
        return id != nil
    }

    // MARK: - Layer 3: engaged mode + heartbeat

    func isChallengeAlarm(_ snapId: String) -> Bool {
        loadTemplate(snapId)?.metadata.challengeType?.isEmpty == false
    }

    /// One heartbeat tick. First tick collapses the chain to sentinel + sparse
    /// tail; later ticks just push the sentinel forward.
    func heartbeat(snapId: String) async {
        if engagedSnapId != snapId {
            await engage(snapId: snapId)
        } else {
            await refreshSentinel(snapId: snapId)
        }
    }

    /// Replaces the dense chain of the current ring with: sentinel (+30 s) and
    /// a sparse tail. New alarms are scheduled BEFORE the old ones are removed
    /// so there is never a window with no alarm armed.
    func engage(snapId: String) async {
        guard let template = loadTemplate(snapId),
              template.metadata.challengeType?.isEmpty == false
        else { return }
        engagedSnapId = snapId

        let now = Date()
        let cutoff = now.timeIntervalSince1970 + Self.currentRingWindow
        let stale = Set((loadChain()[snapId] ?? []).filter { $0.fireAt <= cutoff }.map(\.id))

        var freed = false
        func freeOld() {
            guard !freed else { return }
            freed = true
            removeChainEntries(snapId: snapId) { stale.contains($0.id) }
        }

        var plan: [(TimeInterval, ChainEntry.Kind)] = [(Self.sentinelDelay, .sentinel)]
        plan += Self.engagedTailOffsets.map { ($0, ChainEntry.Kind.backup) }

        for (offset, kind) in plan {
            let fireAt = now.addingTimeInterval(offset)
            var id = await addChainMember(snapId: snapId, template: template, fireAt: fireAt, kind: kind)
            if id == nil && !freed {
                // Probably at the OS alarm limit: free the old chain and retry once.
                freeOld()
                id = await addChainMember(snapId: snapId, template: template, fireAt: fireAt, kind: kind)
            }
            _ = id
        }
        freeOld()

        // The challenge may have been completed while we were suspended above.
        if engagedSnapId != snapId {
            let cut = Date().timeIntervalSince1970 + Self.currentRingWindow
            removeChainEntries(snapId: snapId) { $0.fireAt <= cut }
        }
    }

    private func refreshSentinel(snapId: String) async {
        guard let template = loadTemplate(snapId) else { return }
        let previous = Set(
            (loadChain()[snapId] ?? []).filter { $0.kind == .sentinel }.map(\.id)
        )
        guard let newId = await addChainMember(
            snapId: snapId,
            template: template,
            fireAt: Date().addingTimeInterval(Self.sentinelDelay),
            kind: .sentinel
        ) else { return }

        guard engagedSnapId == snapId else {
            // Completed while scheduling — don't leave a stray alarm behind.
            removeChainEntries(snapId: snapId) { $0.id == newId }
            return
        }
        removeChainEntries(snapId: snapId) { previous.contains($0.id) }
    }

    /// The in-app challenge was completed: cancel everything belonging to the
    /// ring in progress. The primary (possibly weekly) alarm and the chain of
    /// the NEXT occurrence are untouched.
    func completeChallenge(alarmId: String) {
        if engagedSnapId == alarmId { engagedSnapId = nil }
        let cutoff = Date().timeIntervalSince1970 + Self.currentRingWindow
        removeChainEntries(snapId: alarmId) { $0.fireAt <= cutoff }
    }

    /// Fully removes an alarm: primary, chain, template.
    func cancelAlarm(alarmId: String) {
        if engagedSnapId == alarmId { engagedSnapId = nil }
        if let uuid = uuidForAlarmKitId(alarmId) {
            markHandedOffIfAlerting(uuid)
            try? AlarmManager.shared.cancel(id: uuid)
        }
        removeChainEntries(snapId: alarmId) { _ in true }
        cancelLegacyBackups(snapId: alarmId)
        removeTemplate(for: alarmId)
        removeIdMapping(alarmId: alarmId)
        UserDefaults.standard.removeObject(forKey: Self.lastRetryKeyPrefix + alarmId)
    }

    /// Records [id] as handed-off only while it is actually alerting, so a
    /// later "left alerting" update is ignored without leaving stale entries
    /// that would mask a genuine user stop.
    private func markHandedOffIfAlerting(_ id: Alarm.ID) {
        let alerting = ((try? AlarmManager.shared.alarms) ?? []).contains {
            $0.id == id && $0.state == .alerting
        }
        if alerting {
            handedOffIds.insert(id)
        }
    }

    // MARK: - State observation & restore

    /// Emits `(SnapWake alarmId, AlarmKit id)` for every AlarmKit alarm
    /// currently in the `.alerting` state — primary and chain alarms alike —
    /// so the app can open the ringing UI and take over playback.
    func alertingAlarms() -> [(snapWakeId: String, kitId: Alarm.ID)] {
        let all = (try? AlarmManager.shared.alarms) ?? []
        return all.compactMap { alarm in
            guard alarm.state == .alerting,
                  let snapId = snapWakeId(for: alarm.id)
            else { return nil }
            return (snapId, alarm.id)
        }
    }

    /// Stops the AlarmKit alert for [kitId] once the in-app ringing flow
    /// takes over, preventing double audio.
    func stopAlerting(kitId: Alarm.ID) {
        handedOffIds.insert(kitId)
        try? AlarmManager.shared.stop(id: kitId)
    }

    /// Starts observing alarm state changes if not already doing so. Called
    /// on every app activation so an app relaunched by an alarm intent also
    /// observes subsequent system stops.
    func ensureObserving() {
        startObserving()
    }

    private func startObserving() {
        guard observingTask == nil else { return }
        observingTask = Task { [weak self] in
            guard let self = self else { return }
            var wasAlerting = Set<Alarm.ID>()
            for await alarms in AlarmManager.shared.alarmUpdates {
                let alerting = Set(alarms.filter { $0.state == .alerting }.map(\.id))
                let entered = alerting.subtracting(wasAlerting)
                let finished = wasAlerting.subtracting(alerting)
                wasAlerting = alerting
                for id in entered { self.logFireLatency(id) }
                if !entered.isEmpty {
                    // Alarm started firing while the app is alive — hand off
                    // to the in-app ringing flow.
                    self.restoreAlertingAlarms()
                }
                for id in finished {
                    _ = self.handOffFinished(id: id)
                }
            }
        }
    }

    /// Diagnostics: how late (seconds) did the system fire a chain alarm vs. the
    /// date we scheduled? Shows whether AlarmKit honours sub-minute precision.
    private func logFireLatency(_ id: Alarm.ID) {
        let raw = id.uuidString
        for (snapId, entries) in loadChain() {
            if let e = entries.first(where: { $0.id == raw }) {
                let late = Date().timeIntervalSince1970 - e.fireAt
                NSLog("[SnapWake/AlarmKit] \(e.kind.rawValue) alarm for \(snapId) alerting \(String(format: "%.1f", late))s after its scheduled time")
            }
        }
    }

    private func restoreAlertingAlarms() {
        AlarmNativeManager.shared.restoreAlertingAlarmKitAlarms()
    }

    /// Returns true when [id] was stopped by us during handoff and the
    /// "left alerting" update should be ignored.
    private func handOffFinished(id: Alarm.ID) -> Bool {
        if handedOffIds.remove(id) != nil { return true }
        if let snapId = snapWakeId(for: id) {
            AlarmNativeManager.shared.handleAlarmKitSystemStop(snapId)
        }
        return false
    }

    // MARK: - ID mapping & persistence

    private func alarmKitId(for snapWakeId: String) -> Alarm.ID {
        let map = idMap()
        if let existing = map[snapWakeId], let uuid = UUID(uuidString: existing) {
            return uuid
        }
        let uuid = UUID()
        var updated = map
        updated[snapWakeId] = uuid.uuidString
        UserDefaults.standard.set(updated, forKey: Self.idMapKey)
        return uuid
    }

    private func uuidForAlarmKitId(_ snapWakeId: String) -> Alarm.ID? {
        guard let raw = idMap()[snapWakeId] else { return nil }
        return UUID(uuidString: raw)
    }

    private func snapWakeId(for alarmKitId: Alarm.ID) -> String? {
        let raw = alarmKitId.uuidString
        if let snapId = idMap().first(where: { $0.value == raw })?.key {
            return snapId
        }
        if let snapId = loadChain().first(where: { $0.value.contains { $0.id == raw } })?.key {
            return snapId
        }
        return legacyBackupMap().first { $0.value.contains(raw) }?.key
    }

    private func idMap() -> [String: String] {
        UserDefaults.standard.dictionary(forKey: Self.idMapKey) as? [String: String] ?? [:]
    }

    private func removeIdMapping(alarmId: String) {
        var map = idMap()
        map.removeValue(forKey: alarmId)
        UserDefaults.standard.set(map, forKey: Self.idMapKey)
    }

    private func loadChain() -> [String: [ChainEntry]] {
        guard let data = UserDefaults.standard.data(forKey: Self.chainKey),
              let decoded = try? JSONDecoder().decode([String: [ChainEntry]].self, from: data)
        else { return [:] }
        return decoded
    }

    private func saveChain(_ chain: [String: [ChainEntry]]) {
        if let data = try? JSONEncoder().encode(chain) {
            UserDefaults.standard.set(data, forKey: Self.chainKey)
        }
    }

    private func loadTemplates() -> [String: ChainTemplate] {
        guard let data = UserDefaults.standard.data(forKey: Self.templateKey),
              let decoded = try? JSONDecoder().decode([String: ChainTemplate].self, from: data)
        else { return [:] }
        return decoded
    }

    private func loadTemplate(_ snapId: String) -> ChainTemplate? {
        loadTemplates()[snapId]
    }

    private func saveTemplate(_ template: ChainTemplate, for snapId: String) {
        var all = loadTemplates()
        all[snapId] = template
        if let data = try? JSONEncoder().encode(all) {
            UserDefaults.standard.set(data, forKey: Self.templateKey)
        }
    }

    private func removeTemplate(for snapId: String) {
        var all = loadTemplates()
        all.removeValue(forKey: snapId)
        if let data = try? JSONEncoder().encode(all) {
            UserDefaults.standard.set(data, forKey: Self.templateKey)
        }
    }

    // MARK: - Legacy cleanup (v1 backup map from older builds)

    private func legacyBackupMap() -> [String: [String]] {
        UserDefaults.standard.dictionary(forKey: Self.legacyBackupMapKey) as? [String: [String]] ?? [:]
    }

    private func cancelLegacyBackups(snapId: String) {
        var map = legacyBackupMap()
        guard let ids = map[snapId] else { return }
        for raw in ids {
            guard let uuid = UUID(uuidString: raw) else { continue }
            markHandedOffIfAlerting(uuid)
            try? AlarmManager.shared.cancel(id: uuid)
        }
        map.removeValue(forKey: snapId)
        UserDefaults.standard.set(map, forKey: Self.legacyBackupMapKey)
    }

    /// ISO-8601 weekday (1 = Monday … 7 = Sunday) to `Locale.Weekday`.
    private static func localeWeekday(forIsoDay isoDay: Int) -> Locale.Weekday? {
        switch isoDay {
        case 1: return .monday
        case 2: return .tuesday
        case 3: return .wednesday
        case 4: return .thursday
        case 5: return .friday
        case 6: return .saturday
        case 7: return .sunday
        default: return nil
        }
    }
}
#endif
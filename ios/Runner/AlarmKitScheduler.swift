#if canImport(AlarmKit)
import ActivityKit
import AlarmKit
import AppIntents
import Foundation
import SwiftUI

/// Bridges SnapWake alarms to the system AlarmKit framework (iOS 26+).
///
/// AlarmKit alarms are scheduled and alerted by the system itself — they
/// break through silent mode and Focus, show the Lock Screen/Dynamic Island
/// UI, and keep ringing without any app process. This is the only sanctioned
/// way to get "real alarm" behavior on modern iOS.
@available(iOS 26.0, *)
@MainActor
final class AlarmKitScheduler {
    static let shared = AlarmKitScheduler()

    /// AlarmKit ids are UUIDs; this maps them back to SnapWake alarm ids.
    private static let idMapKey = "snapwake_alarmkit_id_map_v1"
    /// Backup (re-fire) AlarmKit ids per SnapWake alarm id.
    private static let backupMapKey = "snapwake_alarmkit_backup_map_v1"
    /// One-shot backup alarms scheduled after each trigger. When the app is
    /// dead the in-process re-arm logic cannot run, so each backup is an
    /// independent AlarmKit alarm that fires automatically after the
    /// previous alert is stopped — the only dead-app retrigger iOS allows.
    private static let backupOffsetsSeconds: [TimeInterval] = [45, 120, 300, 600, 900]

    private var observingTask: Task<Void, Never>?
    /// AlarmKit ids we stopped ourselves during handoff — their subsequent
    /// "left alerting" update must not be treated as a user dismissal.
    private var handedOffIds = Set<Alarm.ID>()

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

    /// Opens the app when the alert's "Open" button (or the system stop
    /// control on challenge alarms) is tapped, so the in-app challenge flow
    /// can take over. The actual handoff happens on app activation via
    /// `restoreAlertingAlarmKitAlarms`, so `perform` stays a no-op.
    struct SnapWakeOpenAppIntent: LiveActivityIntent {
        static var title: LocalizedStringResource = "Open SnapWake"
        static var supportedModes: IntentModes { .foreground(.immediate) }

        @Parameter(title: "alarmID")
        var alarmID: String

        init() { alarmID = "" }
        init(alarmID: String) { self.alarmID = alarmID }

        func perform() async throws -> some IntentResult {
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

    /// Schedules an AlarmKit alarm for the given parsed payload.
    /// Returns false when AlarmKit is unavailable/unauthorized or scheduling
    /// fails, so callers can fall back to UNNotification delivery.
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
        guard await ensureAuthorized() else { return false }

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

        // let openButton = AlarmButton(
        //     text: "Open",
        //     textColor: .white,
        //     systemImageName: "arrow.right.circle.fill"
        // )
        let alert = AlarmPresentation.Alert(
            title: "\(title)",
            stopButton: AlarmButton(
                text: "Stop",
                textColor: .white,
                systemImageName: "stop.fill"
            ),
            // secondaryButton: openButton,
            // secondaryButtonBehavior: .custom
        )
        let presentation = AlarmPresentation(alert: alert)
        let attributes = AlarmAttributes<SnapWakeMetadata>(
            presentation: presentation,
            metadata: metadata,
            tintColor: .orange
        )

        let schedule: Alarm.Schedule
        if repeatDays.isEmpty {
            let date = Date(timeIntervalSince1970: TimeInterval(triggerAtMillis) / 1000.0)
            schedule = .fixed(date)
        } else {
            let weekdays = repeatDays.compactMap(Self.localeWeekday(forIsoDay:))
            guard !weekdays.isEmpty else { return false }
            let time = Alarm.Schedule.Relative.Time(hour: hour, minute: minute)
            schedule = .relative(.init(time: time, repeats: .weekly(weekdays)))
        }

        let alarmIdKit = alarmKitId(for: alarmId)
        // Re-scheduling an existing id may throw; replace it explicitly.
        // If it was alerting, mark it handed-off so the resulting "left
        // alerting" update isn't treated as a user stop (which would
        // re-arm the alarm we are deliberately replacing).
        markHandedOffIfAlerting(alarmIdKit)
        try? AlarmManager.shared.cancel(id: alarmIdKit)
        cancelBackupAlarms(snapId: alarmId)
        let hasChallenge = challengeType?.isEmpty == false
        let openIntent = SnapWakeOpenAppIntent(alarmID: alarmId)
        // iOS 26.0 init — `appEntityIdentifier` and the `.alarm`/`.timer`
        // factories are iOS 27+. countdownDuration nil + schedule set.
        // On challenge alarms the stop control also opens the app: the
        // system stop re-arms the alarm (see handleAlarmKitSystemStop) so
        // the challenge cannot be bypassed from the Lock Screen.
        let configuration = AlarmManager.AlarmConfiguration<SnapWakeMetadata>(
            countdownDuration: nil,
            schedule: schedule,
            attributes: attributes,
            stopIntent: hasChallenge ? openIntent : nil,
            secondaryIntent: nil,
            sound: soundName != nil ? .named(soundName!) : .default
        )

        do {
            _ = try await AlarmManager.shared.schedule(id: alarmIdKit, configuration: configuration)
            await scheduleBackupAlarms(
                snapId: alarmId,
                baseDate: Date(timeIntervalSince1970: TimeInterval(triggerAtMillis) / 1000.0),
                hasChallenge: hasChallenge,
                soundName: soundName,
                attributes: attributes
            )
            startObserving()
            return true
        } catch {
            return false
        }
    }

    /// Schedules independent one-shot backup alarms after [baseDate] so a
    /// stopped/dismissed alert re-fires automatically even while the app is
    /// dead. They carry the same metadata, so a fired backup restores the
    /// same SnapWake alarm. Best-effort: individual failures are skipped.
    private func scheduleBackupAlarms(
        snapId: String,
        baseDate: Date,
        hasChallenge: Bool,
        soundName: String?,
        attributes: AlarmAttributes<SnapWakeMetadata>
    ) async {
        var ids: [String] = []
        let openIntent = SnapWakeOpenAppIntent(alarmID: snapId)
        for offset in Self.backupOffsetsSeconds {
            let backupId = UUID()
            let configuration = AlarmManager.AlarmConfiguration<SnapWakeMetadata>(
                countdownDuration: nil,
                schedule: .fixed(baseDate.addingTimeInterval(offset)),
                attributes: attributes,
                stopIntent: hasChallenge ? openIntent : nil,
                secondaryIntent: nil,
                sound: soundName != nil ? .named(soundName!) : .default
            )
            if (try? await AlarmManager.shared.schedule(id: backupId, configuration: configuration)) != nil {
                ids.append(backupId.uuidString)
            }
        }
        var map = backupIdMap()
        map[snapId] = ids
        UserDefaults.standard.set(map, forKey: Self.backupMapKey)
    }

    func cancelAlarm(alarmId: String) {
        if let uuid = uuidForAlarmKitId(alarmId) {
            markHandedOffIfAlerting(uuid)
            try? AlarmManager.shared.cancel(id: uuid)
        }
        cancelBackupAlarms(snapId: alarmId)
        removeIdMapping(alarmId: alarmId)
    }

    /// Cancels every backup alarm registered for [snapId].
    private func cancelBackupAlarms(snapId: String) {
        for raw in backupIdMap()[snapId] ?? [] {
            guard let uuid = UUID(uuidString: raw) else { continue }
            markHandedOffIfAlerting(uuid)
            try? AlarmManager.shared.cancel(id: uuid)
        }
        var map = backupIdMap()
        map.removeValue(forKey: snapId)
        UserDefaults.standard.set(map, forKey: Self.backupMapKey)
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
    /// currently in the `.alerting` state — primary and backup alarms alike —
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
    /// observes subsequent system stops (and re-arms challenge alarms).
    func ensureObserving() {
        startObserving()
    }

    /// Observes alarm state changes so stopping an alarm in the system UI
    /// while the app is running is reflected back to Dart.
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
                if !entered.isEmpty {
                    // Alarm started firing while the app is alive — hand off
                    // to the in-app ringing flow.
                    self.restoreAlertingAlarms()
                }
                for id in finished {
                    if self.handOffFinished(id: id) { continue }
                }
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

    // MARK: - ID mapping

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
        return backupIdMap().first { $0.value.contains(raw) }?.key
    }

    private func idMap() -> [String: String] {
        UserDefaults.standard.dictionary(forKey: Self.idMapKey) as? [String: String] ?? [:]
    }

    private func backupIdMap() -> [String: [String]] {
        UserDefaults.standard.dictionary(forKey: Self.backupMapKey) as? [String: [String]] ?? [:]
    }

    private func removeIdMapping(alarmId: String) {
        var map = idMap()
        map.removeValue(forKey: alarmId)
        UserDefaults.standard.set(map, forKey: Self.idMapKey)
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

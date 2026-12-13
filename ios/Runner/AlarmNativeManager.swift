import AVFoundation
import Flutter
import Foundation
import UIKit
import UserNotifications

final class AlarmNativeManager: NSObject, FlutterStreamHandler, UNUserNotificationCenterDelegate {
    static let shared = AlarmNativeManager()

    private static let alarmChannelName = "top.floriansabate.snapwake/alarm"
    private static let alarmEventsChannelName = "top.floriansabate.snapwake/alarm_events"
    private static let permissionsChannelName = "top.floriansabate.snapwake/permissions"

    private static let scheduledAlarmsKey = "snapwake_scheduled_alarms_v1"
    private static let activeRingingAlarmKey = "snapwake_active_ringing_alarm_v1"

    private static let categoryDefault = "SNAPWAKE_ALARM"
    private static let categoryScan = "SNAPWAKE_ALARM_SCAN"
    private static let actionOpenScan = "SNAPWAKE_OPEN_SCAN"

    /// Backup re-alert offsets after the trigger: every 5s for the first
    /// 2 minutes, every 15s until ~4 minutes, then every 1 minute until
    /// ~30 minutes — then every 5 minutes until 60 minutes,
    /// total: 56 - sized to stay under the ~64
    /// pending-notification cap per alarm.
    private static let cascadeOffsetsSeconds: [TimeInterval] = {
        var offsets: [TimeInterval] = []
        for i in 1...12 { offsets.append(Double(i) * 5) }
        for i in 1...8 { offsets.append(120 + Double(i) * 15) }
        for i in 1...30 { offsets.append(240 + Double(i) * 60) }
        for i in 1...6 { offsets.append(1800 + Double(i) * 300) }
        return offsets
    }()

    /// How soon a stopped AlarmKit alarm is re-armed. Kept short so a
    /// Lock Screen dismissal feels like the alarm never left.
    private static let rearmDelaySeconds: TimeInterval = 10

    private var eventSink: FlutterEventSink?
    private var pendingEvent: [String: Any?]?
    private var audioPlayer: AVAudioPlayer?
    private var fadeInTimer: Timer?
    private var activeAlarmId: String?
    private var configuredMessengers = false
    /// Keeps the AlarmKit "sentinel" alarm pushed forward while the app is
    /// actively ringing. If the process dies this stops and the sentinel fires.
    private var chainHeartbeat: Timer?
    private static let heartbeatInterval: TimeInterval = 10

    private override init() {
        super.init()
        registerAudioSessionNotifications()
    }

    func registerNotifications() {
        let center = UNUserNotificationCenter.current()
        center.delegate = self

        let openAction = UNNotificationAction(
            identifier: Self.actionOpenScan,
            title: "Scan Object",
            options: [.foreground]
        )

        let scanCategory = UNNotificationCategory(
            identifier: Self.categoryScan,
            actions: [openAction],
            intentIdentifiers: [],
            options: [.customDismissAction]
        )

        let defaultCategory = UNNotificationCategory(
            identifier: Self.categoryDefault,
            actions: [],
            intentIdentifiers: [],
            options: [.customDismissAction]
        )

        center.setNotificationCategories([scanCategory, defaultCategory])
    }

    func configureChannels(messenger: FlutterBinaryMessenger) {
        if configuredMessengers {
            return
        }
        configuredMessengers = true
        registerNotifications()

        let alarmChannel = FlutterMethodChannel(
            name: Self.alarmChannelName,
            binaryMessenger: messenger
        )
        alarmChannel.setMethodCallHandler { [weak self] call, result in
            self?.handleAlarmCall(call, result: result)
        }

        let eventChannel = FlutterEventChannel(
            name: Self.alarmEventsChannelName,
            binaryMessenger: messenger
        )
        eventChannel.setStreamHandler(self)

        let permissionsChannel = FlutterMethodChannel(
            name: Self.permissionsChannelName,
            binaryMessenger: messenger
        )
        permissionsChannel.setMethodCallHandler { [weak self] call, result in
            self?.handlePermissionCall(call, result: result)
        }

        restoreAlertingAlarmKitAlarms()
        resumeUnfinishedAlarmReminders()
    }

    /// If the app was killed while an alarm was still unresolved, re-arm the
    /// re-alert cascade relative to now. This guarantees that force-quitting
    /// the app cannot silence the alarm: the pending notifications keep
    /// firing with sound and re-open the challenge when tapped.
    private func resumeUnfinishedAlarmReminders() {
        guard let active = loadActiveRingingAlarm(),
              let alarmId = active["alarmId"] as? String,
              !alarmId.isEmpty,
              let record = loadScheduledAlarm(alarmId: alarmId)
        else { return }

        let parsed = parseScheduleArgs(record)
        let nowMillis = Int64(Date().timeIntervalSince1970 * 1000.0)
        scheduleCascadeNotifications(
            center: UNUserNotificationCenter.current(),
            alarmId: alarmId,
            title: parsed.title,
            challengeType: parsed.challengeType,
            targetName: parsed.targetName,
            soundId: parsed.soundId,
            soundPath: record["soundPath"] as? String,
            userInfo: alarmUserInfo(alarmId: alarmId, args: record, parsed: parsed),
            triggerAtMillis: nowMillis
        )

        #if canImport(AlarmKit)
        if #available(iOS 26.0, *) {
            // The alarm is unresolved: make sure an AlarmKit chain exists from
            // now, so killing the app again still cannot silence it.
            Task { @MainActor in
                await AlarmKitScheduler.shared.engage(snapId: alarmId)
            }
        }
        #endif
    }

    /// Called when an AlarmKit alarm is stopped from the system UI while the
    /// app is running — forwards a "stopped" event to Dart and drops the
    /// backup re-alert notifications so a legitimately dismissed alarm
    /// stays silent.
    func emitAlarmKitStopped(_ alarmId: String) {
        cancelFollowUpReminders(alarmId: alarmId)
        DispatchQueue.main.async { [weak self] in
            self?.stopLoopingAudio(clearActiveAlarm: true, alarmId: alarmId)
        }
    }

    /// Called by `AlarmKitScheduler` (only while the app process is alive) when
    /// an alarm leaves `.alerting` without our handoff — i.e. the user stopped
    /// it from the system UI. Challenge alarms are re-armed a few seconds out;
    /// alarms without a challenge are simply reported as stopped.
    ///
    /// This is only the in-process fast path. The guarantee that does NOT
    /// depend on a live process is the pre-scheduled chain in AlarmKitScheduler.
    func handleAlarmKitSystemStop(_ alarmId: String) {
        // When the stop intent already opened the app, the in-app ringing
        // flow owns dismissal (and the intent already armed a retry).
        if (loadActiveRingingAlarm()?["alarmId"] as? String) == alarmId {
            return
        }
        guard let record = loadScheduledAlarm(alarmId: alarmId) else {
            emitAlarmKitStopped(alarmId)
            return
        }
        let parsed = parseScheduleArgs(record)
        guard parsed.challengeType?.isEmpty == false else {
            // No challenge -> a stop is a legitimate dismissal.
            emitAlarmKitStopped(alarmId)
            return
        }
        rearmAlarmKitAlarm(alarmId: alarmId, record: record, parsed: parsed)
    }

    /// Arms a one-shot retry alarm ~10 s out. It is an extra chain member, so
    /// the primary (possibly weekly) alarm is left untouched and everything is
    /// cancelled together when the challenge is completed. If AlarmKit rejects
    /// it, the notification cascade takes over.
    private func rearmAlarmKitAlarm(
        alarmId: String,
        record: [String: Any],
        parsed: ParsedScheduleArgs
    ) {
        #if canImport(AlarmKit)
        if #available(iOS 26.0, *) {
            Task { @MainActor [weak self] in
                guard let self = self else { return }
                let armed = await AlarmKitScheduler.shared.armImmediateRetry(snapId: alarmId)
                if !armed {
                    self.scheduleCascadeNotifications(
                        center: UNUserNotificationCenter.current(),
                        alarmId: alarmId,
                        title: parsed.title,
                        challengeType: parsed.challengeType,
                        targetName: parsed.targetName,
                        soundId: parsed.soundId,
                        soundPath: record["soundPath"] as? String,
                        userInfo: self.alarmUserInfo(
                            alarmId: alarmId,
                            args: record,
                            parsed: parsed
                        ),
                        triggerAtMillis: Int64(Date().timeIntervalSince1970 * 1000.0)
                    )
                }
            }
        } else {
            emitAlarmKitStopped(alarmId)
        }
        #else
        emitAlarmKitStopped(alarmId)
        #endif
    }

    /// Called when the in-app challenge is completed: cancels the AlarmKit
    /// chain (backups, retries, sentinel) of the ring that just ended.
    private func cancelAlarmKitChain(alarmId: String) {
        #if canImport(AlarmKit)
        if #available(iOS 26.0, *) {
            Task { @MainActor in
                AlarmKitScheduler.shared.completeChallenge(alarmId: alarmId)
            }
        }
        #endif
    }

    /// While audio is actually playing for a challenge alarm, keeps the
    /// AlarmKit sentinel pushed ~30 s into the future. When the process dies,
    /// the timer dies, and the sentinel rings.
    private func startChainHeartbeat(alarmId: String) {
        #if canImport(AlarmKit)
        guard #available(iOS 26.0, *) else { return }
        Task { @MainActor [weak self] in
            guard let self = self,
                  AlarmKitScheduler.shared.isChallengeAlarm(alarmId)
            else { return }
            self.chainHeartbeat?.invalidate()
            let tick: @MainActor () -> Void = { [weak self] in
                guard let self = self,
                      self.activeAlarmId == alarmId,
                      self.audioPlayer?.isPlaying == true
                else { return }
                Task { @MainActor in
                    await AlarmKitScheduler.shared.heartbeat(snapId: alarmId)
                }
            }
            tick()
            self.chainHeartbeat = Timer.scheduledTimer(
                withTimeInterval: Self.heartbeatInterval,
                repeats: true
            ) { _ in
                Task { @MainActor in tick() }
            }
        }
        #endif
    }

    private func stopChainHeartbeat() {
        DispatchQueue.main.async { [weak self] in
            self?.chainHeartbeat?.invalidate()
            self?.chainHeartbeat = nil
        }
    }

    @MainActor
    func handleAlarmIntent(_ alarmId: String) {
        guard let record = loadScheduledAlarm(alarmId: alarmId)
        else { return }

        saveActiveRingingAlarm(record)
        resumeInAppAudioIfNeeded()

        var event = bridgePayload(from: record, isRinging: true)
        event["type"] = "fired"
        emitEvent(event)
    }

    /// After the user taps Stop on the system alert, AlarmKit has already
    /// silenced it, so `restoreAlertingAlarmKitAlarms` finds nothing alerting
    /// and would never start in-app audio. If a challenge alarm is unresolved
    /// and nothing is playing, start the in-app audio ourselves.
    private func resumeInAppAudioIfNeeded() {
        guard let active = loadActiveRingingAlarm(),
              let alarmId = active["alarmId"] as? String, !alarmId.isEmpty,
              (active["challengeType"] as? String)?.isEmpty == false,
              audioPlayer?.isPlaying != true
        else { return }
        let started = startLoopingAudio(
            alarmId: alarmId,
            soundId: active["soundId"] as? String,
            soundPath: active["soundPath"] as? String,
            fadeIn: active["fadeIn"] as? Bool ?? false
        )
        NSLog("[SnapWake/Audio] resume in-app audio for \(alarmId): started=\(started)")
    }

    /// If an AlarmKit alarm is currently firing (e.g. the user tapped its
    /// "Open" button or the app launched while it alerted), hand off to the
    /// in-app ringing flow: restore the record, take over audio, and stop the
    /// system alert so sound doesn't play twice.
    func restoreAlertingAlarmKitAlarms() {
        #if canImport(AlarmKit)
        if #available(iOS 26.0, *) {
            Task { @MainActor in
                AlarmKitScheduler.shared.ensureObserving()
                for entry in AlarmKitScheduler.shared.alertingAlarms() {
                    let snapId = entry.snapWakeId
                    guard let record = loadScheduledAlarm(alarmId: snapId) else { continue }
                    if snapId == activeAlarmId {
                        // A re-armed alert firing while the in-app challenge
                        // is already ringing — silence the duplicate system
                        // alert instead of restarting the flow.
                        AlarmKitScheduler.shared.stopAlerting(kitId: entry.kitId)
                        continue
                    }
                    saveActiveRingingAlarm(record)
                    _ = startLoopingAudio(
                        alarmId: snapId,
                        soundId: record["soundId"] as? String,
                        soundPath: record["soundPath"] as? String,
                        fadeIn: record["fadeIn"] as? Bool ?? false
                    )
                    AlarmKitScheduler.shared.stopAlerting(kitId: entry.kitId)
                    var fired = bridgePayload(from: record, isRinging: true)
                    fired["type"] = "fired"
                    emitEvent(fired)
                }
            }
        }
        #endif
    }

    // MARK: - FlutterStreamHandler

    func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
        eventSink = events
        if let pending = pendingEvent {
            pendingEvent = nil
            events(pending)
        }
        return nil
    }

    func onCancel(withArguments arguments: Any?) -> FlutterError? {
        eventSink = nil
        return nil
    }

    private func emitEvent(_ payload: [String: Any?]) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            if let sink = self.eventSink {
                sink(payload)
            } else {
                self.pendingEvent = payload
            }
        }
    }

    // MARK: - Alarm Channel Handlers

    private func handleAlarmCall(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        switch call.method {
        case "scheduleAlarm":
            guard let args = call.arguments as? [String: Any],
                  let alarmId = args["alarmId"] as? String,
                  !alarmId.isEmpty else {
                result(FlutterError(code: "INVALID_ARGS", message: "Missing alarm payload", details: nil))
                return
            }
            scheduleAlarm(args: args) { success in
                result(success)
            }

        case "cancelAlarm":
            let args = call.arguments as? [String: Any]
            let alarmId = args?["alarmId"] as? String ?? ""
            guard !alarmId.isEmpty else {
                result(false)
                return
            }
            cancelAlarm(alarmId: alarmId)
            result(true)

        case "startRingingAudio":
            let args = call.arguments as? [String: Any]
            let alarmId = args?["alarmId"] as? String ?? ""
            guard !alarmId.isEmpty else {
                result(false)
                return
            }
            let soundId = args?["soundId"] as? String
            var record = loadActiveRingingAlarm()
                ?? loadScheduledAlarm(alarmId: alarmId)
                ?? [
                    "alarmId": alarmId,
                    "challengeType": NSNull(),
                    "targetObjectId": NSNull(),
                    "soundId": soundId ?? NSNull(),
                    "triggerAtMillis": Int64(Date().timeIntervalSince1970 * 1000.0),
                ]
            if let soundId = soundId {
                record["soundId"] = soundId
            }
            if let soundPath = args?["soundPath"] as? String, !soundPath.isEmpty {
                record["soundPath"] = soundPath
            }
            saveActiveRingingAlarm(record)
            let started = startLoopingAudio(
                alarmId: alarmId,
                soundId: soundId ?? (record["soundId"] as? String),
                soundPath: record["soundPath"] as? String,
                fadeIn: record["fadeIn"] as? Bool ?? false
            )
            if started {
                var event = bridgePayload(from: record, isRinging: true)
                event["type"] = "ringing"
                emitEvent(event)
            }
            result(started)

        case "stopRingingAudio":
            let args = call.arguments as? [String: Any]
            let alarmId = args?["alarmId"] as? String ?? activeAlarmId
            stopLoopingAudio(clearActiveAlarm: true, alarmId: alarmId)
            result(true)

        case "completeAlarmChallenge":
            let args = call.arguments as? [String: Any]
            let alarmId = args?["alarmId"] as? String ?? activeAlarmId
            if let alarmId = alarmId, !alarmId.isEmpty {
                cancelFollowUpReminders(alarmId: alarmId)
                cancelAlarmKitChain(alarmId: alarmId)
            }
            stopLoopingAudio(clearActiveAlarm: true, alarmId: alarmId)
            result(true)

        case "getActiveRingingAlarm":
            if let active = loadActiveRingingAlarm() {
                result(bridgePayload(from: active, isRinging: true))
            } else {
                result(nil)
            }

        default:
            result(FlutterMethodNotImplemented)
        }
    }

    // MARK: - Scheduling & Persistence

    private struct ParsedScheduleArgs {
        let title: String
        let challengeType: String?
        let targetName: String?
        let soundId: String?
        let hour: Int
        let minute: Int
        let repeatDays: [Int]
        let triggerAtMillis: Int64
    }

    private func parseScheduleArgs(_ args: [String: Any]) -> ParsedScheduleArgs {
        let label = (args["label"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let title = (label?.isEmpty == false) ? label! : "SnapWake Alarm"
        let targetName = (args["targetObjectName"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        return ParsedScheduleArgs(
            title: title,
            challengeType: args["challengeType"] as? String,
            targetName: targetName,
            soundId: args["soundId"] as? String,
            hour: (args["hour"] as? NSNumber)?.intValue ?? 7,
            minute: (args["minute"] as? NSNumber)?.intValue ?? 0,
            repeatDays: (args["repeatDays"] as? [NSNumber])?.map { $0.intValue } ?? [],
            triggerAtMillis: (args["triggerAtMillis"] as? NSNumber)?.int64Value
                ?? Int64(Date().timeIntervalSince1970 * 1000.0)
        )
    }

    private func scheduleAlarm(args: [String: Any], completion: @escaping (Bool) -> Void) {
        guard let alarmId = args["alarmId"] as? String, !alarmId.isEmpty else {
            completion(false)
            return
        }

        saveScheduledAlarm(alarmId: alarmId, record: args)
        UserDefaults.standard.removeObject(
            forKey: "snapwake_alarmkit_rearm_\(alarmId)"
        )
        clearPendingRequests(for: alarmId)
        let parsed = parseScheduleArgs(args)

        #if canImport(AlarmKit)
        if #available(iOS 26.0, *) {
            Task { [weak self] in
                guard let self = self else {
                    completion(false)
                    return
                }
                let soundPath = args["soundPath"] as? String
                let scheduled = await AlarmKitScheduler.shared.scheduleAlarm(
                    alarmId: alarmId,
                    title: parsed.title,
                    challengeType: parsed.challengeType,
                    targetName: parsed.targetName,
                    soundId: parsed.soundId,
                    soundPath: soundPath,
                    hour: parsed.hour,
                    minute: parsed.minute,
                    repeatDays: parsed.repeatDays,
                    triggerAtMillis: parsed.triggerAtMillis,
                    soundName: alarmKitSoundName(
                        soundId: parsed.soundId,
                        soundPath: soundPath
                    )
                )
                if scheduled {
                    // Rescheduling replaces chain entries; if this alarm is
                    // ringing right now, rebuild the engaged chain.
                    if (self.loadActiveRingingAlarm()?["alarmId"] as? String) == alarmId {
                        await AlarmKitScheduler.shared.engage(snapId: alarmId)
                    }
                    // AlarmKit alerts are stopped the moment the user
                    // dismisses them, so layer the notification cascade on
                    // top: it keeps re-alerting with sound until the alarm
                    // is completed or cancelled, even if the app is dead.
                    scheduleCascadeNotifications(
                        center: UNUserNotificationCenter.current(),
                        alarmId: alarmId,
                        title: parsed.title,
                        challengeType: parsed.challengeType,
                        targetName: parsed.targetName,
                        soundId: parsed.soundId,
                        soundPath: soundPath,
                        userInfo: alarmUserInfo(
                            alarmId: alarmId,
                            args: args,
                            parsed: parsed
                        ),
                        triggerAtMillis: parsed.triggerAtMillis
                    )
                    completion(true)
                } else {
                    self.scheduleAlarmViaNotifications(
                        alarmId: alarmId,
                        args: args,
                        parsed: parsed,
                        completion: completion
                    )
                }
            }
            return
        }
        #endif

        scheduleAlarmViaNotifications(
            alarmId: alarmId,
            args: args,
            parsed: parsed,
            completion: completion
        )
    }

    /// Shared payload stored in notification `userInfo` and reused by the
    /// cascade/follow-up reminders so any delivered alert can rebuild the
    /// full ringing record.
    private func alarmUserInfo(
        alarmId: String,
        args: [String: Any],
        parsed: ParsedScheduleArgs
    ) -> [AnyHashable: Any] {
        return [
            "alarmId": alarmId,
            "challengeType": parsed.challengeType ?? "",
            "targetObjectId": (args["targetObjectId"] as? String) ?? "",
            "soundId": parsed.soundId ?? "",
            "triggerAtMillis": parsed.triggerAtMillis,
            "targetObjectName": parsed.targetName ?? "",
            "label": parsed.title,
            "soundPath": (args["soundPath"] as? String) ?? "",
            "fadeIn": (args["fadeIn"] as? Bool) ?? false,
        ]
    }

    private func scheduleAlarmViaNotifications(
        alarmId: String,
        args: [String: Any],
        parsed: ParsedScheduleArgs,
        completion: @escaping (Bool) -> Void
    ) {
        let title = parsed.title
        let challengeType = parsed.challengeType
        let targetName = parsed.targetName
        let soundId = parsed.soundId
        let hour = parsed.hour
        let minute = parsed.minute
        let repeatDays = parsed.repeatDays
        let triggerAtMillis = parsed.triggerAtMillis

        let content = UNMutableNotificationContent()
        content.title = title
        if challengeType == "scan" {
            let targetLabel = (targetName?.isEmpty == false) ? targetName! : "registered object"
            content.body = "Scan \(targetLabel) to dismiss alarm"
            content.categoryIdentifier = Self.categoryScan
        } else {
            content.body = "Alarm ringing"
            content.categoryIdentifier = Self.categoryDefault
        }
        content.sound = notificationSound(
            for: soundId,
            soundPath: (args["soundPath"] as? String)
        )
        content.userInfo = alarmUserInfo(
            alarmId: alarmId,
            args: args,
            parsed: parsed
        )
        if #available(iOS 15.0, *) {
            content.interruptionLevel = .timeSensitive
        }

        let center = UNUserNotificationCenter.current()
        scheduleCascadeNotifications(
            center: center,
            alarmId: alarmId,
            title: title,
            challengeType: challengeType,
            targetName: targetName,
            soundId: soundId,
            soundPath: (args["soundPath"] as? String),
            userInfo: content.userInfo,
            triggerAtMillis: triggerAtMillis
        )
        let group = DispatchGroup()
        var overallSuccess = true

        if repeatDays.isEmpty {
            let triggerDate = Date(timeIntervalSince1970: TimeInterval(triggerAtMillis) / 1000.0)
            let components = Calendar.current.dateComponents(
                [.year, .month, .day, .hour, .minute, .second],
                from: triggerDate
            )
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            let request = UNNotificationRequest(
                identifier: requestIdentifier(alarmId: alarmId),
                content: content,
                trigger: trigger
            )
            group.enter()
            center.add(request) { error in
                if error != nil { overallSuccess = false }
                group.leave()
            }
        } else {
            for isoDay in repeatDays {
                var components = DateComponents()
                components.weekday = (isoDay % 7) + 1
                components.hour = hour
                components.minute = minute
                components.second = 0

                let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
                let request = UNNotificationRequest(
                    identifier: requestIdentifier(alarmId: alarmId, day: isoDay),
                    content: content,
                    trigger: trigger
                )
                group.enter()
                center.add(request) { error in
                    if error != nil { overallSuccess = false }
                    group.leave()
                }
            }
        }

        group.notify(queue: .main) {
            completion(overallSuccess)
        }
    }

    /// Schedules one-shot backup notifications at fixed offsets after
    /// [triggerAtMillis]. They carry the same payload so tapping any of them
    /// opens the ringing flow, and they are removed when the alarm is
    /// cancelled or completed.
    private func scheduleCascadeNotifications(
        center: UNUserNotificationCenter,
        alarmId: String,
        title: String,
        challengeType: String?,
        targetName: String?,
        soundId: String?,
        soundPath: String?,
        userInfo: [AnyHashable: Any],
        triggerAtMillis: Int64
    ) {
        // Alarms without a challenge may be dismissed normally: no re-alerts.
        guard challengeType?.isEmpty == false else { return }

        let baseDate = Date(timeIntervalSince1970: TimeInterval(triggerAtMillis) / 1000.0)

        let body: String
        let category: String
        if challengeType == "scan" {
            let targetLabel = (targetName?.isEmpty == false) ? targetName! : "registered object"
            body = "Challenge still active: scan \(targetLabel)"
            category = Self.categoryScan
        } else {
            body = "Alarm still ringing"
            category = Self.categoryDefault
        }

        for (index, offset) in Self.cascadeOffsetsSeconds.enumerated() {
            let fireDate = baseDate.addingTimeInterval(offset)
            let components = Calendar.current.dateComponents(
                [.year, .month, .day, .hour, .minute, .second],
                from: fireDate
            )
            let content = UNMutableNotificationContent()
            content.title = title
            content.body = body
            content.categoryIdentifier = category
            content.sound = notificationSound(for: soundId, soundPath: soundPath)
            content.userInfo = userInfo
            if #available(iOS 15.0, *) {
                content.interruptionLevel = .timeSensitive
            }

            let request = UNNotificationRequest(
                identifier: cascadeIdentifier(alarmId: alarmId, index: index),
                content: content,
                trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            )
            center.add(request, withCompletionHandler: nil)
        }
    }

    private func cascadeIdentifier(alarmId: String, index: Int) -> String {
        return "snapwake_cascade_\(alarmId)_\(index)"
    }

    private func cancelAlarm(alarmId: String) {
        removeScheduledAlarm(alarmId: alarmId)
        UserDefaults.standard.removeObject(
            forKey: "snapwake_alarmkit_rearm_\(alarmId)"
        )
        clearPendingRequests(for: alarmId)
        cancelFollowUpReminders(alarmId: alarmId)
        #if canImport(AlarmKit)
        if #available(iOS 26.0, *) {
            Task { @MainActor in
                AlarmKitScheduler.shared.cancelAlarm(alarmId: alarmId)
            }
        }
        #endif
        if activeAlarmId == alarmId || (loadActiveRingingAlarm()?["alarmId"] as? String) == alarmId {
            stopLoopingAudio(clearActiveAlarm: true, alarmId: alarmId)
        }
    }

    private func clearPendingRequests(for alarmId: String) {
        var ids = [requestIdentifier(alarmId: alarmId)]
        for day in 1...7 {
            ids.append(requestIdentifier(alarmId: alarmId, day: day))
        }
        ids += cascadeIdentifiers(alarmId: alarmId)
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ids)
    }

    private func scheduleFollowUpReminders(from userInfo: [AnyHashable: Any], immediateDelay: TimeInterval = 10) {
        guard let alarmId = userInfo["alarmId"] as? String, !alarmId.isEmpty else { return }
        guard (userInfo["challengeType"] as? String)?.isEmpty == false else { return }

        let center = UNUserNotificationCenter.current()
        cancelFollowUpReminders(alarmId: alarmId)

        let challengeType = userInfo["challengeType"] as? String
        let isScanChallenge = challengeType == "scan"
        let delays: [TimeInterval] = [immediateDelay, immediateDelay + 12, immediateDelay + 24]
        for (index, delay) in delays.enumerated() {
            let content = UNMutableNotificationContent()
            let label = (userInfo["label"] as? String)?.isEmpty == false ? (userInfo["label"] as! String) : "SnapWake Alarm"
            content.title = label
            if isScanChallenge {
                let target = (userInfo["targetObjectName"] as? String)?.isEmpty == false ? (userInfo["targetObjectName"] as! String) : "registered object"
                content.body = "Challenge still active: scan \(target)"
                content.categoryIdentifier = Self.categoryScan
            } else {
                content.body = "Alarm still ringing"
                content.categoryIdentifier = Self.categoryDefault
            }
            content.sound = notificationSound(
                for: userInfo["soundId"] as? String,
                soundPath: userInfo["soundPath"] as? String
            )
            content.userInfo = userInfo
            if #available(iOS 15.0, *) {
                content.interruptionLevel = .timeSensitive
            }

            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, delay), repeats: false)
            let req = UNNotificationRequest(
                identifier: followUpIdentifier(alarmId: alarmId, index: index),
                content: content,
                trigger: trigger
            )
            center.add(req, withCompletionHandler: nil)
        }
    }

    private func cancelFollowUpReminders(alarmId: String) {
        let ids = (0..<3).map { followUpIdentifier(alarmId: alarmId, index: $0) }
            + cascadeIdentifiers(alarmId: alarmId)
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: ids)
        center.removeDeliveredNotifications(withIdentifiers: ids + [requestIdentifier(alarmId: alarmId)])
    }

    private func cascadeIdentifiers(alarmId: String) -> [String] {
        return (0..<Self.cascadeOffsetsSeconds.count).map {
            cascadeIdentifier(alarmId: alarmId, index: $0)
        }
    }

    private func requestIdentifier(alarmId: String, day: Int? = nil) -> String {
        if let day = day {
            return "snapwake_alarm_\(alarmId)_d\(day)"
        }
        return "snapwake_alarm_\(alarmId)"
    }

    private func followUpIdentifier(alarmId: String, index: Int) -> String {
        return "snapwake_followup_\(alarmId)_\(index)"
    }

    // MARK: - AVAudioSession & Playback

    private func notificationSound(for soundId: String?, soundPath: String? = nil) -> UNNotificationSound {
        if let name = systemSoundName(soundId: soundId, soundPath: soundPath) {
            return UNNotificationSound(named: UNNotificationSoundName(rawValue: name))
        }
        return .default
    }

    /// Resolves the file name (inside `Library/Sounds`) for
    /// `UNNotificationSound` and AlarmKit `AlertSound.named`. Both APIs
    /// resolve sounds by filename extension, not content — the source is
    /// copied under the extension sniffed from its magic bytes.
    private func systemSoundName(soundId: String?, soundPath: String?) -> String? {
        let sourceUrl: URL?
        if let soundPath, !soundPath.isEmpty {
            sourceUrl = URL(fileURLWithPath: soundPath)
        } else {
            sourceUrl = flutterAssetUrl(for: bundledSoundFilename(for: soundId))
        }
        guard let sourceUrl,
              FileManager.default.fileExists(atPath: sourceUrl.path),
              let ext = sniffedAudioExtension(for: sourceUrl)
        else { return nil }
        return ensureSystemSoundInLibrarySounds(sourceUrl: sourceUrl, ext: ext)
    }

    /// Copies [sourceUrl] into `Library/Sounds/<base>.<ext>`, returning the
    /// file name for `named` APIs, or nil on failure.
    private func ensureSystemSoundInLibrarySounds(sourceUrl: URL, ext: String) -> String? {
        guard let libraryDir = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask).first else {
            return nil
        }
        let soundsDir = libraryDir.appendingPathComponent("Sounds", isDirectory: true)
        let name = "\(sourceUrl.deletingPathExtension().lastPathComponent).\(ext)"
        let destUrl = soundsDir.appendingPathComponent(name)
        if FileManager.default.fileExists(atPath: destUrl.path) {
            return name
        }
        do {
            try FileManager.default.createDirectory(at: soundsDir, withIntermediateDirectories: true)
            try FileManager.default.copyItem(at: sourceUrl, to: destUrl)
            return name
        } catch {
            return nil
        }
    }

    /// Maps magic bytes to the file extension iOS sound APIs expect.
    /// Returns nil for containers they can't decode (ogg, flac, ADTS).
    private func sniffedAudioExtension(for url: URL) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url),
              let data = try? handle.read(upToCount: 16),
              data.count >= 12
        else { return nil }
        try? handle.close()
        let b = [UInt8](data)
        func tag(_ o: Int) -> String {
            String(bytes: b[o..<o + 4], encoding: .ascii) ?? ""
        }
        if tag(0) == "RIFF" { return "wav" }
        if tag(0) == "FORM" { return "aif" }
        if tag(0) == "caff" || tag(0) == "kuki" { return "caf" }
        if tag(4) == "ftyp" { return "m4a" }
        if tag(0) == "ID3" { return "mp3" }
        if b[0] == 0xFF {
            // AAC ADTS sync (0xFFFx) isn't decodable by the sound APIs.
            if (b[1] & 0xF6) == 0xF0 { return nil }
            if (b[1] & 0xE0) == 0xE0 { return "mp3" }
        }
        return nil
    }

    /// Extensions AVAudioPlayer is known to accept. Anything else (e.g. the
    /// bundled `.audio` assets, which are AAC/MP4 content) is copied to a
    /// temp file under the extension sniffed from its magic bytes — a pure
    /// rename, no transcoding.
    private static let avAudioPlayerExtensions: Set<String> = [
        "mp3", "m4a", "mp4", "m4b", "aac", "wav", "caf", "aif", "aiff",
    ]

    private func playableURL(for sourceUrl: URL) -> URL {
        if Self.avAudioPlayerExtensions.contains(sourceUrl.pathExtension.lowercased()) {
            return sourceUrl
        }
        guard let ext = sniffedAudioExtension(for: sourceUrl) else { return sourceUrl }
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("snapwake_audio", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let dest = dir.appendingPathComponent(
            "\(sourceUrl.deletingPathExtension().lastPathComponent).\(ext)"
        )
        if !FileManager.default.fileExists(atPath: dest.path) {
            try? FileManager.default.copyItem(at: sourceUrl, to: dest)
        }
        return FileManager.default.fileExists(atPath: dest.path) ? dest : sourceUrl
    }

    private func bundledSoundFilename(for soundId: String?) -> String {
        // Built-in ids follow `builtin_<file>` and map to `assets/ringtones/<file>.audio`.
        if let soundId, soundId.hasPrefix("builtin_") {
            return "\(soundId.dropFirst("builtin_".count)).audio"
        }
        return "miku_alarm.audio"
    }

    private func flutterAssetUrl(for filename: String) -> URL? {
        let assetPath = "assets/ringtones/\(filename)"
        let key = FlutterDartProject.lookupKey(forAsset: assetPath)
        if let url = Bundle.main.url(forResource: key, withExtension: nil) {
            return url
        }
        let candidates = [
            "Frameworks/App.framework/flutter_assets/\(key)",
            "Frameworks/Flutter.framework/flutter_assets/\(key)",
            "flutter_assets/\(key)",
        ]
        for relative in candidates {
            let url = Bundle.main.bundleURL.appendingPathComponent(relative)
            if FileManager.default.fileExists(atPath: url.path) {
                return url
            }
        }
        return nil
    }

    /// Resolves the AlarmKit alert sound to a file name inside
    /// `Library/Sounds` (or nil for the system default).
    private func alarmKitSoundName(soundId: String?, soundPath: String?) -> String? {
        systemSoundName(soundId: soundId, soundPath: soundPath)
    }

    private static let fadeInDuration: TimeInterval = 2.5

    /// Plays [player], optionally ramping its volume from silence to full
    /// over [fadeInDuration] when [fadeIn] is set.
    private func startPlayback(_ player: AVAudioPlayer, fadeIn: Bool) -> Bool {
        player.volume = fadeIn ? 0 : 1.0
        guard player.play() else { return false }
        if let id = activeAlarmId { startChainHeartbeat(alarmId: id) }
        guard fadeIn else { return true }
        fadeInTimer?.invalidate()
        let startedAt = Date()
        fadeInTimer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { timer in
            let progress = min(1.0, Date().timeIntervalSince(startedAt) / Self.fadeInDuration)
            player.volume = Float(progress)
            if progress >= 1.0 {
                timer.invalidate()
            }
        }
        return true
    }

    private func startLoopingAudio(alarmId: String, soundId: String?, soundPath: String? = nil, fadeIn: Bool = false) -> Bool {
        stopAudioPlayerOnly()
        activeAlarmId = alarmId

        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default, options: [])
            try session.setActive(true)
        } catch {
            // Continue attempting player initialization even if session activation logs an error.
        }

        // Custom ringtones are materialized to a stable file path by the Dart
        // side at schedule time; prefer it over the bundled fallbacks.
        if let soundPath = soundPath, !soundPath.isEmpty,
           FileManager.default.fileExists(atPath: soundPath) {
            do {
                let player = try AVAudioPlayer(
                    contentsOf: playableURL(for: URL(fileURLWithPath: soundPath))
                )
                player.numberOfLoops = -1
                player.prepareToPlay()
                audioPlayer = player
                return startPlayback(player, fadeIn: fadeIn)
            } catch {
                // Fall through to bundled assets.
            }
        }

        let filename = bundledSoundFilename(for: soundId)
        guard let url = flutterAssetUrl(for: filename) ?? flutterAssetUrl(for: "miku_alarm.audio") else {
            NSLog("[SnapWake/Audio] bundled sound not found: \(filename)")
            return false
        }

        do {
            let player = try AVAudioPlayer(contentsOf: playableURL(for: url))
            player.numberOfLoops = -1
            player.prepareToPlay()
            audioPlayer = player
            return startPlayback(player, fadeIn: fadeIn)
        } catch {
            return false
        }
    }

    private func stopLoopingAudio(clearActiveAlarm: Bool, alarmId: String?) {
        stopChainHeartbeat()
        stopAudioPlayerOnly()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)

        let stoppedId = alarmId ?? activeAlarmId
        activeAlarmId = nil

        if clearActiveAlarm {
            let current = loadActiveRingingAlarm()
            if alarmId == nil || (current?["alarmId"] as? String) == alarmId {
                UserDefaults.standard.removeObject(forKey: Self.activeRingingAlarmKey)
            }
        }

        if let stoppedId = stoppedId, !stoppedId.isEmpty {
            emitEvent([
                "type": "stopped",
                "alarmId": stoppedId,
                "isRinging": false,
            ])
        }
    }

    private func stopAudioPlayerOnly() {
        fadeInTimer?.invalidate()
        fadeInTimer = nil
        audioPlayer?.stop()
        audioPlayer = nil
    }

    private func registerAudioSessionNotifications() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleAudioInterruption(_:)),
            name: AVAudioSession.interruptionNotification,
            object: AVAudioSession.sharedInstance()
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleRouteChange(_:)),
            name: AVAudioSession.routeChangeNotification,
            object: AVAudioSession.sharedInstance()
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleAppDidBecomeActive),
            name: UIApplication.didBecomeActiveNotification,
            object: nil
        )
    }

    @objc private func handleAppDidBecomeActive() {
        resumeInAppAudioIfNeeded()
        restoreAlertingAlarmKitAlarms()
    }

    @objc private func handleAudioInterruption(_ notification: Notification) {
        guard let userInfo = notification.userInfo,
              let typeValue = userInfo[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: typeValue) else {
            return
        }

        if type == .ended, activeAlarmId != nil {
            try? AVAudioSession.sharedInstance().setActive(true)
            if audioPlayer?.isPlaying == false {
                audioPlayer?.play()
            }
        }
    }

    @objc private func handleRouteChange(_ notification: Notification) {
        guard activeAlarmId != nil,
              let reasonValue = notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
              let reason = AVAudioSession.RouteChangeReason(rawValue: reasonValue) else {
            return
        }

        if reason == .oldDeviceUnavailable, audioPlayer?.isPlaying == false {
            try? AVAudioSession.sharedInstance().setActive(true)
            audioPlayer?.play()
        }
    }

    // MARK: - UNUserNotificationCenterDelegate

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        let userInfo = notification.request.content.userInfo
        if let alarmId = userInfo["alarmId"] as? String, !alarmId.isEmpty {
            let record = recordFromUserInfo(userInfo)
            saveActiveRingingAlarm(record)
            _ = startLoopingAudio(
                alarmId: alarmId,
                soundId: userInfo["soundId"] as? String,
                soundPath: record["soundPath"] as? String,
                fadeIn: record["fadeIn"] as? Bool ?? false
            )
            scheduleFollowUpReminders(from: userInfo, immediateDelay: 12)
            var fired = bridgePayload(from: record, isRinging: true)
            fired["type"] = "fired"
            emitEvent(fired)
        }

        if #available(iOS 14.0, *) {
            completionHandler([.banner, .list, .sound])
        } else {
            completionHandler([.alert, .sound])
        }
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let userInfo = response.notification.request.content.userInfo
        guard let alarmId = userInfo["alarmId"] as? String, !alarmId.isEmpty else {
            completionHandler()
            return
        }

        let record = recordFromUserInfo(userInfo)

        if response.actionIdentifier == UNNotificationDismissActionIdentifier {
            // Re-notify when dismissed without finishing the alarm in-app.
            saveActiveRingingAlarm(record)
            scheduleFollowUpReminders(from: userInfo, immediateDelay: 5)
            completionHandler()
            return
        }

        saveActiveRingingAlarm(record)
        _ = startLoopingAudio(
            alarmId: alarmId,
            soundId: userInfo["soundId"] as? String,
            soundPath: record["soundPath"] as? String,
            fadeIn: record["fadeIn"] as? Bool ?? false
        )
        scheduleFollowUpReminders(from: userInfo, immediateDelay: 15)

        var opened = bridgePayload(from: record, isRinging: true)
        opened["type"] = "notification_opened"
        emitEvent(opened)
        completionHandler()
    }

    // MARK: - Permissions Channel

    private func handlePermissionCall(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        switch call.method {
        case "checkCapabilities":
            let cameraStatus = AVCaptureDevice.authorizationStatus(for: .video)
            let cameraGranted = cameraStatus == .authorized
            UNUserNotificationCenter.current().getNotificationSettings { settings in
                let notificationsGranted =
                    settings.authorizationStatus == .authorized ||
                    settings.authorizationStatus == .provisional ||
                    settings.authorizationStatus == .ephemeral
                var timeSensitiveGranted = notificationsGranted
                if #available(iOS 15.0, *) {
                    timeSensitiveGranted = notificationsGranted && settings.timeSensitiveSetting != .disabled
                }
                DispatchQueue.main.async {
                    result([
                        "notifications": notificationsGranted,
                        "exactAlarm": true,
                        "fullScreenIntent": true,
                        "ignoreBatteryOptimizations": true,
                        "camera": cameraGranted,
                        "timeSensitiveNotifications": timeSensitiveGranted,
                    ])
                }
            }

        case "requestNotifications":
            registerNotifications()
            UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
                DispatchQueue.main.async {
                    result(granted)
                }
            }

        case "requestCamera":
            let current = AVCaptureDevice.authorizationStatus(for: .video)
            if current == .authorized {
                result(true)
                return
            }
            if current == .denied || current == .restricted {
                result(false)
                return
            }
            AVCaptureDevice.requestAccess(for: .video) { granted in
                DispatchQueue.main.async {
                    result(granted)
                }
            }

        case "openAppSettings":
            guard let url = URL(string: UIApplication.openSettingsURLString) else {
                result(false)
                return
            }
            DispatchQueue.main.async {
                UIApplication.shared.open(url, options: [:]) { opened in
                    result(opened)
                }
            }

        default:
            result(FlutterMethodNotImplemented)
        }
    }

    // MARK: - UserDefaults Persistence Helpers

    private func recordFromUserInfo(_ userInfo: [AnyHashable: Any]) -> [String: Any] {
        let alarmId = userInfo["alarmId"] as? String ?? ""
        let challengeRaw = userInfo["challengeType"] as? String
        let targetRaw = userInfo["targetObjectId"] as? String
        let soundRaw = userInfo["soundId"] as? String
        let soundPathRaw = userInfo["soundPath"] as? String
        let triggerRaw = (userInfo["triggerAtMillis"] as? NSNumber)?.int64Value
            ?? Int64(Date().timeIntervalSince1970 * 1000.0)

        return [
            "alarmId": alarmId,
            "challengeType": (challengeRaw?.isEmpty == false) ? challengeRaw! : NSNull(),
            "targetObjectId": (targetRaw?.isEmpty == false) ? targetRaw! : NSNull(),
            "soundId": (soundRaw?.isEmpty == false) ? soundRaw! : NSNull(),
            "soundPath": (soundPathRaw?.isEmpty == false) ? soundPathRaw! : NSNull(),
            "fadeIn": userInfo["fadeIn"] as? Bool ?? false,
            "triggerAtMillis": triggerRaw,
        ]
    }

    private func bridgePayload(from record: [String: Any], isRinging: Bool) -> [String: Any?] {
        let challengeRaw = record["challengeType"] as? String
        let targetRaw = record["targetObjectId"] as? String
        let soundRaw = record["soundId"] as? String
        return [
            "alarmId": record["alarmId"] as? String ?? "",
            "challengeType": (challengeRaw?.isEmpty == false) ? challengeRaw : nil,
            "targetObjectId": (targetRaw?.isEmpty == false) ? targetRaw : nil,
            "soundId": (soundRaw?.isEmpty == false) ? soundRaw : nil,
            "triggerAtMillis": (record["triggerAtMillis"] as? NSNumber)?.int64Value,
            "isRinging": isRinging,
        ]
    }

    private func saveScheduledAlarm(alarmId: String, record: [String: Any]) {
        var root = UserDefaults.standard.dictionary(forKey: Self.scheduledAlarmsKey) as? [String: [String: Any]] ?? [:]
        var clean: [String: Any] = [:]
        for (key, value) in record {
            if !(value is NSNull) {
                clean[key] = value
            }
        }
        root[alarmId] = clean
        UserDefaults.standard.set(root, forKey: Self.scheduledAlarmsKey)
    }

    private func loadScheduledAlarm(alarmId: String) -> [String: Any]? {
        let root = UserDefaults.standard.dictionary(forKey: Self.scheduledAlarmsKey) as? [String: [String: Any]]
        return root?[alarmId]
    }

    private func removeScheduledAlarm(alarmId: String) {
        var root = UserDefaults.standard.dictionary(forKey: Self.scheduledAlarmsKey) as? [String: [String: Any]] ?? [:]
        root.removeValue(forKey: alarmId)
        UserDefaults.standard.set(root, forKey: Self.scheduledAlarmsKey)
    }

    private func saveActiveRingingAlarm(_ record: [String: Any]) {
        var clean: [String: Any] = [:]
        for (key, value) in record {
            if !(value is NSNull) {
                clean[key] = value
            }
        }
        UserDefaults.standard.set(clean, forKey: Self.activeRingingAlarmKey)
    }

    private func loadActiveRingingAlarm() -> [String: Any]? {
        return UserDefaults.standard.dictionary(forKey: Self.activeRingingAlarmKey)
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }
}
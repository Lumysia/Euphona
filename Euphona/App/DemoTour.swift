#if DEBUG
import EuphonaKit
import SwiftData
import SwiftUI
#if os(iOS)
import UIKit
#endif

@MainActor @Observable
final class DemoTour {
    static let shared = DemoTour()
    static var isOn: Bool { UserDefaults.standard.bool(forKey: "demo_tour") }

    enum Step { case idle, importAudio, openTool, startTool, closeTool }
    enum Phase { case off, ready, starting, recording, closing, finished }
    enum Setback { case leftApp, notStarted }

    private(set) var step: Step = .idle
    private(set) var phase: Phase = .off
    private(set) var setback: Setback?
    var analysisFinished = false

    struct Actions {
        var selectTab: (AppTab) -> Void
        var startAnalysis: () -> Void
        var closeAnalysis: () -> Void
        var context: ModelContext
    }

    private var actions: Actions?
    private var take: Task<Void, Never>?
    private var recorder: DemoRecorder?
    private var observers: [NSObjectProtocol] = []
    private let since: Date = UserDefaults.standard.string(forKey: "demo_tour_since")
        .flatMap { try? Date($0, strategy: .iso8601) } ?? .now

    func start(_ actions: Actions) {
        guard Self.isOn, phase == .off else { return }
        self.actions = actions
        DemoLog.write("launch: tour on, record to \(Self.recording?.lastPathComponent ?? "nothing"), tour records after \(since.formatted(.iso8601))")
        if let final = Self.recording { Self.moveAside(final) }
        #if os(macOS)
        record()
        #else
        UIApplication.shared.isIdleTimerDisabled = true
        observeLifecycle()
        phase = .ready
        DemoLog.write("start card shown")
        #endif
    }

    func begin() {
        guard phase == .ready else { return }
        DemoLog.write("start card tapped")
        record()
    }

    private func record() {
        phase = .starting
        setback = nil
        take = Task { await recordTake() }
    }

    private func recordTake() async {
        guard let actions else { return }
        reset(actions)
        removeEarlierTakes(actions.context)
        let final = Self.recording
        let url = final.map(Self.takeFile)
        do {
            if let url { recorder = try await DemoRecorder.start(to: url) }
        } catch {
            DemoLog.write("recording did not start: \(DemoLog.describe(error))")
            endWithoutTake(.notStarted)
            return
        }
        #if os(iOS)
        guard UIApplication.shared.applicationState != .background else {
            phase = .recording
            interrupt("app in the background when capture started")
            return
        }
        #endif
        phase = .recording
        DemoLog.write("tour started")
        do { try await tour(actions) } catch {
            return
        }
        phase = .closing
        let complete = await recorder?.stop() ?? false
        recorder = nil
        if let url, let final, complete {
            do {
                try FileManager.default.moveItem(at: url, to: final)
                DemoLog.write("take finished: \(final.lastPathComponent)")
            } catch {
                DemoLog.write("could not name the take \(final.lastPathComponent): \(DemoLog.describe(error))")
            }
        } else {
            DemoLog.write("tour finished without a complete recording")
        }
        phase = .finished
        #if os(macOS)
        NSApp.terminate(nil)
        #else
        UIApplication.shared.isIdleTimerDisabled = false
        #endif
    }

    private func tour(_ actions: Actions) async throws {
        try await pause(5)
        actions.startAnalysis()
        try await pause(3.5)
        step = .importAudio
        for _ in 0..<240 where !analysisFinished { try await pause(0.25) }
        DemoLog.write(analysisFinished ? "analysis finished" : "analysis still running after 60 s")
        try await pause(12)
        actions.closeAnalysis()
        try await pause(2.5)
        actions.selectTab(.practice)
        try await pause(3)
        step = .openTool
        try await pause(2.5)
        step = .startTool
        DemoLog.write("pitch tool live")
        try await pause(14)
        step = .closeTool
        try await pause(2)
        actions.selectTab(.coach)
        try await pause(7)
        actions.selectTab(.progress)
        DemoLog.write("progress")
        try await pause(8)
    }

    private func pause(_ seconds: Double) async throws {
        try await Task.sleep(for: .seconds(seconds))
    }

    private func reset(_ actions: Actions) {
        actions.closeAnalysis()
        step = .idle
        analysisFinished = false
        actions.selectTab(.today)
    }

    private func removeEarlierTakes(_ context: ModelContext) {
        let since = since
        do {
            let analyses = try context.fetch(FetchDescriptor<AnalysisRecord>(predicate: #Predicate { $0.date > since }))
            let sessions = try context.fetch(FetchDescriptor<PitchSession>(predicate: #Predicate { $0.date > since }))
            analyses.forEach { context.delete($0) }
            sessions.forEach { context.delete($0) }
            try context.save()
            if analyses.count + sessions.count > 0 {
                DemoLog.write("removed records of earlier takes: \(analyses.count) analyses, \(sessions.count) pitch sessions")
            }
        } catch {
            DemoLog.write("could not remove earlier takes' records: \(DemoLog.describe(error))")
        }
    }

    private func endWithoutTake(_ reason: Setback) {
        recorder = nil
        #if os(macOS)
        NSApp.terminate(nil)
        #else
        if let actions { reset(actions) }
        setback = reason
        phase = .ready
        DemoLog.write("start card shown again")
        #endif
    }

    private static var recording: URL? {
        UserDefaults.standard.string(forKey: "demo_record").map { path in
            let url = path.hasPrefix("/") ? URL(filePath: path) : URL.documentsDirectory.appending(path: path)
            return url.deletingPathExtension().appendingPathExtension(DemoRecorder.fileExtension)
        }
    }

    private static func takeFile(for final: URL) -> URL {
        sibling(of: final, tag: "take")
    }

    private static func moveAside(_ final: URL) {
        guard FileManager.default.fileExists(atPath: final.path) else { return }
        let earlier = sibling(of: final, tag: "earlier")
        try? FileManager.default.moveItem(at: final, to: earlier)
        DemoLog.write("moved an earlier \(final.lastPathComponent) to \(earlier.lastPathComponent)")
    }

    private static func sibling(of url: URL, tag: String) -> URL {
        let stem = url.deletingPathExtension().lastPathComponent
        return url.deletingLastPathComponent()
            .appending(path: "\(stem)-\(tag)-\(Int(Date.now.timeIntervalSince1970)).\(url.pathExtension)")
    }

    #if os(iOS)
    private func observeLifecycle() {
        let events: [(Notification.Name, String)] = [
            (UIApplication.willResignActiveNotification, "will resign active"),
            (UIApplication.didEnterBackgroundNotification, "entered background"),
            (UIApplication.willEnterForegroundNotification, "will enter foreground"),
            (UIApplication.didBecomeActiveNotification, "became active"),
        ]
        observers = events.map { name, label in
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { self.lifecycle(name, label) }
            }
        }
    }

    private func lifecycle(_ name: Notification.Name, _ label: String) {
        DemoLog.write("app \(label) (\(phase))")
        if name == UIApplication.didEnterBackgroundNotification { interrupt("app left") }
    }

    private func interrupt(_ reason: String) {
        guard phase == .recording else { return }
        DemoLog.write("take interrupted: \(reason)")
        take?.cancel()
        take = nil
        let recorder = recorder
        let background = UIApplication.shared.beginBackgroundTask(withName: "Close review take")
        Task {
            _ = await recorder?.stop()
            UIApplication.shared.endBackgroundTask(background)
        }
        endWithoutTake(.leftApp)
    }
    #endif
}
#endif

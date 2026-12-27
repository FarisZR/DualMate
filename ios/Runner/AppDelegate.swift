import BackgroundTasks
import Flutter
import SwiftUI
import UIKit
import UserNotifications
import WidgetKit

@main
@objc class AppDelegate: FlutterAppDelegate {
    private let engine = FlutterEngine(name: "DualMate")
    private lazy var channel = FlutterMethodChannel(
        name: "com.fariszr.dualmate/campus", binaryMessenger: engine.binaryMessenger)
    private let refreshID = "com.fariszr.dualmate.refresh"
    private var pendingRefresh: BGAppRefreshTask?
    lazy var campus = CampusService { [weak self] method, args in
        guard let self else { throw CampusError(id: "unavailable") }
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            self.channel.invokeMethod(method, arguments: args) { result in
                if let error = result as? FlutterError {
                    continuation.resume(throwing: CampusError(id: error.code))
                } else {
                    continuation.resume()
                }
            }
        }
    }

    override func application(_ application: UIApplication,
                              didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: refreshID, using: .main) { [weak self] task in
            guard let self, let refresh = task as? BGAppRefreshTask else {
                task.setTaskCompleted(success: false)
                return
            }
            self.scheduleRefresh()
            self.pendingRefresh = refresh
            refresh.expirationHandler = { [weak self] in
                DispatchQueue.main.async { self?.finishRefresh(false) }
            }
            self.runRefreshIfReady()
        }
        engine.run()
        GeneratedPluginRegistrant.register(with: engine)
        UNUserNotificationCenter.current().delegate = self
        channel.setMethodCallHandler { [weak self] call, reply in
            guard let self, let json = call.arguments as? String else {
                reply(FlutterMethodNotImplemented)
                return
            }
            let data = Data(json.utf8)
            do {
                if call.method == "widgets" {
                    self.saveWidgets(data)
                } else {
                    try self.campus.receive(call.method, data)
                    if call.method == "settings" { self.runRefreshIfReady() }
                }
                reply(nil)
            } catch {
                self.campus.startupFailed = true
                reply(FlutterError(code: "invalidSnapshot", message: nil, details: nil))
            }
        }
        return super.application(application, didFinishLaunchingWithOptions: options)
    }

    private let writes = DispatchQueue(label: "com.fariszr.dualmate.widgets", qos: .utility)
    private func saveWidgets(_ data: Data) {
        writes.async {
            guard let file = WidgetData.file else { return }
            do {
                try data.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
                WidgetCenter.shared.reloadAllTimelines()
            } catch {
                // Preserve the last successful timeline if the group is inaccessible.
                NSLog("DualMate widget snapshot unavailable")
            }
        }
    }

    func scheduleRefresh() {
        let request = BGAppRefreshTaskRequest(identifier: refreshID)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 4 * 3600)
        try? BGTaskScheduler.shared.submit(request)
    }

    private func runRefreshIfReady() {
        guard pendingRefresh != nil, campus.settings != nil else { return }
        Task {
            do {
                try await campus.request("background", [:])
                finishRefresh(true)
            } catch { finishRefresh(false) }
        }
    }

    private func finishRefresh(_ success: Bool) {
        pendingRefresh?.setTaskCompleted(success: success)
        pendingRefresh = nil
    }
}

class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    private var app: AppDelegate? { UIApplication.shared.delegate as? AppDelegate }

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession,
               options connectionOptions: UIScene.ConnectionOptions) {
        guard let scene = scene as? UIWindowScene, let app else { return }
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: CampusView(campus: app.campus))
        self.window = window
        window.makeKeyAndVisible()
        if let url = connectionOptions.urlContexts.first?.url { app.campus.open(url) }
    }

    func scene(_ scene: UIScene, openURLContexts contexts: Set<UIOpenURLContext>) {
        if let url = contexts.first?.url { app?.campus.open(url) }
    }

    func sceneDidEnterBackground(_ scene: UIScene) { app?.scheduleRefresh() }
}

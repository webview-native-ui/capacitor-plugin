import XCTest
import Capacitor
import WebViewNativeUIEngine
import UIKit
import WebKit
@testable import NativeUIPlugin
@testable import NativeUICore

final class NativeUIPluginLifecycleTests: XCTestCase {
    @MainActor func testConfigureRelaysGlassCapturePolicyAndResetsOmittedOptionToDefault() async throws {
        let original = NativeUICoveredSnapshots.experimentalInPlaceFilteringEnabled
        defer { NativeUICoveredSnapshots.experimentalInPlaceFilteringEnabled = original }
        let bridge = LifecycleBridge()
        let plugin = NativeUIPlugin()
        plugin.bridge = bridge
        plugin.webView = bridge.webView
        plugin.load()
        for enabled: Bool? in [false, true, false, nil] {
            var options: JSObject = [:]
            if let enabled { options["experimentalInPlaceFilteringEnabled"] = enabled }
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                plugin.configure(CAPPluginCall(callbackId: "glass-policy", methodName: "configure", options: options,
                    success: { _, _ in continuation.resume() }, error: { _ in continuation.resume(throwing: NSError(domain: "GlassCaptureConfigurationTests", code: 1)) })!)
            }
            XCTAssertEqual(NativeUICoveredSnapshots.experimentalInPlaceFilteringEnabled, enabled ?? true)
        }
    }

    @MainActor func testOrientationNotificationsKeepProjectedControlsVisibleWithoutLayoutChanges() async throws {
        let fixture = try await project()
        let bounds = fixture.host.bounds
        for _ in 0..<3 {
            NotificationCenter.default.post(name: UIDevice.orientationDidChangeNotification, object: UIDevice.current)
            XCTAssertFalse(fixture.host.isHidden, "Sensor notifications must not blank native controls while waiting for Web refresh")
            XCTAssertEqual(fixture.host.bounds, bounds)
        }
        XCTAssertEqual(fixture.bridge.events.filter { $0 == "nativeUIRefresh" }.count, 3)
        withExtendedLifetime(fixture.plugin) {}
    }

    @MainActor func testOrientationStillRefreshesControlsAfterLayoutChanges() async throws {
        let fixture = try await project()
        fixture.bridge.viewController?.view.frame = CGRect(x: 0, y: 0, width: 844, height: 390)
        fixture.bridge.webView?.frame = CGRect(x: 0, y: 0, width: 844, height: 390)
        NotificationCenter.default.post(name: UIDevice.orientationDidChangeNotification, object: UIDevice.current)
        XCTAssertFalse(fixture.host.isHidden)
        XCTAssertTrue(fixture.bridge.events.contains("nativeUIRefresh"))
        try await update(fixture.plugin, width: 844, revision: 2)
        XCTAssertEqual(fixture.host.bounds.size, CGSize(width: 844, height: 390))
        XCTAssertFalse(fixture.host.isHidden)
    }

    @MainActor func testBackgroundPreservesControlsAndActiveRefreshReconcilesThem() async throws {
        let fixture = try await project()
        NotificationCenter.default.post(name: UIApplication.didEnterBackgroundNotification, object: nil)
        XCTAssertFalse(fixture.host.isHidden)
        let control = try XCTUnwrap(fixture.host.subviews.first)
        NotificationCenter.default.post(name: UIApplication.didBecomeActiveNotification, object: nil)
        XCTAssertTrue(fixture.bridge.events.contains("nativeUIRefresh"))
        XCTAssertFalse(fixture.host.isHidden)
        try await update(fixture.plugin, width: 390, revision: 2)
        XCTAssertTrue(fixture.host.subviews.first === control)
        XCTAssertFalse(fixture.host.isHidden)
    }

    @MainActor func testKeyboardHideDoesNotBlankProjectedControls() async throws {
        let fixture = try await project()
        NotificationCenter.default.post(name: UIResponder.keyboardWillHideNotification, object: nil)
        XCTAssertFalse(fixture.host.isHidden)
        XCTAssertTrue(fixture.bridge.events.contains("nativeUIRefresh"))
    }

    @MainActor func testOrientationPreservesCoveredControlsUntilRestore() async throws {
        let fixture = try await project()
        let window = LifecycleSnapshotWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.rootViewController = fixture.bridge.viewController
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        try await Task.sleep(nanoseconds: 150_000_000)
        let control = try XCTUnwrap(fixture.host.subviews.first)
        func snapshot(_ options: JSObject) async throws -> [String: Any] {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<[String: Any], Error>) in
                let call = CAPPluginCall(callbackId: "orientation-snapshot", methodName: "coveredSnapshot", options: options,
                    success: { result, _ in continuation.resume(returning: result?.data ?? [:]) },
                    error: { _ in continuation.resume(throwing: NSError(domain: "NativeUILifecycleTests", code: 1)) })!
                fixture.plugin.coveredSnapshot(call)
            }
        }
        let capture = try await snapshot(["action": "prepare", "revision": 1, "viewportWidth": 390.0, "ids": ["header-action"]])
        let token = try XCTUnwrap(capture["token"] as? String)
        let cover = try await snapshot(["action": "cover", "token": token])
        XCTAssertEqual(cover["shown"] as? Bool, true)
        XCTAssertTrue(control.isHidden)
        NotificationCenter.default.post(name: UIDevice.orientationDidChangeNotification, object: UIDevice.current)
        XCTAssertTrue(control.isHidden || fixture.host.isHidden, "A covered native control must not reappear above its Web overlay")
        NotificationCenter.default.post(name: UIApplication.didEnterBackgroundNotification, object: nil)
        NotificationCenter.default.post(name: UIApplication.didBecomeActiveNotification, object: nil)
        XCTAssertTrue(control.isHidden, "Background and foreground must preserve covered ownership")
        let part: JSObject = ["ids": ["header-action"], "x": 16.0, "y": 60.0, "width": 44.0, "height": 44.0]
        let restored = try await snapshot(["action": "restore", "token": token, "viewportWidth": 390.0, "parts": [part]])
        XCTAssertEqual(restored["shown"] as? Bool, true, "Orientation must preserve the capture used on return")
        _ = try await snapshot(["action": "restored", "token": token])
        _ = try await snapshot(["action": "release", "token": token])
        XCTAssertFalse(control.isHidden)
        withExtendedLifetime(fixture.plugin) {}
    }

    @MainActor func testSnapshotInteractionForwardsEnginePayloadToCapacitor() async throws {
        let fixture = try await project()
        let window = PreinteractionSnapshotWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.rootViewController = fixture.bridge.viewController
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        let policy = expectation(description: "Native capture policy reaches Capacitor listener")
        var events: [[String: Any]] = []
        let listener = CAPPluginCall(callbackId: "capture-listener", methodName: "addListener",
            options: ["eventName": "snapshotInteraction"], success: { result, _ in
                let event = result?.data ?? [:]
                events.append(event)
                if event["capturePolicy"] as? String == "preinteraction" { policy.fulfill() }
            }, error: { _ in XCTFail("Listener failed") })!
        // Real Capacitor registration initializes the listener table.
        fixture.plugin.eventListeners = [:]
        fixture.plugin.addListener(listener)
        XCTAssertTrue(fixture.plugin.hasListeners("snapshotInteraction"))
        defer { fixture.plugin.removeEventListener("snapshotInteraction", listener: listener) }
        let completed = expectation(description: "Selected pixels finish processing")
        var capture: [String: Any] = [:]
        let request = CAPPluginCall(callbackId: "capture-request", methodName: "coveredSnapshot", options: [
            "action": "prepare", "revision": 1, "viewportWidth": 390.0, "ids": ["header-action"],
            "captureID": "request-1", "captureOwner": "surface-1", "captureDelayMs": 60000.0
        ], success: { result, _ in capture = result?.data ?? [:]; completed.fulfill() },
           error: { _ in XCTFail("Capture failed"); completed.fulfill() })!
        fixture.plugin.coveredSnapshot(request)
        await fulfillment(of: [policy], timeout: 3)
        // Generate a public Engine notification; acquisition behavior is tested in Engine.
        let event = PreinteractionEvent(window: window)
        window.perform(#selector(UIWindow.sendEvent(_:)), with: event)
        XCTAssertEqual(events.last?["active"] as? Bool, true)
        XCTAssertNotNil(events.last?["captureState"] as? String)
        XCTAssertEqual(events.last?["captureID"] as? String, "request-1")
        XCTAssertEqual(events.last?["captureOwner"] as? String, "surface-1")
        XCTAssertNotNil(events.last?["mainThreadMs"] as? Double)
        await fulfillment(of: [completed], timeout: 5)
        let token = try XCTUnwrap(capture["token"] as? String)
        let released = expectation(description: "Release capture through Capacitor")
        fixture.plugin.coveredSnapshot(CAPPluginCall(callbackId: "release", methodName: "coveredSnapshot",
            options: ["action": "release", "token": token],
            success: { _, _ in released.fulfill() }, error: { _ in XCTFail("Release failed"); released.fulfill() })!)
        await fulfillment(of: [released], timeout: 3)
    }

    @MainActor func testRootWebViewContainsAccessibleControlsInItsOwnCoordinateSpace() async throws {
        let bridge = LifecycleBridge()
        let source = try XCTUnwrap(bridge.webView)
        let container = try XCTUnwrap(source.superview)
        bridge.viewController?.view = source
        container.addSubview(source)
        source.frame.origin = CGPoint(x: 12, y: 24)
        let fixture = try await project(bridge: bridge)
        let button = try XCTUnwrap(fixture.host.subviews.first)
        XCTAssertTrue(button.isDescendant(of: source))
        XCTAssertEqual(button.accessibilityIdentifier, "action")
        XCTAssertEqual(button.accessibilityLabel, "Share")
        XCTAssertEqual(button.convert(button.bounds, to: source).origin, CGPoint(x: 16, y: 60))
    }

    @MainActor private func project(bridge: LifecycleBridge = LifecycleBridge()) async throws -> (plugin: NativeUIPlugin, bridge: LifecycleBridge, host: NativeUIHost) {
        guard #available(iOS 26.0, *) else { throw XCTSkip("Requires native UI projection") }
        let plugin = NativeUIPlugin()
        plugin.bridge = bridge
        plugin.webView = bridge.webView
        plugin.load()
        try await update(plugin, width: 390, revision: 1)
        let host = try XCTUnwrap(bridge.viewController?.view.subviews.compactMap { $0 as? NativeUIHost }.first)
        XCTAssertFalse(host.isHidden)
        XCTAssertFalse(host.subviews.isEmpty, "Fixture must project a real native control")
        return (plugin, bridge, host)
    }

    @MainActor private func update(_ plugin: NativeUIPlugin, width: Double, revision: Int) async throws {
        let item: JSObject = ["id": "action", "x": 0.0, "y": 0.0, "width": 44.0, "height": 44.0,
            "label": "Share", "accessibilityLabel": "Share", "disabled": false, "selected": false,
            "fontSize": 17.0, "fontWeight": 400.0, "color": "rgb(0, 0, 0)"]
        let control: JSObject = ["id": "header-action", "kind": "ion-button", "x": 16.0, "y": 60.0,
            "width": 44.0, "height": 44.0, "items": [item], "dark": false, "rtl": false]
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            let call = CAPPluginCall(callbackId: "lifecycle-\(revision)", methodName: "update",
                options: ["revision": revision, "viewportWidth": width, "controls": [control]],
                success: { _, _ in continuation.resume() },
                error: { error in continuation.resume(throwing: NSError(domain: "NativeUILifecycleTests", code: 1,
                    userInfo: [NSLocalizedDescriptionKey: String(describing: error)])) })!
            plugin.update(call)
        }
    }
}

// Package tests have no application scene. This test exercises ownership across
// orientation notifications, independently of application-scene rendering.
private final class LifecycleSnapshotWindow: UIWindow {
    override func drawHierarchy(in rect: CGRect, afterScreenUpdates: Bool) -> Bool {
        UIColor.white.setFill()
        UIRectFill(rect)
        return true
    }
}

private final class LifecycleBridge: NSObject, CAPBridgeProtocol {
    let viewController: UIViewController?
    let webView: WKWebView?
    var events: [String] = []
    var config: InstanceConfiguration { fatalError("Configuration is not used by this fixture") }
    let notificationRouter = NotificationRouter()
    let isSimEnvironment = true
    let isDevEnvironment = true
    let userInterfaceStyle: UIUserInterfaceStyle = .light
    let autoRegisterPlugins = false
    var statusBarVisible = true
    var statusBarStyle: UIStatusBarStyle = .default
    var statusBarAnimation: UIStatusBarAnimation = .none

    override init() {
        let owner = UIViewController()
        owner.view.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
        let source = WKWebView(frame: owner.view.bounds)
        owner.view.addSubview(source)
        viewController = owner
        webView = source
        super.init()
    }

    func plugin(withName: String) -> CAPPlugin? { nil }
    func saveCall(_ call: CAPPluginCall) {}
    func savedCall(withID: String) -> CAPPluginCall? { nil }
    func releaseCall(_ call: CAPPluginCall) {}
    func releaseCall(withID: String) {}
    func evalWithPlugin(_ plugin: CAPPlugin, js: String) {}
    func eval(js: String) {}
    func triggerJSEvent(eventName: String, target: String) { events.append(eventName) }
    func triggerJSEvent(eventName: String, target: String, data: String) { events.append(eventName) }
    func triggerWindowJSEvent(eventName: String) { events.append(eventName) }
    func triggerWindowJSEvent(eventName: String, data: String) { events.append(eventName) }
    func triggerDocumentJSEvent(eventName: String) { events.append(eventName) }
    func triggerDocumentJSEvent(eventName: String, data: String) { events.append(eventName) }
    func localURL(fromWebURL webURL: URL?) -> URL? { webURL }
    func portablePath(fromLocalURL localURL: URL?) -> URL? { localURL }
    func setServerBasePath(_ path: String) {}
    func registerPluginType(_ pluginType: CAPPlugin.Type) {}
    func registerPluginInstance(_ pluginInstance: CAPPlugin) {}
    func registerCallInterceptor(_ name: String, handler: @escaping ([String: Any]) -> Void) {}
    func showAlertWith(title: String, message: String, buttonTitle: String) {}
}

private final class PreinteractionSnapshotWindow: UIWindow {
    override func drawHierarchy(in rect: CGRect, afterScreenUpdates: Bool) -> Bool {
        UIColor.white.setFill(); UIRectFill(rect)
        return true
    }
    override func sendEvent(_ event: UIEvent) {}
}
private final class PreinteractionTouch: UITouch {
    let target: UIWindow
    init(window: UIWindow) { target = window; super.init() }
    override var window: UIWindow? { target }
    override var phase: UITouch.Phase { .began }
}
private final class PreinteractionEvent: UIEvent {
    let contact: UITouch
    init(window: UIWindow) { contact = PreinteractionTouch(window: window); super.init() }
    override var type: UIEvent.EventType { .touches }
    override var allTouches: Set<UITouch>? { [contact] }
}

import Darwin
import Foundation
import UIKit
import WebKit

private let processStart = ProcessInfo.processInfo.systemUptime
private let runID = UUID().uuidString

@_silgen_name("StageBStart") private func stageBStart(_ mode: UnsafePointer<CChar>)
@_silgen_name("StageBRequest") private func stageBRequest(
    _ id: Int64,
    _ method: UnsafePointer<CChar>,
    _ uri: UnsafePointer<CChar>
)
@_silgen_name("StageBCancel") private func stageBCancel(_ id: Int64)
@_silgen_name("StageBLifecycle") private func stageBLifecycle(_ state: Int32)

private func probeLog(_ message: String) {
    print(message)
    fflush(stdout)
    NSLog("%@", message)
}

@_cdecl("StageBSwiftLog")
func stageBSwiftLog(_ pointer: UnsafePointer<CChar>) {
    let message = String(cString: pointer)
    probeLog(message)
}

@_cdecl("StageBSwiftReady")
func stageBSwiftReady(_ aot: Bool, _ entropy: Bool) {
    DispatchQueue.main.async {
        StageBSceneDelegate.current?.dartReady(aot: aot, entropy: entropy)
    }
}

@_cdecl("StageBSwiftResponse")
func stageBSwiftResponse(_ id: Int64, _ status: Int32, _ mimePointer: UnsafePointer<CChar>) {
    let mime = String(cString: mimePointer)
    DispatchQueue.main.async {
        StageBSceneDelegate.current?.schemeHandler?.receiveResponse(id: id, status: Int(status), mime: mime)
    }
}

@_cdecl("StageBSwiftChunk")
func stageBSwiftChunk(_ id: Int64, _ bytes: UnsafePointer<UInt8>, _ length: Int) {
    let data = Data(bytes: bytes, count: length)
    DispatchQueue.main.async {
        StageBSceneDelegate.current?.schemeHandler?.receiveChunk(id: id, data: data)
    }
}

@_cdecl("StageBSwiftFinish")
func stageBSwiftFinish(_ id: Int64) {
    DispatchQueue.main.async {
        StageBSceneDelegate.current?.schemeHandler?.receiveFinish(id: id)
    }
}

@_cdecl("StageBSwiftLocalhostPort")
func stageBSwiftLocalhostPort(_ port: Int32, _ generation: Int32) {
    DispatchQueue.main.async {
        StageBSceneDelegate.current?.loadLocalhost(port: Int(port), generation: Int(generation))
    }
}

private final class DartSchemeHandler: NSObject, WKURLSchemeHandler {
    private struct ActiveTask {
        let id: Int64
        let task: WKURLSchemeTask
        var responded = false
    }

    private var nextID: Int64 = 1
    private var active: [Int64: ActiveTask] = [:]
    private var idsByTask: [ObjectIdentifier: Int64] = [:]

    func webView(_ webView: WKWebView, start urlSchemeTask: WKURLSchemeTask) {
        guard let url = urlSchemeTask.request.url else { return }
        let id = nextID
        nextID += 1
        active[id] = ActiveTask(id: id, task: urlSchemeTask)
        idsByTask[ObjectIdentifier(urlSchemeTask)] = id
        let method = urlSchemeTask.request.httpMethod ?? "GET"
        probeLog("B2_SCHEME_START id=\(id) method=\(method) path=\(url.path)")
        method.withCString { methodPointer in
            url.absoluteString.withCString { uriPointer in
                stageBRequest(id, methodPointer, uriPointer)
            }
        }
    }

    func webView(_ webView: WKWebView, stop urlSchemeTask: WKURLSchemeTask) {
        let identifier = ObjectIdentifier(urlSchemeTask)
        guard let id = idsByTask.removeValue(forKey: identifier), let removed = active.removeValue(forKey: id) else {
            return
        }
        let appState = UIApplication.shared.applicationState
        probeLog(
            "B3_SCHEME_STOP id=\(id) path=\(removed.task.request.url?.path ?? "?") " +
                "didFinish=false appState=\(appState.rawValue)"
        )
        stageBCancel(id)
    }

    func receiveResponse(id: Int64, status: Int, mime: String) {
        guard var entry = active[id], let url = entry.task.request.url else { return }
        let response = HTTPURLResponse(
            url: url,
            statusCode: status,
            httpVersion: "HTTP/1.1",
            headerFields: ["Content-Type": mime, "Cache-Control": "no-cache"]
        )!
        entry.task.didReceive(response)
        entry.responded = true
        active[id] = entry
        probeLog("B2_SCHEME_RESPONSE id=\(id) status=\(status) mime=\(mime)")
    }

    func receiveChunk(id: Int64, data: Data) {
        guard let entry = active[id] else { return }
        entry.task.didReceive(data)
        probeLog("B2_SCHEME_CHUNK id=\(id) bytes=\(data.count) beforeDidFinish=true")
    }

    func receiveFinish(id: Int64) {
        guard let entry = active.removeValue(forKey: id) else { return }
        idsByTask.removeValue(forKey: ObjectIdentifier(entry.task))
        entry.task.didFinish()
        probeLog("B2_SCHEME_FINISH id=\(id)")
    }
}

@main
private final class AppDelegate: UIResponder, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        probeLog("B4_PROCESS_START run=\(runID) monotonic=\(processStart)")
        probeLog("B4_DID_FINISH run=\(runID) deltaMs=\(Int((ProcessInfo.processInfo.systemUptime - processStart) * 1000))")
        return true
    }

    func application(
        _ application: UIApplication,
        configurationForConnecting connectingSceneSession: UISceneSession,
        options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: "Default Configuration", sessionRole: connectingSceneSession.role)
        configuration.delegateClass = StageBSceneDelegate.self
        return configuration
    }
}

private final class StageBSceneDelegate: UIResponder, UIWindowSceneDelegate, WKScriptMessageHandler {
    static weak var current: StageBSceneDelegate?

    var window: UIWindow?
    fileprivate var schemeHandler: DartSchemeHandler?
    private var webView: WKWebView?
    private var mode = "scheme"
    private var dartIsReady = false
    private var namedConnections = Set<Int>()
    private var initialPageRendered = false
    private var lifecycleGeneration = 0

    func scene(
        _ scene: UIScene,
        willConnectTo session: UISceneSession,
        options connectionOptions: UIScene.ConnectionOptions
    ) {
        guard let windowScene = scene as? UIWindowScene else { return }
        Self.current = self
        mode = CommandLine.arguments.dropFirst().first == "localhost" ? "localhost" : "scheme"

        let configuration = WKWebViewConfiguration()
        configuration.userContentController.add(self, name: "stageB")
        if mode == "scheme" {
            let handler = DartSchemeHandler()
            schemeHandler = handler
            configuration.setURLSchemeHandler(handler, forURLScheme: "tauriel")
        }
        let webView = WKWebView(frame: .zero, configuration: configuration)
        self.webView = webView
        let controller = UIViewController()
        controller.view = webView
        let window = UIWindow(windowScene: windowScene)
        window.rootViewController = controller
        window.makeKeyAndVisible()
        self.window = window

        probeLog("B_HOST_READY run=\(runID) mode=\(mode) main=\(Thread.isMainThread)")
        mode.withCString(stageBStart)
    }

    func dartReady(aot: Bool, entropy: Bool) {
        dartIsReady = true
        let delta = Int((ProcessInfo.processInfo.systemUptime - processStart) * 1000)
        probeLog("B4_DART_READY run=\(runID) deltaMs=\(delta) aot=\(aot) entropy=\(entropy)")
        if mode == "scheme" {
            webView?.load(URLRequest(url: URL(string: "tauriel://localhost/")!))
        }
    }

    func loadLocalhost(port: Int, generation: Int) {
        lifecycleGeneration = generation
        let url = URL(string: "http://127.0.0.1:\(port)/")!
        probeLog("B3_LOCALHOST_LOAD port=\(port) generation=\(generation)")
        webView?.load(URLRequest(url: url))
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let event = message.body as? String else { return }
        probeLog("B_JS_EVENT mode=\(mode) event=\(event) generation=\(lifecycleGeneration)")
        if event == "page-rendered" {
            let delta = Int((ProcessInfo.processInfo.systemUptime - processStart) * 1000)
            probeLog("B4_PAGE_RENDERED run=\(runID) deltaMs=\(delta) mode=\(mode) generation=\(lifecycleGeneration)")
            if !initialPageRendered {
                initialPageRendered = true
                probeLog("B2_PAGE_RENDER VALIDATED mode=\(mode)")
            }
        }
        if event.hasPrefix("named-event-"), let connection = Int(event.dropFirst("named-event-".count)) {
            namedConnections.insert(connection)
            probeLog("B2_NAMED_EVENT VALIDATED connection=\(connection) mode=\(mode)")
            if mode == "scheme" && namedConnections.contains(1) && namedConnections.contains(2) {
                probeLog("B2_VERDICT VALIDATED page=true sse=true namedEvent=true reconnect=true")
            }
            if mode == "localhost" && lifecycleGeneration >= 2 {
                probeLog("B3_LOCALHOST_RECONNECT VALIDATED generation=\(lifecycleGeneration)")
            }
        }
    }

    func sceneWillResignActive(_ scene: UIScene) {
        probeLog("B3_LIFECYCLE willResignActive run=\(runID) mode=\(mode)")
        stageBLifecycle(1)
    }

    func sceneDidEnterBackground(_ scene: UIScene) {
        probeLog("B3_LIFECYCLE didEnterBackground run=\(runID) mode=\(mode)")
    }

    func sceneWillEnterForeground(_ scene: UIScene) {
        probeLog("B3_LIFECYCLE willEnterForeground run=\(runID) mode=\(mode)")
        stageBLifecycle(2)
    }

    func sceneDidBecomeActive(_ scene: UIScene) {
        probeLog("B3_LIFECYCLE didBecomeActive run=\(runID) mode=\(mode) dartReady=\(dartIsReady)")
    }
}

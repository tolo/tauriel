import Darwin
import UIKit
import WebKit

@_silgen_name("A2A4Start")
private func startDart(
    _ commandMethod: UnsafePointer<CChar>,
    _ commandUri: UnsafePointer<CChar>,
    _ eventsUri: UnsafePointer<CChar>,
    _ cookieHeader: UnsafePointer<CChar>,
    _ csrfHeader: UnsafePointer<CChar>
)

@_silgen_name("A2A4CancelSse") private func cancelDartSse()

@_cdecl("A2A4SwiftReport")
func receiveDartReport(_ pointer: UnsafePointer<CChar>) {
    let message = String(cString: pointer)
    DispatchQueue.main.async {
        (UIApplication.shared.delegate as? AppDelegate)?.handleDartReport(message)
    }
}

@main
private final class AppDelegate: UIResponder, UIApplicationDelegate, WKScriptMessageHandler {
    var window: UIWindow?
    private var webView: WKWebView?
    private var directValidated = false
    private var commandResponseMarshalled = false
    private var sseChunkMarshalled = false
    private var sseCancelled = false
    private var cancelRequested = false
    private var pageLoaded = false
    private var sseConnected = false
    private var namedEvent = false
    private var completed = false

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        let controller = UIViewController()
        controller.view.backgroundColor = .white
        let window = UIWindow(frame: UIScreen.main.bounds)
        window.rootViewController = controller
        window.makeKeyAndVisible()
        self.window = window
        print("A2_SWIFT_HOST thread0=\(Thread.isMainThread)")
        let commandMethod = "POST"
        let commandUri = "tauriel://localhost/command/probe"
        let eventsUri = "tauriel://localhost/events"
        let csrfHeader = "stage-a-direct-csrf-token"
        let cookieHeader = "__csrf=stage-a-direct-csrf-token.ec30f117acd4bf0d5f8733ae42ea31db9932a83b8faae6a11d9b79a6628ffb91"
        print("A2_SWIFT_REQUEST method=\(commandMethod) command=\(commandUri) events=\(eventsUri) headers=cookie,csrf")
        fflush(stdout)
        commandMethod.withCString { method in
            commandUri.withCString { command in
                eventsUri.withCString { events in
                    cookieHeader.withCString { cookie in
                        csrfHeader.withCString { csrf in
                            startDart(method, command, events, cookie, csrf)
                        }
                    }
                }
            }
        }
        return true
    }

    func handleDartReport(_ message: String) {
        print("A2A4_DART_REPORT \(message)")
        fflush(stdout)
        if message.hasPrefix("A2_COMMAND_RESPONSE "),
           message.contains("status=200"),
           message.contains("A2 command ok") {
            commandResponseMarshalled = true
            print("A2_HOST_COMMAND_RESPONSE VALIDATED status=200 body=true")
            fflush(stdout)
        }
        if message.hasPrefix("A2_SSE_CHUNK base64="),
           let encoded = message.split(separator: "=", maxSplits: 1).last,
           let data = Data(base64Encoded: String(encoded)),
           let frame = String(data: data, encoding: .utf8),
           frame.contains("event: probe-event"),
           frame.contains("\"source\":\"command\"") {
            sseChunkMarshalled = true
            print("A2_HOST_SSE_CHUNK VALIDATED namedEvent=true")
            if !cancelRequested {
                cancelRequested = true
                print("A2_HOST_CANCEL_REQUEST sent=true")
                fflush(stdout)
                cancelDartSse()
            }
        }
        if message == "A2_SSE_CANCELLED hostRequested=true" {
            sseCancelled = true
            print("A2_HOST_SSE_CANCELLED VALIDATED")
            fflush(stdout)
        }
        if message.hasPrefix("A2_DIRECT VALIDATED") {
            directValidated = true
        }
        if message.hasPrefix("A4_PORT "), let port = Int(message.split(separator: " ")[1]) {
            loadLocalhost(port: port)
        }
        completeIfReady()
    }

    private func loadLocalhost(port: Int) {
        let configuration = WKWebViewConfiguration()
        configuration.userContentController.add(self, name: "a4")
        let webView = WKWebView(frame: window!.bounds, configuration: configuration)
        window?.rootViewController?.view = webView
        self.webView = webView
        let url = URL(string: "http://127.0.0.1:\(port)/")!
        print("A4_LOAD \(url.absoluteString)")
        fflush(stdout)
        webView.load(URLRequest(url: url))
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let event = message.body as? String else { return }
        print("A4_JS_EVENT \(event)")
        fflush(stdout)
        if event == "page-loaded" { pageLoaded = true }
        if event.hasPrefix("sse-connected-") { sseConnected = true }
        if event == "named-event-command" { namedEvent = true }
        completeIfReady()
    }

    private func completeIfReady() {
        if !completed && directValidated && commandResponseMarshalled && sseChunkMarshalled &&
            sseCancelled && pageLoaded && sseConnected && namedEvent {
            completed = true
            print("A2_VERDICT VALIDATED offMain=true hostRequest=true hostResponse=true hostCancel=true command=true namedSse=true pinApi=true")
            print("A4_VERDICT VALIDATED localhost=true page=true namedSse=true")
            fflush(stdout)
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { exit(0) }
        }
    }
}

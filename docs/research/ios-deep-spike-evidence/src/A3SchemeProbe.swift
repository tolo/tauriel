import Darwin
import UIKit
import WebKit

private final class ProbeState {
    private let lock = NSLock()
    private var progressive = false
    private var namedFirst = false
    private var cancelled = false
    private var reconnected = false

    func mark(_ event: String) {
        lock.lock()
        switch event {
        case "progressive": progressive = true
        case "named-first": namedFirst = true
        case "cancelled": cancelled = true
        case "reconnected": reconnected = true
        default: break
        }
        let complete = progressive && namedFirst && cancelled && reconnected
        lock.unlock()

        if complete {
            print("A3_VERDICT VALIDATED progressive=true namedEvent=true stop=true reconnect=true")
            fflush(stdout)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { exit(0) }
        }
    }
}

private final class SchemeHandler: NSObject, WKURLSchemeHandler {
    private struct ActiveTask {
        let task: WKURLSchemeTask
        var workItems: [DispatchWorkItem]
        var didFinish: Bool
    }

    private let state: ProbeState
    private let lock = NSLock()
    private var active: [ObjectIdentifier: ActiveTask] = [:]
    private var eventConnections = 0

    init(state: ProbeState) {
        self.state = state
    }

    func webView(_ webView: WKWebView, start urlSchemeTask: WKURLSchemeTask) {
        guard let url = urlSchemeTask.request.url else { return }
        let path = url.path.isEmpty ? "/" : url.path
        switch path {
        case "/", "/index.html":
            respond(urlSchemeTask, mime: "text/html", data: Data(page.utf8))
        case "/assets/htmax.min.js":
            guard let asset = Bundle.main.url(forResource: "htmax.min", withExtension: "js"),
                  let data = try? Data(contentsOf: asset) else {
                fail(urlSchemeTask, message: "missing vendored htmax")
                return
            }
            respond(urlSchemeTask, mime: "text/javascript", data: data)
        case "/events":
            startEventStream(urlSchemeTask)
        case "/cancel-stream":
            startCancellationStream(urlSchemeTask)
        default:
            fail(urlSchemeTask, message: "not found")
        }
    }

    func webView(_ webView: WKWebView, stop urlSchemeTask: WKURLSchemeTask) {
        let id = ObjectIdentifier(urlSchemeTask)
        lock.lock()
        let removed = active.removeValue(forKey: id)
        lock.unlock()
        removed?.workItems.forEach { $0.cancel() }
        print("A3_STOP_OBSERVED path=\(urlSchemeTask.request.url?.path ?? "?") didFinish=\(removed?.didFinish ?? false)")
        fflush(stdout)
        if urlSchemeTask.request.url?.path == "/cancel-stream" {
            state.mark("cancelled")
        }
    }

    private func startEventStream(_ task: WKURLSchemeTask) {
        lock.lock()
        eventConnections += 1
        let connection = eventConnections
        lock.unlock()

        sendResponse(task, mime: "text/event-stream")
        let firstChunk = DispatchWorkItem { [weak self, weak task] in
            guard let self, let task, self.isActive(task) else { return }
            task.didReceive(Data(": connected\n\n".utf8))
            print("A3_HANDLER_CHUNK connection=\(connection) beforeDidFinish=true")
            fflush(stdout)
        }
        let eventChunk = DispatchWorkItem { [weak self, weak task] in
            guard let self, let task, self.isActive(task) else { return }
            let phase = connection == 1 ? "first" : "reconnect"
            task.didReceive(Data("event: spike-event\ndata: {\"phase\":\"\(phase)\"}\n\n".utf8))
            print("A3_NAMED_CHUNK_SENT connection=\(connection) phase=\(phase)")
            fflush(stdout)
        }
        let forceEnd = DispatchWorkItem { [weak self, weak task] in
            guard let self, let task, connection == 1, self.isActive(task) else { return }
            task.didFinish()
            self.remove(task)
            print("A3_FORCED_STREAM_END connection=1")
            fflush(stdout)
        }
        register(task, workItems: [firstChunk, eventChunk, forceEnd])
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.15, execute: firstChunk)
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.35, execute: eventChunk)
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.65, execute: forceEnd)
    }

    private func startCancellationStream(_ task: WKURLSchemeTask) {
        sendResponse(task, mime: "text/event-stream")
        let chunk = DispatchWorkItem { [weak self, weak task] in
            guard let self, let task, self.isActive(task) else { return }
            task.didReceive(Data(": cancellation-byte\n\n".utf8))
            print("A3_CANCEL_CHUNK_SENT beforeDidFinish=true")
            fflush(stdout)
        }
        register(task, workItems: [chunk])
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.1, execute: chunk)
    }

    private func respond(_ task: WKURLSchemeTask, mime: String, data: Data) {
        sendResponse(task, mime: mime)
        task.didReceive(data)
        task.didFinish()
    }

    private func sendResponse(_ task: WKURLSchemeTask, mime: String) {
        let response = HTTPURLResponse(
            url: task.request.url!,
            statusCode: 200,
            httpVersion: "HTTP/1.1",
            headerFields: ["Content-Type": "\(mime); charset=utf-8", "Cache-Control": "no-cache"]
        )!
        task.didReceive(response)
    }

    private func fail(_ task: WKURLSchemeTask, message: String) {
        task.didFailWithError(NSError(domain: "TaurielSpike", code: 404, userInfo: [NSLocalizedDescriptionKey: message]))
    }

    private func register(_ task: WKURLSchemeTask, workItems: [DispatchWorkItem]) {
        lock.lock()
        active[ObjectIdentifier(task)] = ActiveTask(task: task, workItems: workItems, didFinish: false)
        lock.unlock()
    }

    private func isActive(_ task: WKURLSchemeTask) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return active[ObjectIdentifier(task)] != nil
    }

    private func remove(_ task: WKURLSchemeTask) {
        lock.lock()
        active.removeValue(forKey: ObjectIdentifier(task))
        lock.unlock()
    }

    private var page: String {
        """
        <!doctype html>
        <html>
          <head><meta charset="utf-8"><script src="/assets/htmax.min.js"></script></head>
          <body hx-ext="sse" hx-sse:connect="/events">
            <div id="status">waiting</div>
            <script>
              const post = value => webkit.messageHandlers.probe.postMessage(value);
              document.addEventListener('spike-event', event => {
                const data = JSON.parse(event.detail.data);
                post('named-' + data.phase);
              });
              document.addEventListener('htmx:after:sse:connection', event => post('htmx-connection-' + event.detail.connection.attempt));
              document.addEventListener('htmx:sse:error', event => post('htmx-error'));
              (async () => {
                const controller = new AbortController();
                const response = await fetch('tauriel://localhost/cancel-stream', {signal: controller.signal});
                const reader = response.body.getReader();
                const first = await reader.read();
                if (!first.done && first.value.length > 0) post('progressive');
                controller.abort();
              })().catch(error => post('cancel-fetch-' + error.name));
            </script>
          </body>
        </html>
        """
    }
}

@main
private final class AppDelegate: UIResponder, UIApplicationDelegate, WKScriptMessageHandler {
    var window: UIWindow?
    private let state = ProbeState()
    private var schemeHandler: SchemeHandler?

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        let configuration = WKWebViewConfiguration()
        let handler = SchemeHandler(state: state)
        schemeHandler = handler
        configuration.setURLSchemeHandler(handler, forURLScheme: "tauriel")
        configuration.userContentController.add(self, name: "probe")

        let webView = WKWebView(frame: .zero, configuration: configuration)
        let controller = UIViewController()
        controller.view = webView
        let window = UIWindow(frame: UIScreen.main.bounds)
        window.rootViewController = controller
        window.makeKeyAndVisible()
        self.window = window
        print("A3_MAIN_THREAD ownedBySwift=\(Thread.isMainThread)")
        fflush(stdout)
        webView.load(URLRequest(url: URL(string: "tauriel://localhost/index.html")!))
        return true
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let event = message.body as? String else { return }
        print("A3_JS_EVENT \(event)")
        fflush(stdout)
        switch event {
        case "progressive": state.mark("progressive")
        case "named-first": state.mark("named-first")
        case "named-reconnect": state.mark("reconnected")
        default: break
        }
    }
}

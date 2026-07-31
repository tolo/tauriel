import Cocoa
import Darwin
import WebKit

final class Probe: NSObject, WKScriptMessageHandler {
  var webView: WKWebView?

  func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
    let result = String(describing: message.body)
    print(result)
    exit(result == "COOKIE_OK" ? EXIT_SUCCESS : EXIT_FAILURE)
  }
}

let app = NSApplication.shared
let probe = Probe()
let configuration = WKWebViewConfiguration()
configuration.websiteDataStore = .nonPersistent()
configuration.userContentController.add(probe, name: "probe")
let webView = WKWebView(frame: NSRect(x: 0, y: 0, width: 320, height: 240), configuration: configuration)
probe.webView = webView
webView.load(URLRequest(url: URL(string: "http://127.0.0.1:8876/")!))
DispatchQueue.main.asyncAfter(deadline: .now() + 10) {
  print("TIMEOUT")
  exit(EXIT_FAILURE)
}
app.run()

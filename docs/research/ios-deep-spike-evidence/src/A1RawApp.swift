import Darwin
import UIKit

@_silgen_name("A1RawRun") private func runDart() -> UnsafeMutablePointer<CChar>?
@_silgen_name("A1RawFree") private func freeDartResult(_ value: UnsafeMutablePointer<CChar>)

@main
private final class AppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?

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
        print("A1_RAW_SWIFT_HOST thread0=\(Thread.isMainThread)")
        fflush(stdout)
        DispatchQueue(label: "dev.tauriel.spike.raw-dart").async {
            guard let pointer = runDart() else { exit(2) }
            let result = String(cString: pointer)
            freeDartResult(pointer)
            print("A1_RAW_RESULT \(result)")
            print(result.contains("ERROR") ? "A1_RAW_VERDICT REFUTED" : "A1_RAW_VERDICT VALIDATED")
            fflush(stdout)
            exit(result.contains("ERROR") ? 3 : 0)
        }
        return true
    }
}

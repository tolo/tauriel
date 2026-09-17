import Darwin
import UIKit

@_silgen_name("A1EngineRun") private func runDart() -> UnsafeMutablePointer<CChar>?
@_silgen_name("A1Free") private func freeDartResult(_ value: UnsafeMutablePointer<CChar>)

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

        print("A1_SWIFT_HOST thread0=\(Thread.isMainThread)")
        fflush(stdout)
        DispatchQueue(label: "dev.tauriel.spike.dart").async {
            guard let pointer = runDart() else {
                print("A1_ENGINE_VERDICT REFUTED result=null")
                fflush(stdout)
                exit(2)
            }
            let result = String(cString: pointer)
            freeDartResult(pointer)
            print("A1_ENGINE_RESULT \(result)")
            if result.contains("ERROR") {
                print("A1_ENGINE_VERDICT REFUTED")
                fflush(stdout)
                exit(3)
            }
            print("A1_ENGINE_VERDICT VALIDATED")
            fflush(stdout)
            exit(0)
        }
        return true
    }
}

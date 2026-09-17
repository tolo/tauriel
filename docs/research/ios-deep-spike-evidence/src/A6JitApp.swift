import Darwin
import UIKit

@_silgen_name("A6JitRun") private func runJit(_ path: UnsafePointer<CChar>) -> UnsafeMutablePointer<CChar>?
@_silgen_name("A6JitFree") private func freeJitResult(_ value: UnsafeMutablePointer<CChar>)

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
        print("A6_SWIFT_HOST thread0=\(Thread.isMainThread)")
        fflush(stdout)
        DispatchQueue(label: "dev.tauriel.spike.jit").async {
            let path = Bundle.main.path(forResource: "program1.kernel", ofType: "dill")!
            let pointer = path.withCString { runJit($0) }
            guard let pointer else { exit(2) }
            let result = String(cString: pointer)
            freeJitResult(pointer)
            print("A6_JIT_RESULT \(result)")
            print(result.contains("error=") ? "A6_JIT_VERDICT REFUTED" : "A6_JIT_VERDICT VALIDATED")
            fflush(stdout)
            exit(result.contains("error=") ? 3 : 0)
        }
        return true
    }
}

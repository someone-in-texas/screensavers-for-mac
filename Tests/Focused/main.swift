import AppKit
import Foundation

// Establish AppKit before any renderer or window uses it, including on older
// macOS runners. Keep suite progress visible if a native framework traps.
setbuf(stdout, nil)
let testApplication = NSApplication.shared
testApplication.setActivationPolicy(.accessory)
testApplication.finishLaunching()

var checks = 0
var failures = 0
func expect(_ value: @autoclosure () -> Bool, _ name: String, file: String = #file, line: Int = #line) {
    checks += 1
    if !value() { failures += 1; print("FAIL \(file):\(line): \(name)") }
}
func near(_ a: Double, _ b: Double, _ name: String, tolerance: Double = 0.00001) { expect(abs(a - b) < tolerance, name) }

if CommandLine.arguments.contains("--soak") {
    runResourceSoakTests(cycles: 60)
    exit(failures == 0 ? 0 : 1)
}
print("Running 1.0 renderer, shuffle and vector surface tests")
runVersionOneTests()
print("Running settings recovery tests")
runSettingsRecoveryTests()
runFieldRecoveryTests()
print("Running Options UI tests")
runConfigurationTests()
if CommandLine.arguments.contains("--broken-lookup") {
    expect(ConfigurationTestLookup.find(NSButton.self, in: NSView(), id: "intentionally-missing") != nil, "fixture saver: missing intentionally-missing control")
}
print("\(checks) checks, \(failures) failures (focused; offline).")
exit(failures == 0 ? 0 : 1)

import AppKit

if CommandLine.arguments.contains("--access-status") {
    print(AXIsProcessTrusted() ? "access granted":"access unavailable")
    exit(0)
}
if CommandLine.arguments.contains("--test") {tests(); exit(0)}
let app = NSApplication.shared
let delegate = Wing()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()

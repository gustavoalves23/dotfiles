import AppKit
import CoreGraphics
import Foundation
import IOKit
import IOKit.usb

// MARK: - Hardware & Path Constants

private let xg27VendorID: UInt32 = 1715   // 0x06B3 (AUS)
private let xg27ModelID: UInt32 = 43590   // 0xAA46 (XG27UCMG)
private let kvmUsbVendorID = 2821         // 0x0B05 (AsusTek Computer Inc.)
private let kvmUsbProductID = 7633        // 0x1DD1 (ROG Gaming Display Aura Device)
private let macUsbCDdcInput = 26          // 0x1A = USB-C (Mac); 15 = DisplayPort; 17 = HDMI

private let dotfilesDirPath = "/Users/gmiyazaki/Documents/dotfiles/aerospace"
private let dotfilesConfigPath = "\(dotfilesDirPath)/aerospace.toml"
private let activeSymlinkPath = "/Users/gmiyazaki/.config/aerospace/aerospace.toml"
private let supportDirPath = "/Users/gmiyazaki/Library/Application Support/aerospace-kvm"
private let kvmAwayConfigPath = "\(supportDirPath)/aerospace-kvm-away.toml"
private let aerospaceBinPath = "/opt/homebrew/bin/aerospace"
private let aerospaceBundleID = "bobko.aerospace"
private let betterDisplayBinPath = "/opt/homebrew/bin/betterdisplaycli"
private let betterDisplayBundleID = "pro.betterdisplay.BetterDisplay"

// MARK: - Data Types

enum Mode: String {
    case normal
    case kvmAway = "kvm-away"
}

enum DdcInputResult: Equatable {
    case input(Int)
    case unavailable

    var description: String {
        switch self {
        case .input(let val): return "\(val)"
        case .unavailable: return "unavailable"
        }
    }
}

struct HardwareSnapshot {
    let allActiveIDs: [CGDirectDisplayID]
    let builtinID: CGDirectDisplayID?
    let xg27ID: CGDirectDisplayID?
    let hasOtherExternal: Bool
    let builtinAsleep: Bool
    let hasKvmUsb: Bool

    var canSwitchMainDisplay: Bool {
        xg27ID != nil && builtinID != nil && !hasOtherExternal
    }
}

struct StateKey: Equatable {
    let mode: Mode
    let hasXG27: Bool
    let hasBuiltin: Bool
}

// MARK: - Logging

private let logDateFormatter: ISO8601DateFormatter = {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    formatter.timeZone = .current
    return formatter
}()

private func log(_ message: String) {
    let ts = logDateFormatter.string(from: Date())
    print("[\(ts)] \(message)")
    fflush(stdout)
}

// MARK: - Subprocess Helper

private func runProcess(_ executablePath: String, args: [String], timeout: TimeInterval = 5.0) -> (status: Int32, stdout: String, stderr: String)? {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: executablePath)
    process.arguments = args
    process.standardInput = FileHandle.nullDevice

    let stdoutPipe = Pipe()
    let stderrPipe = Pipe()
    process.standardOutput = stdoutPipe
    process.standardError = stderrPipe

    let sem = DispatchSemaphore(value: 0)
    process.terminationHandler = { _ in sem.signal() }

    do {
        try process.run()
    } catch {
        log("Failed to launch \(executablePath) \(args.joined(separator: " ")): \(error)")
        return nil
    }

    var stdoutData = Data()
    var stderrData = Data()
    let readGroup = DispatchGroup()

    readGroup.enter()
    DispatchQueue.global(qos: .utility).async {
        stdoutData = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
        readGroup.leave()
    }

    readGroup.enter()
    DispatchQueue.global(qos: .utility).async {
        stderrData = stderrPipe.fileHandleForReading.readDataToEndOfFile()
        readGroup.leave()
    }

    if sem.wait(timeout: .now() + timeout) == .timedOut {
        log("Timed out running \(executablePath) \(args.joined(separator: " "))")
        process.terminate()
        return nil
    }

    readGroup.wait()
    let stdoutStr = String(data: stdoutData, encoding: .utf8) ?? ""
    let stderrStr = String(data: stderrData, encoding: .utf8) ?? ""
    return (process.terminationStatus, stdoutStr, stderrStr)
}

// MARK: - Hardware Queries

private func checkKvmUsbPresent() -> Bool {
    guard let matching = IOServiceMatching("IOUSBHostDevice") as NSMutableDictionary? else {
        return false
    }
    matching["idVendor"] = kvmUsbVendorID
    matching["idProduct"] = kvmUsbProductID

    var iter: io_iterator_t = 0
    let kr = IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iter)
    guard kr == KERN_SUCCESS else {
        return false
    }
    defer { IOObjectRelease(iter) }

    var found = false
    while true {
        let service = IOIteratorNext(iter)
        if service == 0 { break }
        found = true
        IOObjectRelease(service)
    }
    return found
}

private func querySnapshot() -> HardwareSnapshot {
    var ids = [CGDirectDisplayID](repeating: 0, count: 16)
    var count: UInt32 = 0
    CGGetOnlineDisplayList(16, &ids, &count)

    var allActiveIDs: [CGDirectDisplayID] = []
    var builtinID: CGDirectDisplayID?
    var xg27ID: CGDirectDisplayID?
    var hasOtherExternal = false

    for i in 0..<Int(count) {
        let id = ids[i]
        guard CGDisplayIsActive(id) != 0, CGDisplayIsInMirrorSet(id) == 0 else {
            continue
        }
        allActiveIDs.append(id)

        if CGDisplayIsBuiltin(id) != 0 {
            if builtinID == nil { builtinID = id }
        } else if CGDisplayVendorNumber(id) == xg27VendorID && CGDisplayModelNumber(id) == xg27ModelID {
            if xg27ID == nil { xg27ID = id }
        } else {
            hasOtherExternal = true
        }
    }

    let builtinAsleep = builtinID.map { CGDisplayIsAsleep($0) != 0 } ?? false
    let hasKvmUsb = checkKvmUsbPresent()

    return HardwareSnapshot(
        allActiveIDs: allActiveIDs,
        builtinID: builtinID,
        xg27ID: xg27ID,
        hasOtherExternal: hasOtherExternal,
        builtinAsleep: builtinAsleep,
        hasKvmUsb: hasKvmUsb
    )
}

private func isBetterDisplayRunning() -> Bool {
    !NSRunningApplication.runningApplications(withBundleIdentifier: betterDisplayBundleID).isEmpty
}

private func queryDdcInputSelect() -> DdcInputResult {
    let args = [
        "get",
        "--vendor=\(xg27VendorID)",
        "--model=\(xg27ModelID)",
        "--ddc",
        "--vcp=inputSelect"
    ]
    guard let res = runProcess(betterDisplayBinPath, args: args, timeout: 2.5), res.status == 0 else {
        return .unavailable
    }
    let trimmed = res.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
    guard let value = Int(trimmed), (1...254).contains(value) else {
        return .unavailable
    }
    return .input(value)
}

// MARK: - Config Generation & Symlink Management

private func buildKvmAwayConfig(from source: String) -> String {
    let lines = source.components(separatedBy: "\n")
    var inForceAssignment = false
    var result: [String] = []
    result.reserveCapacity(lines.count)

    for rawLine in lines {
        let hadCR = rawLine.hasSuffix("\r")
        let line = hadCR ? String(rawLine.dropLast()) : rawLine
        let trimmed = line.trimmingCharacters(in: .whitespaces)

        if trimmed.hasPrefix("[") {
            inForceAssignment = (trimmed == "[workspace-to-monitor-force-assignment]")
            result.append(rawLine)
            continue
        }

        if inForceAssignment, let rewritten = rewriteForceAssignmentLine(line) {
            result.append(hadCR ? "\(rewritten)\r" : rewritten)
        } else {
            result.append(rawLine)
        }
    }

    return result.joined(separator: "\n")
}

private func rewriteForceAssignmentLine(_ line: String) -> String? {
    // Only match single-digit workspaces 1-9 (leaving 10 and comments untouched).
    guard let firstNonSpace = line.firstIndex(where: { $0 != " " && $0 != "\t" }) else {
        return nil
    }
    let ch = line[firstNonSpace]
    guard ch >= "1" && ch <= "9" else {
        return nil
    }
    let afterDigit = line.index(after: firstNonSpace)
    let rest = line[afterDigit...].drop(while: { $0 == " " || $0 == "\t" })
    guard rest.first == "=" else {
        return nil
    }
    let indent = String(line[..<firstNonSpace])
    return "\(indent)\(ch) = ['^(?!.*(built-in|XG27UCMG)).*$', 'built-in', 'main']"
}

@discardableResult
private func writeKvmAwayConfigIfChanged() throws -> Bool {
    let source = try String(contentsOfFile: dotfilesConfigPath, encoding: .utf8)
    let generated = buildKvmAwayConfig(from: source)
    guard let newData = generated.data(using: .utf8) else {
        return false
    }

    let fm = FileManager.default
    try fm.createDirectory(atPath: supportDirPath, withIntermediateDirectories: true)

    if let existingData = fm.contents(atPath: kvmAwayConfigPath), existingData == newData {
        return false
    }

    try newData.write(to: URL(fileURLWithPath: kvmAwayConfigPath), options: .atomic)
    return true
}

// Use raw POSIX readlink/symlink/rename so the daemon never touches or stats ~/Documents.
private func currentSymlinkTarget() -> String? {
    var buf = [CChar](repeating: 0, count: Int(PATH_MAX) + 1)
    let len = Darwin.readlink(activeSymlinkPath, &buf, buf.count - 1)
    guard len >= 0 else {
        return nil
    }
    buf[len] = 0
    return String(cString: buf)
}

private func ensureSymlink(target: String) throws -> Bool {
    if currentSymlinkTarget() == target {
        return false
    }

    let fm = FileManager.default
    let parentDir = (activeSymlinkPath as NSString).deletingLastPathComponent
    try fm.createDirectory(atPath: parentDir, withIntermediateDirectories: true)

    let tmpPath = "\(activeSymlinkPath).tmp.\(getpid())"
    Darwin.unlink(tmpPath)
    if Darwin.symlink(target, tmpPath) != 0 {
        throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno))
    }

    if Darwin.rename(tmpPath, activeSymlinkPath) != 0 {
        let code = errno
        Darwin.unlink(tmpPath)
        throw NSError(domain: NSPOSIXErrorDomain, code: Int(code))
    }
    return true
}

// MARK: - CoreGraphics Main Display Control

@discardableResult
private func setMainDisplay(targetID: CGDirectDisplayID, allActiveIDs: [CGDirectDisplayID]) -> Bool {
    if CGDisplayIsMain(targetID) != 0 {
        return false
    }

    let targetBounds = CGDisplayBounds(targetID)
    let dx = -Int32(targetBounds.origin.x.rounded())
    let dy = -Int32(targetBounds.origin.y.rounded())
    if dx == 0 && dy == 0 {
        return false
    }

    var config: CGDisplayConfigRef?
    let beginErr = CGBeginDisplayConfiguration(&config)
    guard beginErr == .success, let cfg = config else {
        log("CGBeginDisplayConfiguration failed: \(beginErr.rawValue)")
        return false
    }

    for id in allActiveIDs {
        let b = CGDisplayBounds(id)
        let nx = Int32(b.origin.x.rounded()) + dx
        let ny = Int32(b.origin.y.rounded()) + dy
        let cfgErr = CGConfigureDisplayOrigin(cfg, id, nx, ny)
        if cfgErr != .success {
            log("CGConfigureDisplayOrigin failed for display \(id): \(cfgErr.rawValue)")
            CGCancelDisplayConfiguration(cfg)
            return false
        }
    }

    let completeErr = CGCompleteDisplayConfiguration(cfg, .forSession)
    if completeErr != .success {
        log("CGCompleteDisplayConfiguration failed: \(completeErr.rawValue)")
        return false
    }

    log("Main display switched to \(targetID)")
    return true
}

// MARK: - AeroSpace CLI Control

private func isAeroSpaceRunning() -> Bool {
    !NSRunningApplication.runningApplications(withBundleIdentifier: aerospaceBundleID).isEmpty
}

@discardableResult
private func runAeroSpace(_ args: [String], timeout: TimeInterval = 5.0) -> (status: Int32, stdout: String)? {
    guard let res = runProcess(aerospaceBinPath, args: args, timeout: timeout) else {
        return nil
    }
    return (res.status, res.stdout)
}

private func reloadAeroSpace(mode: Mode, snapshot: HardwareSnapshot) -> Bool {
    guard isAeroSpaceRunning() else {
        log("AeroSpace is not running; skipping reload")
        return false
    }

    let prevFocused = runAeroSpace(["list-workspaces", "--focused"])?
        .stdout
        .components(separatedBy: .newlines)
        .map { $0.trimmingCharacters(in: .whitespaces) }
        .first(where: { !$0.isEmpty }) ?? ""

    guard let reloadRes = runAeroSpace(["reload-config"]), reloadRes.status == 0 else {
        log("aerospace reload-config failed")
        return false
    }

    let primaryWorkspaces: Set<String> = ["1", "2", "3", "4", "5", "6", "7", "8", "9"]
    let allManagedWorkspaces: Set<String> = primaryWorkspaces.union(["10"])

    if mode == .normal && snapshot.canSwitchMainDisplay {
        // Ensure workspace 10 is actually visible on Built-in rather than a stub workspace.
        let wsList = runAeroSpace([
            "list-workspaces", "--monitor", "all",
            "--format", "%{workspace}|%{monitor-name}|%{workspace-is-visible}"
        ])?.stdout ?? ""

        let ws10VisibleOnBuiltin = wsList.components(separatedBy: .newlines).contains { line in
            let parts = line.split(separator: "|", omittingEmptySubsequences: false)
            guard parts.count == 3 else { return false }
            let name = parts[0].trimmingCharacters(in: .whitespaces)
            let monitor = parts[1].lowercased()
            let visible = parts[2].trimmingCharacters(in: .whitespaces)
            return name == "10" && monitor.contains("built-in") && visible == "true"
        }

        if !ws10VisibleOnBuiltin {
            runAeroSpace(["workspace", "10"])
            let restoreTarget = primaryWorkspaces.contains(prevFocused) ? prevFocused : "1"
            runAeroSpace(["workspace", restoreTarget])
        }
    } else if mode == .kvmAway {
        if allManagedWorkspaces.contains(prevFocused) {
            runAeroSpace(["workspace", prevFocused])
        }
    }

    log("Reloaded AeroSpace in \(mode.rawValue) mode (prevFocused=\(prevFocused))")
    return true
}

// MARK: - Watcher Controller

final class KvmWatcherController {
    static let shared = KvmWatcherController()

    private let workerQueue = DispatchQueue(label: "com.gmiyazaki.aerospace-kvm.worker", qos: .utility)

    private var pendingWorkItem: DispatchWorkItem?
    private var lastAppliedState: StateKey?
    private var lastAwayConfigData: Data?
    private var screensAsleep = false
    private var workerBusy = false
    private var pendingReasonAfterWorker: String?

    private var pollTimer: DispatchSourceTimer?
    private var notificationPort: IONotificationPortRef?
    private var attachedIterator: io_iterator_t = 0
    private var terminatedIterator: io_iterator_t = 0
    private var supportDirFD: Int32 = -1
    private var supportDirSource: DispatchSourceFileSystemObject?

    private init() {}

    func start() {
        setupUSBNotifications()
        setupDisplayReconfigCallback()
        setupWorkspaceNotifications()
        setupSupportDirWatcher()
        setupPollTimer()

        scheduleReconcile(reason: "startup-fast", delay: 0.5)
        DispatchQueue.main.asyncAfter(deadline: .now() + 4.0) { [weak self] in
            self?.scheduleReconcile(reason: "startup-late", delay: 0.1)
        }
    }

    func scheduleReconcile(reason: String, delay: TimeInterval? = nil) {
        let effectiveDelay: TimeInterval
        if let delay = delay {
            effectiveDelay = delay
        } else {
            let snap = querySnapshot()
            // Wait longer before entering kvmAway to avoid bouncing while USB2 enumerates on plug-in/wake.
            if snap.canSwitchMainDisplay && !snap.hasKvmUsb {
                effectiveDelay = 1.6
            } else {
                effectiveDelay = 0.5
            }
        }

        pendingWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            self?.pendingWorkItem = nil
            self?.reconcile(reason: reason)
        }
        pendingWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + effectiveDelay, execute: item)
    }

    private func reconcile(reason: String) {
        let snap = querySnapshot()

        if snap.builtinAsleep || screensAsleep {
            log("Skipping reconcile (\(reason)): built-in display or screens asleep")
            return
        }

        if !snap.canSwitchMainDisplay {
            applyMode(.normal, snapshot: snap, reason: reason, ddcDesc: "n/a")
            return
        }

        if workerBusy {
            pendingReasonAfterWorker = reason
            return
        }

        let bdRunning = isBetterDisplayRunning()
        let currentlyNormal = (lastAppliedState?.mode == .normal)
        let usbPresent = snap.hasKvmUsb
        workerBusy = true

        workerQueue.async { [weak self] in
            var ddcResult: DdcInputResult = bdRunning ? queryDdcInputSelect() : .unavailable
            if case .input(let val) = ddcResult, val != macUsbCDdcInput, currentlyNormal, usbPresent {
                // Confirm non-Mac DDC reading once to guard against transient single-packet I2C glitches.
                Thread.sleep(forTimeInterval: 0.35)
                ddcResult = queryDdcInputSelect()
            }

            DispatchQueue.main.async {
                guard let self = self else { return }
                self.workerBusy = false

                let freshSnap = querySnapshot()
                if freshSnap.builtinAsleep || self.screensAsleep {
                    log("Skipping reconcile (\(reason)): built-in display or screens asleep")
                } else if !freshSnap.canSwitchMainDisplay {
                    self.applyMode(.normal, snapshot: freshSnap, reason: reason, ddcDesc: "n/a")
                } else {
                    let desired: Mode
                    switch ddcResult {
                    case .input(let val):
                        desired = (val == macUsbCDdcInput) ? .normal : .kvmAway
                    case .unavailable:
                        if !bdRunning || !freshSnap.hasKvmUsb {
                            desired = freshSnap.hasKvmUsb ? .normal : .kvmAway
                        } else {
                            desired = self.lastAppliedState?.mode ?? .normal
                            if reason != "ddc-retry" {
                                self.scheduleReconcile(reason: "ddc-retry", delay: 1.5)
                            }
                        }
                    }
                    self.applyMode(desired, snapshot: freshSnap, reason: reason, ddcDesc: ddcResult.description)
                }

                if let nextReason = self.pendingReasonAfterWorker {
                    self.pendingReasonAfterWorker = nil
                    self.scheduleReconcile(reason: nextReason, delay: 0.2)
                }
            }
        }
    }

    private func applyMode(_ desired: Mode, snapshot snap: HardwareSnapshot, reason: String, ddcDesc: String) {
        var symlinkChanged = false
        var awayConfigChanged = false

        do {
            switch desired {
            case .kvmAway:
                guard let awayData = FileManager.default.contents(atPath: kvmAwayConfigPath) else {
                    log("Missing \(kvmAwayConfigPath); run aerospace-kvm-watcher --sync-config first")
                    return
                }
                awayConfigChanged = (lastAwayConfigData != nil && lastAwayConfigData != awayData)
                lastAwayConfigData = awayData
                symlinkChanged = try ensureSymlink(target: kvmAwayConfigPath)
                if snap.canSwitchMainDisplay, let builtinID = snap.builtinID {
                    setMainDisplay(targetID: builtinID, allActiveIDs: snap.allActiveIDs)
                }
            case .normal:
                symlinkChanged = try ensureSymlink(target: dotfilesConfigPath)
                if snap.canSwitchMainDisplay, let xg27ID = snap.xg27ID {
                    setMainDisplay(targetID: xg27ID, allActiveIDs: snap.allActiveIDs)
                }
            }
        } catch {
            log("Error updating config/symlink during reconcile (\(reason)): \(error)")
            return
        }

        let currentKey = StateKey(
            mode: desired,
            hasXG27: snap.xg27ID != nil,
            hasBuiltin: snap.builtinID != nil
        )

        let needsReload = symlinkChanged
            || (desired == .kvmAway && awayConfigChanged)
            || (lastAppliedState != currentKey)

        if needsReload {
            log("Reconciling (\(reason)): mode=\(desired.rawValue) ddc=\(ddcDesc) xg27=\(snap.xg27ID != nil) builtin=\(snap.builtinID != nil) otherExt=\(snap.hasOtherExternal) kvmUsb=\(snap.hasKvmUsb)")
            if reloadAeroSpace(mode: desired, snapshot: snap) {
                lastAppliedState = currentKey
            }
        }
    }

    private func setupPollTimer() {
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now() + 3.5, repeating: 3.5, leeway: .seconds(1))
        timer.setEventHandler { [weak self] in
            guard let self = self else { return }
            guard !self.screensAsleep, !self.workerBusy, self.pendingWorkItem == nil else { return }
            let snap = querySnapshot()
            guard snap.canSwitchMainDisplay, !snap.builtinAsleep else { return }
            self.reconcile(reason: "poll")
        }
        timer.resume()
        pollTimer = timer
    }

    private func setupUSBNotifications() {
        guard let port = IONotificationPortCreate(kIOMainPortDefault) else {
            log("Failed to create IONotificationPort")
            return
        }
        notificationPort = port

        let runLoopSource = IONotificationPortGetRunLoopSource(port).takeUnretainedValue()
        CFRunLoopAddSource(CFRunLoopGetMain(), runLoopSource, .defaultMode)

        let usbCallback: IOServiceMatchingCallback = { _, iterator in
            while true {
                let service = IOIteratorNext(iterator)
                if service == 0 { break }
                IOObjectRelease(service)
            }
            DispatchQueue.main.async {
                KvmWatcherController.shared.scheduleReconcile(reason: "usb-event")
            }
        }

        if let attachMatch = IOServiceMatching("IOUSBHostDevice") as NSMutableDictionary? {
            attachMatch["idVendor"] = kvmUsbVendorID
            attachMatch["idProduct"] = kvmUsbProductID
            let kr = IOServiceAddMatchingNotification(
                port,
                kIOFirstMatchNotification,
                attachMatch,
                usbCallback,
                nil,
                &attachedIterator
            )
            if kr == KERN_SUCCESS {
                while case let s = IOIteratorNext(attachedIterator), s != 0 {
                    IOObjectRelease(s)
                }
            } else {
                log("IOServiceAddMatchingNotification (attach) failed: \(kr)")
            }
        }

        if let detachMatch = IOServiceMatching("IOUSBHostDevice") as NSMutableDictionary? {
            detachMatch["idVendor"] = kvmUsbVendorID
            detachMatch["idProduct"] = kvmUsbProductID
            let kr = IOServiceAddMatchingNotification(
                port,
                kIOTerminatedNotification,
                detachMatch,
                usbCallback,
                nil,
                &terminatedIterator
            )
            if kr == KERN_SUCCESS {
                while case let s = IOIteratorNext(terminatedIterator), s != 0 {
                    IOObjectRelease(s)
                }
            } else {
                log("IOServiceAddMatchingNotification (detach) failed: \(kr)")
            }
        }
    }

    private func setupDisplayReconfigCallback() {
        let callback: CGDisplayReconfigurationCallBack = { _, flags, _ in
            if flags.contains(.beginConfigurationFlag) {
                return
            }
            DispatchQueue.main.async {
                KvmWatcherController.shared.scheduleReconcile(reason: "display-reconfig")
            }
        }
        let err = CGDisplayRegisterReconfigurationCallback(callback, nil)
        if err != .success {
            log("CGDisplayRegisterReconfigurationCallback failed: \(err.rawValue)")
        }
    }

    private func setupWorkspaceNotifications() {
        let nc = NSWorkspace.shared.notificationCenter
        nc.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
            self?.screensAsleep = true
        }
        nc.addObserver(forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main) { [weak self] _ in
            self?.screensAsleep = true
            log("Screens went to sleep")
        }
        nc.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.screensAsleep = false
            self?.scheduleReconcile(reason: "system-wake", delay: 1.8)
        }
        nc.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.screensAsleep = false
            self?.scheduleReconcile(reason: "screens-wake", delay: 1.8)
        }
    }

    private func setupSupportDirWatcher() {
        try? FileManager.default.createDirectory(atPath: supportDirPath, withIntermediateDirectories: true)
        supportDirFD = open(supportDirPath, O_EVTONLY)
        guard supportDirFD >= 0 else {
            log("Could not watch \(supportDirPath) for changes")
            return
        }

        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: supportDirFD,
            eventMask: [.write, .rename],
            queue: .main
        )
        source.setEventHandler { [weak self] in
            guard let self = self else { return }
            if currentSymlinkTarget() == kvmAwayConfigPath {
                self.scheduleReconcile(reason: "away-config-synced", delay: 0.4)
            }
        }
        source.setCancelHandler { [weak self] in
            if let fd = self?.supportDirFD, fd >= 0 {
                close(fd)
                self?.supportDirFD = -1
            }
        }
        source.resume()
        supportDirSource = source
    }
}

// MARK: - CLI Entrypoint

private func printStatus() {
    let snap = querySnapshot()
    let ddcResult: DdcInputResult = (snap.xg27ID != nil && isBetterDisplayRunning()) ? queryDdcInputSelect() : .unavailable
    let desiredMode: Mode
    if !snap.canSwitchMainDisplay {
        desiredMode = .normal
    } else {
        switch ddcResult {
        case .input(let val):
            desiredMode = (val == macUsbCDdcInput) ? .normal : .kvmAway
        case .unavailable:
            desiredMode = snap.hasKvmUsb ? .normal : .kvmAway
        }
    }
    let symlinkTarget = currentSymlinkTarget() ?? "(missing or not a symlink)"
    print("hasBuiltin=\(snap.builtinID != nil)")
    print("hasXG27=\(snap.xg27ID != nil)")
    print("hasOtherExternal=\(snap.hasOtherExternal)")
    print("hasKvmUsb=\(snap.hasKvmUsb)")
    print("ddcInputSelect=\(ddcResult.description)")
    print("builtinAsleep=\(snap.builtinAsleep)")
    print("desiredMode=\(desiredMode.rawValue)")
    print("symlinkTarget=\(symlinkTarget)")
}

private func printAwayConfig() -> Int32 {
    do {
        let source = try String(contentsOfFile: dotfilesConfigPath, encoding: .utf8)
        print(buildKvmAwayConfig(from: source), terminator: "")
        return 0
    } catch {
        fputs("Failed to read \(dotfilesConfigPath): \(error)\n", stderr)
        return 1
    }
}

private func syncConfig() -> Int32 {
    do {
        _ = try writeKvmAwayConfigIfChanged()
        return 0
    } catch {
        fputs("Failed to sync \(kvmAwayConfigPath): \(error)\n", stderr)
        return 1
    }
}

let args = CommandLine.arguments
if args.contains("--status") {
    printStatus()
    exit(0)
}
if args.contains("--print-away-config") {
    exit(printAwayConfig())
}
if args.contains("--sync-config") {
    exit(syncConfig())
}

let app = NSApplication.shared
app.setActivationPolicy(.prohibited)
log("aerospace-kvm-watcher starting")
KvmWatcherController.shared.start()
app.run()

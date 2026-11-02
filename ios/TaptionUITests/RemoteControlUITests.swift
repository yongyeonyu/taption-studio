import XCTest

/// Manually-run physical-device harness (RVD928V250): the Mac writes one JSON
/// command file into this runner's `Library/Caches` with `devicectl`, the test
/// executes it against the app and writes the result next to it. Never part
/// of an automatic suite; it idles until a `quit` op or its time budget ends.
final class RemoteControlUITests: XCTestCase {
    private var app = XCUIApplication()
    private let cacheURL = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]

    func testRemoteControlSession() throws {
        continueAfterFailure = true
        executionTimeAllowance = 4 * 3600
        Self.disableQuiescenceWaits()
        let commandURL = cacheURL.appendingPathComponent("rc_cmd.json")
        let resultURL = cacheURL.appendingPathComponent("rc_out.json")
        try? FileManager.default.removeItem(at: commandURL)
        write(["id": 0, "status": "ready"], to: resultURL)

        var lastID = 0
        let deadline = Date().addingTimeInterval(4 * 3600)
        while Date() < deadline {
            guard let data = try? Data(contentsOf: commandURL),
                  let command = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let id = command["id"] as? Int, id != lastID else {
                Thread.sleep(forTimeInterval: 0.25)
                continue
            }
            lastID = id
            var results: [[String: Any]] = []
            var quit = false
            for op in command["ops"] as? [[String: Any]] ?? [] {
                let started = Date()
                var result: [String: Any]
                if op["op"] as? String == "quit" {
                    quit = true
                    result = ["ok": true]
                } else {
                    result = perform(op)
                }
                result["op"] = op["op"] ?? ""
                result["ms"] = Int(Date().timeIntervalSince(started) * 1000)
                results.append(result)
                if result["ok"] as? Bool == false, op["stopOnFail"] as? Bool ?? true { break }
            }
            write(["id": id, "status": "done", "results": results], to: resultURL)
            if quit { return }
        }
    }

    // MARK: - Ops

    /// The editor never reports animation-idle, so every XCUI event otherwise
    /// waits out the ~60 s quiescence timeout. This harness drives the app
    /// interactively and reads state itself, so it skips those waits.
    private static func disableQuiescenceWaits() {
        guard let processClass = NSClassFromString("XCUIApplicationProcess") else { return }
        var count: UInt32 = 0
        guard let methods = class_copyMethodList(processClass, &count) else { return }
        defer { free(methods) }
        let noop: @convention(block) (AnyObject) -> Void = { _ in }
        for index in 0..<Int(count) {
            let method = methods[index]
            let name = NSStringFromSelector(method_getName(method))
            guard name.hasPrefix("waitForQuiescence") else { continue }
            method_setImplementation(method, imp_implementationWithBlock(noop))
        }
    }

    // MARK: - Ops

    private func perform(_ op: [String: Any]) -> [String: Any] {
        switch op["op"] as? String ?? "" {
        case "launch":
            app = (op["bundle"] as? String).map { XCUIApplication(bundleIdentifier: $0) }
                ?? XCUIApplication()
            for (key, value) in op["env"] as? [String: String] ?? [:] {
                app.launchEnvironment[key] = value
            }
            app.launchArguments += op["args"] as? [String] ?? []
            if op["terminate"] as? Bool ?? true { app.terminate() }
            app.launch()
            return ["ok": true]
        case "activate":
            if let bundle = op["bundle"] as? String {
                app = XCUIApplication(bundleIdentifier: bundle)
            }
            app.activate()
            return ["ok": true]
        case "orientation":
            let orientations: [String: UIDeviceOrientation] = [
                "portrait": .portrait, "portraitUpsideDown": .portraitUpsideDown,
                "landscapeLeft": .landscapeLeft, "landscapeRight": .landscapeRight
            ]
            guard let orientation = orientations[op["value"] as? String ?? ""] else {
                return ["ok": false, "error": "invalid orientation"]
            }
            XCUIDevice.shared.orientation = orientation
            return ["ok": true]
        case "tap", "doubleTap", "longPress", "twoFingerTap":
            return touch(op)
        case "drag":
            let from = point(op["from"])
            let to = point(op["to"])
            from.press(
                forDuration: op["hold"] as? Double ?? 0.05,
                thenDragTo: to,
                withVelocity: XCUIGestureVelocity(CGFloat(op["velocity"] as? Double ?? 600)),
                thenHoldForDuration: op["endHold"] as? Double ?? 0.05
            )
            return ["ok": true]
        case "swipe":
            guard let element = resolve(op) else { return ["ok": false, "error": "not found"] }
            switch op["dir"] as? String ?? "up" {
            case "down": element.swipeDown()
            case "left": element.swipeLeft()
            case "right": element.swipeRight()
            default: element.swipeUp()
            }
            return ["ok": true]
        case "type":
            let text = op["text"] as? String ?? ""
            if let element = resolve(op), op["id"] != nil || op["label"] != nil {
                element.typeText(text)
            } else {
                app.typeText(text)
            }
            return ["ok": true]
        case "hardwareKey":
            let key = op["key"] as? String ?? ""
            let keys: [String: XCUIKeyboardKey] = [
                "f2": .F2, "f3": .F3, "return": .return, "enter": .enter,
                "lineFeed": XCUIKeyboardKey(rawValue: "\n"),
                "escape": .escape, "tab": .tab, "space": .space,
                "left": .leftArrow, "right": .rightArrow,
                "up": .upArrow, "down": .downArrow, "delete": .delete
            ]
            guard let value = keys[key] else {
                return ["ok": false, "error": "unsupported hardware key"]
            }
            var modifiers: XCUIElement.KeyModifierFlags = []
            for modifier in op["modifiers"] as? [String] ?? [] {
                switch modifier {
                case "shift": modifiers.insert(.shift)
                case "command": modifiers.insert(.command)
                case "control": modifiers.insert(.control)
                case "option": modifiers.insert(.option)
                default: return ["ok": false, "error": "unsupported key modifier"]
                }
            }
            app.typeKey(value, modifierFlags: modifiers)
            // A receipt proves synthesis only. Verify the app's received HID
            // code: simulator runtimes can map function/Return constants differently.
            return ["ok": true, "inputAPI": "typeKey:modifierFlags:",
                    "requestedKey": key, "rawValue": value.rawValue]
        case "key":
            let key = op["key"] as? String ?? ""
            let map: [String: String] = [
                "delete": XCUIKeyboardKey.delete.rawValue,
                "return": XCUIKeyboardKey.return.rawValue,
                "escape": XCUIKeyboardKey.escape.rawValue,
                "tab": XCUIKeyboardKey.tab.rawValue,
                "space": XCUIKeyboardKey.space.rawValue,
                "left": XCUIKeyboardKey.leftArrow.rawValue,
                "right": XCUIKeyboardKey.rightArrow.rawValue,
                "up": XCUIKeyboardKey.upArrow.rawValue,
                "down": XCUIKeyboardKey.downArrow.rawValue
            ]
            let count = op["count"] as? Int ?? 1
            let text = String(repeating: map[key] ?? key, count: count)
            app.typeText(text)
            return ["ok": true]
        case "wait":
            if let _ = op["id"] ?? op["label"] {
                let element = query(op)
                let timeout = op["timeout"] as? Double ?? 10
                let gone = op["gone"] as? Bool ?? false
                let ok = gone ? element.waitForNonExistence(timeout: timeout) : element.waitForExistence(timeout: timeout)
                return ["ok": ok]
            }
            Thread.sleep(forTimeInterval: op["sec"] as? Double ?? 1)
            return ["ok": true]
        case "get":
            let element = query(op)
            guard element.exists else { return ["ok": false, "exists": false] }
            return ["ok": true, "exists": true, "label": element.label,
                    "value": "\(element.value ?? "")", "frame": frameString(element.frame),
                    "enabled": element.isEnabled, "hittable": element.isHittable]
        case "tree":
            return tree(op)
        case "shot":
            let screenshot = XCUIScreen.main.screenshot()
            let image = screenshot.image
            let scale = op["scale"] as? Double ?? 0.5
            let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
            let renderer = UIGraphicsImageRenderer(size: size, format: {
                let format = UIGraphicsImageRendererFormat()
                format.scale = 1
                return format
            }())
            let jpeg = renderer.jpegData(withCompressionQuality: 0.6) { _ in
                image.draw(in: CGRect(origin: .zero, size: size))
            }
            let name = op["name"] as? String ?? "rc_shot.jpg"
            try? jpeg.write(to: cacheURL.appendingPathComponent(name))
            return ["ok": true, "file": name]
        case "springboardTap":
            let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
            springboard.suppressCoreTutorialForUITests()
            let button = springboard.buttons[op["label"] as? String ?? ""].firstMatch
            guard button.waitForExistence(timeout: op["timeout"] as? Double ?? 3) else {
                return ["ok": false, "error": "not found"]
            }
            button.tap()
            return ["ok": true]
        default:
            return ["ok": false, "error": "unknown op"]
        }
    }

    private func touch(_ op: [String: Any]) -> [String: Any] {
        let target: XCUICoordinate
        if op["x"] != nil {
            target = point(op)
        } else {
            guard let element = resolve(op) else { return ["ok": false, "error": "not found"] }
            if op["center"] as? Bool ?? true {
                let dx = op["dx"] as? Double ?? 0.5
                let dy = op["dy"] as? Double ?? 0.5
                target = element.coordinate(withNormalizedOffset: CGVector(dx: dx, dy: dy))
            } else {
                element.tap()
                return ["ok": true]
            }
        }
        switch op["op"] as? String {
        case "doubleTap": target.doubleTap()
        case "longPress": target.press(forDuration: op["duration"] as? Double ?? 0.8)
        default: target.tap()
        }
        return ["ok": true]
    }

    /// Absolute point in app coordinates: `{"x":…, "y":…}`.
    private func point(_ value: Any?) -> XCUICoordinate {
        let dict = value as? [String: Any] ?? [:]
        let origin = app.coordinate(withNormalizedOffset: .zero)
        return origin.withOffset(CGVector(dx: dict["x"] as? Double ?? 0, dy: dict["y"] as? Double ?? 0))
    }

    private func query(_ op: [String: Any]) -> XCUIElement {
        let scope = (op["scope"] as? String) == "springboard"
            ? XCUIApplication(bundleIdentifier: "com.apple.springboard")
            : app
        let index = op["index"] as? Int ?? 0
        if let id = op["id"] as? String {
            return scope.descendants(matching: .any).matching(identifier: id).element(boundBy: index)
        }
        if let label = op["label"] as? String {
            let predicate = (op["contains"] as? Bool ?? false)
                ? NSPredicate(format: "label CONTAINS %@", label)
                : NSPredicate(format: "label == %@", label)
            return scope.descendants(matching: .any).matching(predicate).element(boundBy: index)
        }
        return scope
    }

    private func resolve(_ op: [String: Any]) -> XCUIElement? {
        let element = query(op)
        return element.waitForExistence(timeout: op["timeout"] as? Double ?? 5) ? element : nil
    }

    private func tree(_ op: [String: Any]) -> [String: Any] {
        guard let snapshot = try? app.snapshot() else { return ["ok": false, "error": "snapshot"] }
        let filter = (op["filter"] as? String)?.lowercased()
        let limit = op["limit"] as? Int ?? 600
        let onScreen = app.frame
        var lines: [String] = []
        func walk(_ node: XCUIElementSnapshot) {
            guard lines.count < limit else { return }
            let id = node.identifier
            let label = node.label
            let value = "\(node.value ?? "")"
            if !id.isEmpty || !label.isEmpty {
                let line = "\(node.elementType.rawValue)|\(id)|\(label.prefix(80))|\(value.prefix(160))|\(frameString(node.frame))"
                let visible = node.frame.intersects(onScreen)
                if (op["all"] as? Bool ?? false || visible),
                   filter == nil || line.lowercased().contains(filter!) {
                    lines.append(line)
                }
            }
            node.children.forEach(walk)
        }
        walk(snapshot)
        let name = op["name"] as? String ?? "rc_tree.txt"
        try? lines.joined(separator: "\n").write(
            to: cacheURL.appendingPathComponent(name),
            atomically: true,
            encoding: .utf8
        )
        return ["ok": true, "count": lines.count, "file": name]
    }

    private func frameString(_ frame: CGRect) -> String {
        String(format: "%.0f,%.0f,%.0f,%.0f", frame.minX, frame.minY, frame.width, frame.height)
    }

    private func write(_ object: [String: Any], to url: URL) {
        guard let data = try? JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted]) else { return }
        try? data.write(to: url, options: .atomic)
    }
}

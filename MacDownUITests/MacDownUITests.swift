import Network
import XCTest

/// UI acceptance smoke tests for MacDown 3000.
///
/// This is intentionally a small, deterministic core that exercises the
/// app launch path, the editor, and the preview pane through XCUITest.
/// It complements (not replaces) the unit test suite.
final class MacDownUITests: XCTestCase {

    var app: XCUIApplication!

    // Disables state restoration to get consistent initial state.
    private let defaultArguments = ["-ApplePersistenceIgnoreState", "YES",
                                    "-editorStartInPreviewMode", "NO",
                                    "-MPDisableUpdater", "YES"]

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = defaultArguments
        app.launch()
    }

    override func tearDownWithError() throws {
        app.terminate()
        app = nil
    }

    // MARK: - Helper Methods

    /// Waits for the editor in the frontmost window.
    private func waitForEditor(timeout: TimeInterval = 5) -> XCUIElement? {
        let editor = app.textViews["editor-text-view"]
        guard editor.waitForExistence(timeout: timeout) else {
            return nil
        }
        return editor
    }

    private func relaunch(adding arguments: [String]) {
        app.terminate()
        app.launchArguments = defaultArguments + arguments
        app.launch()
    }

    private func makeTemporaryDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory,
                                               withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        return directory
    }

    @discardableResult
    private func openDocument(at url: URL) -> XCUIElement {
        app.typeKey("o", modifierFlags: .command)
        let panel = app.windows["open-panel"]
        XCTAssertTrue(panel.waitForExistence(timeout: 10))
        panel.typeKey("g", modifierFlags: [.command, .shift])
        let goTo = panel.sheets["GoToWindow"]
        let path = goTo.textFields["PathTextField"]
        XCTAssertTrue(path.waitForExistence(timeout: 10))
        path.typeText(url.path + "\n")
        XCTAssertTrue(goTo.waitForNonExistence(timeout: 10))
        let open = panel.buttons["OKButton"]
        wait(for: [expectation(for: NSPredicate(format: "isEnabled == true"),
                               evaluatedWith: open)], timeout: 10)
        open.click()
        let window = app.windows[url.lastPathComponent]
        XCTAssertTrue(window.waitForExistence(timeout: 10))
        return window
    }

    /// Replaces the file with a new inode that already carries `date`, so the
    /// file watcher never sees a newer modification date.
    private func replaceFile(_ file: URL, with content: String, dated date: Date) throws {
        let temporary = file.appendingPathExtension("tmp")
        try content.write(to: temporary, atomically: false, encoding: .utf8)
        try FileManager.default.setAttributes([.modificationDate: date],
                                              ofItemAtPath: temporary.path)
        XCTAssertEqual(rename(temporary.path, file.path), 0)
    }

    private func closeWindows(_ windows: XCUIElementQuery) {
        for _ in 0..<windows.count {
            windows.element(boundBy: 0).buttons[XCUIIdentifierCloseWindow].click()
        }
    }

    // MARK: - Smoke Tests

    func testUntitledDocumentSurvivesNormalQuitAndRelaunch() throws {
        app.terminate()
        app.launchArguments = ["-ApplePersistenceIgnoreState", "NO",
                               "-NSQuitAlwaysKeepsWindows", "YES",
                               "-editorAutoSave", "YES",
                               "-editorStartInPreviewMode", "NO",
                               "-MPDisableUpdater", "YES"]
        app.launch()
        app.typeKey("n", modifierFlags: .command)
        let documentWindow = app.windows.containing(.textView,
            identifier: "editor-text-view").firstMatch
        let editor = documentWindow.textViews.matching(
            identifier: "editor-text-view").firstMatch
        XCTAssertTrue(editor.waitForExistence(timeout: 10))
        XCTAssertEqual(editor.value as? String, "")
        let marker = "Draft recovery " + UUID().uuidString
        editor.click()
        editor.typeText(marker)
        XCTAssertTrue((editor.value as? String ?? "").contains(marker))
        app.typeKey("q", modifierFlags: .command)
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 15),
                      "Normal quit must preserve the draft without a save panel")
        app.launch()
        let recovered = app.textViews.matching(identifier: "editor-text-view")
            .matching(NSPredicate(format: "value CONTAINS %@", marker)).firstMatch
        XCTAssertTrue(recovered.waitForExistence(timeout: 15),
                      "The never-saved document must retain its exact contents")
        // Explicitly close this fixture rather than leave it for later UI tests.
        recovered.click()
        recovered.typeKey("a", modifierFlags: .command)
        recovered.typeKey(XCUIKeyboardKey.delete.rawValue, modifierFlags: [])
        app.typeKey("w", modifierFlags: .command)
    }

    func testSavedDocumentSurvivesNormalQuitWithUnsavedEdits() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory,
                                               withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent("existing.md")
        let marker = "Existing recovery " + UUID().uuidString
        try "Saved baseline".write(to: file, atomically: true, encoding: .utf8)
        app.terminate()
        app.launchArguments = ["-ApplePersistenceIgnoreState", "NO",
                               "-NSQuitAlwaysKeepsWindows", "YES",
                               "-editorAutoSave", "YES",
                               "-editorStartInPreviewMode", "NO",
                               "-MPDisableUpdater", "YES"]
        app.launch()
        openDocument(at: file)
        let editor = app.textViews.matching(identifier: "editor-text-view").matching(
            NSPredicate(format: "value CONTAINS %@", "Saved baseline")).firstMatch
        XCTAssertTrue(editor.waitForExistence(timeout: 10))
        editor.click()
        editor.typeKey("a", modifierFlags: .command)
        editor.typeText(marker)
        app.typeKey("q", modifierFlags: .command)
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 15))
        app.launch()
        let restored = app.textViews.matching(identifier: "editor-text-view").matching(
            NSPredicate(format: "value CONTAINS %@", marker)).firstMatch
        XCTAssertTrue(restored.waitForExistence(timeout: 15))
        // Close the restored fixture before its backing directory is removed.
        restored.click()
        restored.typeKey("s", modifierFlags: .command)
        restored.typeKey("w", modifierFlags: .command)
    }

    /// Smoke test: App launches and shows at least one window.
    func testAppLaunchesWithWindow() throws {
        let firstWindow = app.windows.firstMatch
        XCTAssertTrue(firstWindow.waitForExistence(timeout: 5), "App should show at least one window after launch")
    }

    /// Smoke test: Editor text view is accessible.
    func testEditorTextViewExists() throws {
        let editor = app.textViews["editor-text-view"]
        let editorExists = editor.waitForExistence(timeout: 5)
        XCTAssertTrue(editorExists, "Editor text view should exist with accessibility identifier 'editor-text-view'")
    }

    /// Test: Can type text in the editor.
    func testCanTypeInEditor() throws {
        guard let editor = waitForEditor() else {
            XCTFail("Editor not found")
            return
        }

        editor.click()
        let testText = "# Hello World"
        editor.typeText(testText)

        let editorValue = editor.value as? String ?? ""
        XCTAssertTrue(editorValue.contains("Hello World"), "Editor should contain typed text")
    }

    /// Test: Preview pane exists after typing markdown content.
    func testPreviewPaneExists() throws {
        guard let editor = waitForEditor() else {
            XCTFail("Editor not found")
            return
        }

        editor.click()
        editor.typeText("# Hello World")

        let webView = app.webViews.firstMatch
        XCTAssertTrue(webView.waitForExistence(timeout: 5), "Preview pane web view should exist")
    }

    /// Undo while the editor pane is hidden and the preview has focus (#708).
    func testUndoWithEditorHiddenFromPreview() throws {
        guard let editor = waitForEditor() else {
            XCTFail("Editor not found")
            return
        }
        editor.click()
        editor.typeText("Undo " + UUID().uuidString)

        app.menuBars.menuBarItems["View"].click()
        app.menuBars.menuItems["Hide Editor Pane"].click()
        app.webViews.firstMatch.click()
        app.typeKey("z", modifierFlags: .command)

        app.menuBars.menuBarItems["View"].click()
        app.menuBars.menuItems["Restore Editor Pane"].click()
        XCTAssertEqual(editor.value as? String, "",
                       "Undo from the preview must remove the typing while the editor is hidden")
    }

    /// Typing after discarding an external change is one undoable edit (#684).
    func testTypingAfterDiscardingExternalChangeIsUndoableAlone() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory,
                                               withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent("ext.md")
        try "Saved baseline\n".write(to: file, atomically: true, encoding: .utf8)
        // Longer than the edited text, so the reload leaves the caret where
        // the next keystroke would coalesce with a stale typing step.
        let external = "External text that is longer\n"

        app.terminate()
        app.launchArguments = ["-ApplePersistenceIgnoreState", "YES",
                               "-editorAutoSave", "NO",
                               "-editorStartInPreviewMode", "NO",
                               "-MPDisableUpdater", "YES"]
        app.launch()
        let window = openDocument(at: file)
        let editor = window.textViews["editor-text-view"]
        XCTAssertTrue(editor.waitForExistence(timeout: 10))

        editor.click()
        app.typeKey(XCUIKeyboardKey.downArrow.rawValue, modifierFlags: .command)
        app.typeText("X")
        try external.write(to: file, atomically: true, encoding: .utf8)

        let discard = window.sheets.buttons["Discard"]
        XCTAssertTrue(discard.waitForExistence(timeout: 10))
        discard.click()
        let reloaded = NSPredicate(format: "value == %@", external)
        wait(for: [expectation(for: reloaded, evaluatedWith: editor)], timeout: 10)

        app.typeText("Y")
        app.typeKey("z", modifierFlags: .command)
        XCTAssertEqual(editor.value as? String, external,
                       "One Undo must remove only the typing after the reload")

        app.typeText("Y")
        app.typeKey("w", modifierFlags: .command)
        let dontSave = window.sheets.buttons["Don\u{2019}t Save"]
        XCTAssertTrue(dontSave.waitForExistence(timeout: 5),
                      "Typing after the reload must mark the document edited")
        dontSave.click()
    }

    /// Discard and Keep after an external replacement whose timestamp is older (#609).
    func testDiscardAndKeepAfterExternalReplacementWithOlderTimestamp() throws {
        let file = try makeTemporaryDirectory().appendingPathComponent("ext.md")
        try "Saved baseline\n".write(to: file, atomically: true, encoding: .utf8)
        let t0 = try XCTUnwrap(FileManager.default
            .attributesOfItem(atPath: file.path)[.modificationDate] as? Date)

        // With autosave the document would not stay edited and no prompt would appear.
        relaunch(adding: ["-editorAutoSave", "NO"])
        let window = openDocument(at: file)
        let editor = window.textViews["editor-text-view"]
        XCTAssertTrue(editor.waitForExistence(timeout: 10))

        editor.click()
        app.typeKey(XCUIKeyboardKey.downArrow.rawValue, modifierFlags: .command)
        app.typeText("X")
        let content1 = "Restored copy one\n"
        try replaceFile(file, with: content1, dated: t0.addingTimeInterval(-60))

        let discard = window.sheets.buttons["Discard"]
        XCTAssertTrue(discard.waitForExistence(timeout: 10),
                      "An older replacement must still prompt")
        discard.click()
        wait(for: [expectation(for: NSPredicate(format: "value == %@", content1),
                               evaluatedWith: editor)], timeout: 10)

        app.typeText("X")
        let kept = editor.value as? String
        try replaceFile(file, with: "Restored copy two\n", dated: t0.addingTimeInterval(-120))

        let keep = window.sheets.buttons["Keep"]
        XCTAssertTrue(keep.waitForExistence(timeout: 10))
        keep.click()
        XCTAssertEqual(editor.value as? String, kept)

        app.typeKey("w", modifierFlags: .command)
        let dontSave = window.sheets.buttons["Don\u{2019}t Save"]
        XCTAssertTrue(dontSave.waitForExistence(timeout: 5),
                      "Keep must leave the document edited")
        dontSave.click()
    }

    /// Opening Help after a relaunch reuses the restored Help window (#609).
    func testHelpReusesItsRestoredWindowAfterRelaunch() throws {
        let restorationArguments = ["-ApplePersistenceIgnoreState", "NO",
                                    "-NSQuitAlwaysKeepsWindows", "YES",
                                    "-editorStartInPreviewMode", "NO",
                                    "-MPDisableUpdater", "YES"]
        let helpWindows = app.windows.matching(NSPredicate(format: "title == 'help.md'"))
        func openHelp() {
            app.menuBars.menuBarItems["Help"].click()
            app.menuBars.menuItems["MacDown 3000 Help"].click()
        }

        app.terminate()
        app.launchArguments = restorationArguments
        app.launch()
        openHelp()
        XCTAssertTrue(helpWindows.firstMatch.waitForExistence(timeout: 10))
        app.typeKey("q", modifierFlags: .command)
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 15))
        app.launch()

        XCTAssertTrue(helpWindows.firstMatch.waitForExistence(timeout: 15))
        let n = helpWindows.count
        openHelp()
        let another = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in helpWindows.count > n }, object: nil)
        XCTAssertEqual(XCTWaiter().wait(for: [another], timeout: 5), .timedOut,
                       "Help must reuse the restored window, not open a second")

        closeWindows(helpWindows)
    }

    /// Shift Right over an empty line selects all the shifted text (#612).
    func testShiftRightOverEmptyLineSelectsShiftedText() throws {
        // Pins the padding to four spaces.
        relaunch(adding: ["-editorConvertTabs", "YES"])
        let editor = try XCTUnwrap(waitForEditor())
        editor.click()
        editor.typeText("a\n\nb")
        editor.typeKey("a", modifierFlags: .command)
        editor.typeKey("]", modifierFlags: .command)
        XCTAssertEqual(editor.value as? String, "    a\n    \n    b")

        // Typing replaces the selection, which makes it observable.
        editor.typeText("Z")
        XCTAssertEqual(editor.value as? String, "    Z",
                       "The selection must cover all the shifted text")

        editor.typeKey("a", modifierFlags: .command)
        editor.typeKey(XCUIKeyboardKey.delete.rawValue, modifierFlags: [])
        app.typeKey("w", modifierFlags: .command)
    }

    /// Shift Left clears a whitespace-only line and keeps the selection (#612).
    func testShiftLeftClearsWhitespaceOnlyLineAndKeepsSelection() throws {
        relaunch(adding: ["-editorConvertTabs", "YES"])
        let editor = try XCTUnwrap(waitForEditor())
        editor.click()
        editor.typeText("a\n\nb")
        editor.typeKey("a", modifierFlags: .command)
        editor.typeKey("]", modifierFlags: .command)

        editor.typeKey("a", modifierFlags: .command)
        editor.typeKey("[", modifierFlags: .command)
        XCTAssertEqual(editor.value as? String, "a\n\nb")

        editor.typeText("Z")
        XCTAssertEqual(editor.value as? String, "Z",
                       "The selection must cover all the unshifted text")

        editor.typeKey("a", modifierFlags: .command)
        editor.typeKey(XCUIKeyboardKey.delete.rawValue, modifierFlags: [])
        app.typeKey("w", modifierFlags: .command)
    }

    // MARK: - Command-line tool helpers

    /// Requests from the tool are opened by `applicationShouldHandleReopen:`,
    /// so the app must already be active when the tool runs; activation alone
    /// would drain the queue even without that handler.
    private func runCommandLineTool(_ arguments: [String],
                                    standardInput: Any) throws -> Process {
        app.activate()
        wait(for: [expectation(for: NSPredicate(format: "state == %d",
                                                XCUIApplication.State.runningForeground.rawValue),
                               evaluatedWith: app)], timeout: 10)
        return try startCommandLineTool(try commandLineToolURL(), arguments,
                                        standardInput: standardInput)
    }

    /// The tool inside the running app's bundle.
    private func commandLineToolURL() throws -> URL {
        let bundleURL = try XCTUnwrap(NSRunningApplication.runningApplications(
            withBundleIdentifier: "app.macdown.macdown3000-debug").first?.bundleURL)
        return bundleURL.appendingPathComponent("Contents/SharedSupport/bin/macdown")
    }

    private func startCommandLineTool(_ tool: URL, _ arguments: [String],
                                      standardInput: Any) throws -> Process {
        let process = Process()
        process.executableURL = tool
        process.arguments = arguments
        process.standardInput = standardInput
        // Teardown blocks run last-in, first-out: the tool is stopped first.
        addTeardownBlock { self.removePendingCommandRequests() }
        addTeardownBlock { if process.isRunning { process.terminate() } }
        try process.run()
        return process
    }

    /// Drops requests a failed test left in the command queue, which an
    /// installed MacDown 3000 shares, under the lock the tool and app use.
    private func removePendingCommandRequests() {
        let queue = FileManager.default.urls(for: .applicationSupportDirectory,
                                             in: .userDomainMask)[0]
            .appendingPathComponent("app.macdown.macdown3000/CommandQueue")
        let lock = open(queue.appendingPathComponent(".lock").path,
                        O_CREAT | O_RDWR | O_CLOEXEC, 0o600)
        guard lock >= 0 else { return }
        defer { close(lock) }
        flock(lock, LOCK_EX)
        unlink(queue.appendingPathComponent("requests.plist").path)
    }

    /// AppKit creates an Untitled window at launch or on reopen, before the
    /// tool's files open, so a short wait after they appear is enough.
    private func assertNoUntitledWindow() {
        Thread.sleep(forTimeInterval: 2)
        XCTAssertFalse(app.windows["Untitled"].exists,
                       "Opening files with the tool must not add an Untitled window")
    }

    private func assertExitsCleanly(_ process: Process) {
        let exited = NSPredicate { _, _ in !process.isRunning }
        XCTAssertEqual(XCTWaiter().wait(for: [expectation(for: exited, evaluatedWith: process)],
                                        timeout: 10), .completed,
                       "The tool must exit within 10 s")
        XCTAssertEqual(process.terminationStatus, 0)
    }

    /// The tool exits and opens its file although stdin is a pipe that never reaches EOF (#620).
    func testCommandLineToolOpensFileWithOpenStdinPipe() throws {
        let file = try makeTemporaryDirectory().appendingPathComponent("one.md")
        try "one\n".write(to: file, atomically: true, encoding: .utf8)
        // Stands in for a launcher's inherited pipe; the write end stays open.
        let pipe = Pipe()
        pipe.fileHandleForWriting.write(Data("unrelated\n".utf8))
        // With no window visible, the reopen the tool sends decides whether
        // AppKit adds an Untitled window.
        closeWindows(app.windows.matching(identifier: "Untitled"))

        assertExitsCleanly(try runCommandLineTool([file.path], standardInput: pipe))

        let window = app.windows["one.md"]
        XCTAssertTrue(window.waitForExistence(timeout: 10))
        assertNoUntitledWindow()
        closeWindows(app.windows.matching(identifier: "one.md"))
    }

    /// The tool launches the app with its file and no Untitled window.
    func testCommandLineToolLaunchesAppWithoutUntitledWindow() throws {
        let file = try makeTemporaryDirectory().appendingPathComponent("launch.md")
        try "launch\n".write(to: file, atomically: true, encoding: .utf8)
        let tool = try commandLineToolURL()
        app.typeKey("q", modifierFlags: .command)
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 15))

        assertExitsCleanly(try startCommandLineTool(tool, [file.path],
                                                    standardInput: FileHandle.nullDevice))

        XCTAssertTrue(app.windows["launch.md"].waitForExistence(timeout: 15))
        assertNoUntitledWindow()
        closeWindows(app.windows.matching(identifier: "launch.md"))
    }

    /// One invocation with several paths opens each of them (#620).
    func testCommandLineToolOpensSeveralFiles() throws {
        let directory = try makeTemporaryDirectory()
        let one = directory.appendingPathComponent("one.md")
        let two = directory.appendingPathComponent("two.md")
        try "one\n".write(to: one, atomically: true, encoding: .utf8)
        try "two\n".write(to: two, atomically: true, encoding: .utf8)

        assertExitsCleanly(try runCommandLineTool([one.path, two.path],
                                                  standardInput: FileHandle.nullDevice))

        XCTAssertTrue(app.windows["one.md"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.windows["two.md"].waitForExistence(timeout: 10))
        // two.md opens over one.md and can cover its close button.
        closeWindows(app.windows.matching(identifier: "two.md"))
        closeWindows(app.windows.matching(identifier: "one.md"))
    }

    /// The tool waits for stdin that arrives after it has started (#620).
    func testCommandLineToolOpensSlowPipedStdin() throws {
        let pipe = Pipe()
        // Process closes the parent's read end after run(); a duplicate keeps a
        // reader alive so the late write below cannot raise SIGPIPE.
        let reader = dup(pipe.fileHandleForReading.fileDescriptor)
        addTeardownBlock { close(reader) }
        let process = try runCommandLineTool([], standardInput: pipe)

        Thread.sleep(forTimeInterval: 3)
        let content = "Piped " + UUID().uuidString
        pipe.fileHandleForWriting.write(Data(content.utf8))
        pipe.fileHandleForWriting.closeFile()
        assertExitsCleanly(process)

        let editor = app.textViews.matching(identifier: "editor-text-view").matching(
            NSPredicate(format: "value == %@", content)).firstMatch
        XCTAssertTrue(editor.waitForExistence(timeout: 10))
        editor.click()
        editor.typeKey("a", modifierFlags: .command)
        editor.typeKey(XCUIKeyboardKey.delete.rawValue, modifierFlags: [])
        app.typeKey("w", modifierFlags: .command)
    }

    /// Typing shows in the preview while the first load is held up by a slow image (#692).
    func testPreviewShowsTypingWhileImageLoads() throws {
        let slowRequested = expectation(description: "slow image requested")
        slowRequested.assertForOverFulfill = false
        let server = try SlowImageServer { slowRequested.fulfill() }
        addTeardownBlock { server.stop() }

        let file = try makeTemporaryDirectory().appendingPathComponent("slow.md")
        try "![slow](http://127.0.0.1:\(server.port)/slow.png)\n\n"
            .write(to: file, atomically: true, encoding: .utf8)
        let window = openDocument(at: file)
        wait(for: [slowRequested], timeout: 10)

        let editor = window.textViews["editor-text-view"]
        editor.click()
        app.typeKey(XCUIKeyboardKey.downArrow.rawValue, modifierFlags: .command)
        let marker = "Typed" + UUID().uuidString.replacingOccurrences(of: "-", with: "")
        app.typeText(marker)

        let shown = app.webViews.staticTexts.matching(
            NSPredicate(format: "value CONTAINS %@", marker)).firstMatch
        XCTAssertTrue(shown.waitForExistence(timeout: 10),
                      "The preview must show typing while the image is still loading")

        app.typeKey("w", modifierFlags: .command)
    }
}


/// Serves response headers for any request and then trickles the body one byte
/// every 5 s without ever finishing, which keeps the client's load in flight
/// past WebKit's 60 s idle timeout.
private final class SlowImageServer {
    private let queue = DispatchQueue(label: "SlowImageServer")
    private let listener: NWListener
    private var connections: [NWConnection] = []
    private let onSlowRequest: () -> Void
    private(set) var port: UInt16 = 0

    init(onSlowRequest: @escaping () -> Void) throws {
        self.onSlowRequest = onSlowRequest
        let parameters = NWParameters.tcp
        parameters.acceptLocalOnly = true
        listener = try NWListener(using: parameters, on: .any)
        let ready = DispatchSemaphore(value: 0)
        listener.stateUpdateHandler = { if case .ready = $0 { ready.signal() } }
        listener.newConnectionHandler = { [unowned self] in self.accept($0) }
        listener.start(queue: queue)
        guard ready.wait(timeout: .now() + 10) == .success,
              let port = listener.port?.rawValue else {
            throw NSError(domain: "SlowImageServer", code: 1)
        }
        self.port = port
    }

    private func accept(_ connection: NWConnection) {
        connections.append(connection)
        connection.start(queue: queue)
        connection.receive(minimumIncompleteLength: 1, maximumLength: 4096) {
            [unowned self] data, _, _, _ in
            if let data = data, String(decoding: data, as: UTF8.self).hasPrefix("GET /slow.png") {
                self.onSlowRequest()
            }
            let headers = "HTTP/1.1 200 OK\r\nContent-Type: image/png\r\n"
                + "Content-Length: 100000000\r\n\r\n"
            connection.send(content: Data(headers.utf8), completion: .contentProcessed { _ in
                self.trickle(connection)
            })
        }
    }

    private func trickle(_ connection: NWConnection) {
        queue.asyncAfter(deadline: .now() + 5) { [unowned self] in
            connection.send(content: Data([0]), completion: .contentProcessed { error in
                if error == nil { self.trickle(connection) }
            })
        }
    }

    func stop() {
        queue.sync {
            connections.forEach { $0.cancel() }
            listener.cancel()
        }
    }
}

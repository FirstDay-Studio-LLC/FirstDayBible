// A guided tour of every screen of FirstDay Bible, recorded by the Runner test plan (Runner.xctestplan records video
// and keeps every screenshot). It runs on a simulator or a real iPhone/iPad and is safe on a phone with real
// bookmarks, highlights, notes, study pads, memory verses, reading plans, history and settings: it only looks. It never
// picks a chapter, translation or setting, never ticks a reading, and closes every sheet and dialog without choosing
// (Cancel, Close, or a tap beside it). It creates nothing, so there is nothing to delete afterwards; near the end it checks
// the reader is still at the chapter it started on. No network, downloads, imports, exports, sharing, accounts or
// purchases.
//
// Flutter shows its Semantics tree (texts, tooltips and labels) to XCUITest as accessibility elements, so screens are
// found by the words a person sees.
//
// Run:  xcodebuild test -workspace Runner.xcworkspace -scheme Runner -testPlan Runner \
//         -only-testing:RunnerUITests/WalkthroughUITests -destination '<simulator or device>'
// On a physical device add `-configuration Profile` (Flutter debug builds only start under the flutter tool or Xcode's
// debugger), or use tool/walkthrough-device.sh.

import UIKit
import XCTest

final class WalkthroughUITests: XCTestCase {
  private var app: XCUIApplication!
  private var shot = 0
  private let wait: TimeInterval = 20

  override func setUpWithError() throws {
    continueAfterFailure = false
    app = XCUIApplication()
    // The walkthrough never turns on anything that asks for a permission, but dismiss any system alert (notifications,
    // tracking, etc.) without granting.
    addUIInterruptionMonitor(withDescription: "System alerts") { alert in
      for title in ["Don’t Allow", "Don't Allow", "Not Now", "Cancel", "Close", "OK"] {
        let b = alert.buttons[title]
        if b.exists {
          b.tap()
          return true
        }
      }
      return false
    }
  }

  // MARK: helpers

  /// Any element whose accessibility label is `label`, or whose first line is (Flutter joins a title and its
  /// description into one label: "Bookmarks and notes\n...").
  private func el(_ label: String) -> XCUIElement {
    app.descendants(matching: .any)
      .matching(NSPredicate(format: "label == %@ OR label BEGINSWITH %@", label, label + "\n")).firstMatch
  }

  /// Any element whose label starts with `prefix`.
  private func el(startingWith prefix: String) -> XCUIElement {
    app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", prefix)).firstMatch
  }

  /// Any element whose label contains `part`.
  private func el(containing part: String) -> XCUIElement {
    app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", part)).firstMatch
  }

  @discardableResult
  private func expect(_ e: XCUIElement, _ what: String, file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
    if !e.waitForExistence(timeout: wait) {
      refreshAccessibility(because: "\(what) not found")
      XCTAssertTrue(e.waitForExistence(timeout: wait), "Expected \(what) on screen", file: file, line: line)
    }
    return e
  }

  /// Flutter on iOS can stop reporting its screen to the accessibility system (seen after a scroll, and on a phone
  /// after leaving a results page): the test then sees an empty app. A trip to the Home Screen and back makes Flutter
  /// send its whole tree again; the app keeps its page and the reader its place.
  private func refreshAccessibility(because why: String) {
    XCTContext.runActivity(named: "Refreshing the app's accessibility tree (\(why))") { _ in
      XCUIDevice.shared.press(.home)
      Thread.sleep(forTimeInterval: 1.5)
      app.activate()
      Thread.sleep(forTimeInterval: 2)
    }
  }

  private func gone(_ e: XCUIElement, _ what: String, file: StaticString = #filePath, line: UInt = #line) {
    let p = NSPredicate(format: "exists == false")
    let r = XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: p, object: e)], timeout: wait)
    XCTAssertEqual(r, .completed, "Expected \(what) to close", file: file, line: line)
  }

  private func tap(_ label: String, file: StaticString = #filePath, line: UInt = #line) {
    expect(el(label), "\"\(label)\"", file: file, line: line).tap()
  }

  /// A named screenshot kept in the result bundle; also a pause so the video shows each screen.
  private func capture(_ name: String) {
    Thread.sleep(forTimeInterval: 0.8) // let Flutter's page and dialog animations finish
    shot += 1
    let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    a.name = String(format: "%02d %@", shot, name)
    a.lifetime = .keepAlways
    add(a)
  }

  /// The app bar's back button, then waits for `back` (an element of the page underneath).
  private func goBack(to back: XCUIElement, _ what: String, file: StaticString = #filePath, line: UInt = #line) {
    tap("Back", file: file, line: line)
    expect(back, what, file: file, line: line)
  }

  /// A tap on the dimmed area beside a dialog (dialogs keep 40 points clear at each side): closes it without choosing.
  private func tapBesideDialog() {
    app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 12, dy: app.frame.midY)).tap()
  }

  /// A tap on the dimmed area just above `top`, the top of a sheet that leaves room above it: closes it without
  /// choosing.
  private func tapAbove(_ top: XCUIElement) {
    let y = max(top.frame.minY - 70, app.frame.height * 0.12)
    app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: app.frame.midX, dy: y)).tap()
  }

  /// Closes a bottom sheet that has a drag handle (Flutter labels the handle "Dismiss"): a tap above the sheet, or,
  /// when the sheet is almost as tall as the screen, a drag of the handle down.
  private func closeSheetWithHandle(file: StaticString = #filePath, line: UInt = #line) {
    let handles = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Dismiss"))
    let handle = handles.allElementsBoundByIndex.first { e in e.frame.height > 0 && e.frame.height < 100 }
    guard let handle else {
      XCTFail("Expected the sheet's drag handle", file: file, line: line)
      return
    }
    if handle.frame.minY > app.frame.height * 0.2 {
      tapAbove(handle)
    } else {
      handle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        .press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.75)))
    }
  }

  /// Scrolls a page down. A swipe, not a tap, so no switch or slider it starts on changes.
  private func scrollDown() {
    app.swipeUp(velocity: .slow)
    Thread.sleep(forTimeInterval: 0.5)
  }

  /// Opens the side menu (on phones a drawer; on tablets it is always shown beside the reader).
  private func openMenu() {
    if el("Menu").exists { tap("Menu") }
    expect(el("Backup and restore"), "the side menu")
  }

  /// Opens a part of the app from the side menu.
  private func openFromMenu(_ item: String, file: StaticString = #filePath, line: UInt = #line) {
    openMenu()
    tap(item, file: file, line: line)
  }

  /// The reader's title, "<Book> <chapter>\n<translation>" (such as "John 3\nKing James Version"); its first line opens
  /// the book chooser.
  private func passageTitle(_ place: String? = nil) -> XCUIElement {
    let p = place.map { NSPredicate(format: "label == %@ OR label BEGINSWITH %@", $0, $0 + "\n") }
      ?? NSPredicate(format: "label MATCHES %@", "(?s)^([1-3] )?[A-Z][A-Za-z ]+ [0-9]{1,3}(\n.*)?$")
    return app.descendants(matching: .any).matching(p).firstMatch
  }

  /// Taps a verse in the reader to open its sheet: a word of the text (Flutter shows each tappable verse or word as a
  /// link), or else a few places in the text, never on the Previous/Next chapter buttons (which would move the reader).
  /// Closes a Strong's dictionary page if a tap on a word opened one. True if it did.
  @discardableResult private func leaveDictionaryPage() -> Bool {
    guard el("Brief lexicon").exists || el("Strong's dictionary").exists else { return false }
    tap("Back")
    _ = el("Brief lexicon").waitForNonExistence(timeout: 3)
    return true
  }

  /// False only when the translation turns words into dictionary links and no verse number can be tapped.
  @discardableResult
  private func openVerseSheet(file: StaticString = #filePath, line: UInt = #line) -> Bool {
    let sheet = el("Add to study pad")
    if !app.links.firstMatch.waitForExistence(timeout: 3) { refreshAccessibility(because: "no verse text visible") }
    // A verse number opens its verse's sheet. A word does too, unless the translation has word links (Strong's):
    // then a word opens its dictionary page, so verse numbers come first and a dictionary page is closed again.
    let inText = { (l: XCUIElement) -> Bool in
      l.frame.minY > self.app.frame.height * 0.18 && l.frame.maxY < self.app.frame.height * 0.8
    }
    let numbers = app.links.matching(NSPredicate(format: "label MATCHES %@", "^\\s*[0-9]{1,3}\\s*$")).allElementsBoundByIndex
      .prefix(40).filter(inText)
    if let number = numbers.dropFirst(min(1, max(numbers.count - 1, 0))).first {
      number.tap()
      if sheet.waitForExistence(timeout: 3) { return true }
      leaveDictionaryPage()
    }
    let shown = app.links.allElementsBoundByIndex.prefix(40).filter { l in inText(l) && l.frame.width > 20 }
    if let word = shown.dropFirst(min(3, max(shown.count - 1, 0))).first {
      word.tap()
      if sheet.waitForExistence(timeout: 3) { return true }
      if leaveDictionaryPage() { return false }
    }
    let avoid = [el("Previous"), el("Next")].filter { $0.exists }.map { $0.frame.insetBy(dx: -20, dy: -20) }
    let top = app.frame.height * 0.2
    for (dx, dy) in [(0.5, 0.45), (0.5, 0.35), (0.35, 0.55), (0.6, 0.28), (0.5, 0.65)] {
      let point = CGPoint(x: app.frame.width * dx, y: app.frame.height * dy)
      if point.y < top || avoid.contains(where: { $0.contains(point) }) { continue }
      app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: point.x, dy: point.y)).tap()
      if sheet.waitForExistence(timeout: 3) { return true }
    }
    refreshAccessibility(because: "the verse sheet did not show")
    if sheet.waitForExistence(timeout: 3) { return true }
    XCTFail("Could not open a verse's sheet", file: file, line: line)
    return true
  }

  // MARK: the tour

  func testWalkthroughEveryScreen() throws {
    recordDevice()
    app.launch()
    dismissSystemAlerts()

    // 1. The reader, where the owner last left it
    expect(el("Choose Bible"), "the reader")
    expect(el("More"), "the reader's More button")
    let place = expect(passageTitle(), "the chapter title")
    let startedAt = String(place.label.split(separator: "\n").first ?? "")
    XCTContext.runActivity(named: "The reader is at \(startedAt)") { _ in }
    capture("Reader")

    // 2. Book chooser and a book's chapters, closed without choosing
    place.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.25)).tap()  // the first line: the chapter
    expect(el("Choose a book"), "the book chooser")
    capture("Book chooser")
    tap("Psalms")
    expect(el("Books"), "the Psalms chapters")
    expect(el("23"), "chapter 23")
    capture("Chapters of Psalms")
    tap("Books")
    expect(el("Choose a book"), "the book chooser again")
    tap("Close")
    gone(el("Choose a book"), "the book chooser")

    // 3. Bible (translation) chooser, closed without choosing
    tap("Choose Bible")
    expect(el("Recent"), "the Bible chooser")
    tap("All")
    expect(el(startingWith: "KJV"), "the list of Bibles")
    capture("Bible chooser")
    tapAbove(el("Bible"))
    gone(el("Recent"), "the Bible chooser")

    // 4. How Strong's numbers show (only for the KJV and BSB), closed without choosing
    let strongs = el(startingWith: "Strong's numbers: ")
    if strongs.exists {
      strongs.tap()
      expect(el("Underlined words"), "the Strong's numbers choices")
      capture("Strong's numbers choices")
      closeSheetWithHandle()
      gone(el("Underlined words"), "the Strong's numbers choices")
    }

    // 5. The More menu and the Split view choices, closed without choosing
    tap("More")
    expect(el("Split view"), "the More menu")
    expect(el("Find"), "the More menu")
    capture("More menu")
    tap("Split view")
    expect(el("One translation"), "the Split view choices")
    capture("Split view choices")
    tapBesideDialog()
    gone(el("One translation"), "the Split view choices")

    // 6. Find: a search, without opening a result (that would move the reader)
    tap("More")
    tap("Find")
    let search = expect(app.textFields.firstMatch, "the search field")
    capture("Find")
    search.tap()
    search.typeText("love one another\n")
    expect(app.descendants(matching: .any).matching(NSPredicate(format: "label MATCHES %@", "^[0-9,]+ verses?\\..*")).firstMatch,
           "the search results")
    capture("Find results")
    goBack(to: el("Choose Bible"), "the reader")

    // 7. A verse's sheet (bookmark, highlight, note, labels): looked at, nothing changed. Skipped (with a note) when
    // the owner's translation turns every word into a dictionary link and no verse number is exposed to tap.
    if !openVerseSheet() {
      XCTContext.runActivity(named: "Verse sheet and study pages skipped: this translation's words open the dictionary") { _ in }
      capture("Word opens the dictionary (verse sheet skipped)")
    } else {
    expect(el("Highlight"), "the verse sheet")
    capture("Verse sheet")
    // the note dialog, cancelled
    let note = el("Add a note").exists ? el("Add a note") : el("Note")
    expect(note, "the note item").tap()
    expect(el("Save"), "the note dialog")
    capture("Note dialog")
    tap("Cancel")
    gone(el("Save"), "the note dialog")
    // the study pad chooser, closed without choosing
    tap("Add to study pad")
    expect(app.descendants(matching: .any)
      .matching(NSPredicate(format: "label BEGINSWITH %@ AND label ENDSWITH %@", "Add ", " to")).firstMatch,
      "the study pad chooser")
    expect(el("New study pad"), "the study pad chooser")
    capture("Add to study pad")
    tapBesideDialog()
    gone(el("New study pad"), "the study pad chooser")
    expect(el("Highlight"), "the verse sheet again")

    // 8. The verse's study pages: cross references, original words, commentaries, share as image (not shared). Each
    // closes the verse sheet (a full-height sheet is closed more safely this way than by dragging it down).
    for (index, (item, page, name)) in [("Cross references", "Cross references: ", "Cross references"),
                               ("Original words (Strong's)", "", "Original words"),
                               ("Commentaries", "Commentaries · ", "Commentaries"),
                               ("Share as image", "Share as image", "Share as image")].enumerated() {
      if index > 0 { openVerseSheet() }
      tap(item)
      if page.isEmpty {
        expect(el("Back"), "the \(name) page")
      } else {
        expect(el(startingWith: page), "the \(name) page")
      }
      capture(name)
      goBack(to: el("Choose Bible"), "the reader")
    }
    }

    // 9. The Hebrew or Greek interlinear of this chapter
    let original = app.buttons.matching(NSPredicate(format: "label ENDSWITH %@ OR label ENDSWITH %@",
                                                    "Hebrew interlinear", "Greek interlinear")).firstMatch
    expect(original, "the interlinear button").tap()
    expect(el("Next chapter"), "the interlinear")
    capture("Interlinear")
    goBack(to: el("Choose Bible"), "the reader")

    // 10. The side menu
    openMenu()
    capture("Side menu")

    // 11. Read aloud: started and stopped straight away
    tap("Read Aloud")
    if el("Stop reading").waitForExistence(timeout: 8) {
      capture("Read aloud")
      tap("Stop reading")
      gone(el("Stop reading"), "the read aloud bar")
    } else {
      XCTContext.runActivity(named: "Read aloud did not start (no text-to-speech voice?)") { _ in }
    }

    // 12. Bookmarks and notes, and its labels (New label cancelled)
    openFromMenu("Bookmarks")
    expect(el("Bookmarks and notes"), "the Bookmarks page")
    capture("Bookmarks and notes")
    tap("Labels")
    expect(el("New label"), "the Labels page")
    capture("Labels")
    tap("New label")
    expect(el("Save"), "the new label dialog")
    capture("New label dialog")
    tap("Cancel")
    gone(el("Save"), "the new label dialog")
    goBack(to: el("Bookmarks and notes"), "the Bookmarks page")
    goBack(to: el("Choose Bible"), "the reader")

    // 13. Study pads (New study pad cancelled)
    openFromMenu("Study Pads")
    expect(el("Study pads"), "the Study pads page")
    capture("Study pads")
    tap("New study pad")
    expect(el("Save"), "the new study pad dialog")
    capture("New study pad dialog")
    tap("Cancel")
    gone(el("Save"), "the new study pad dialog")
    goBack(to: el("Choose Bible"), "the reader")

    // 14. Memory verses
    openFromMenu("Memory Verses")
    expect(el("Memory verses"), "the Memory verses page")
    capture("Memory verses")
    goBack(to: el("Choose Bible"), "the reader")

    // 15. Daily reading, and a plan's days (looked at, not started)
    openFromMenu("Daily Reading")
    expect(el("Today"), "the Today page")
    capture("Daily reading")
    let otherPlan = el(containing: " days · ")
    if otherPlan.waitForExistence(timeout: 5) {
      otherPlan.tap()
      expect(el("Start today"), "a reading plan's preview")
      capture("Reading plan preview")
      goBack(to: el("Today"), "the Today page")
    }
    goBack(to: el("Choose Bible"), "the reader")

    // 16. Study tools: a Greek/Hebrew word, and the Bible dictionary
    openFromMenu("Study Tools")
    expect(el("Study"), "the Study page")
    let words = expect(app.textFields.firstMatch, "the word search field")
    capture("Study tools")
    words.tap()
    words.typeText("love\n")
    let word = expect(el(containing: "  ·  "), "a word in the results")
    capture("Study tools, words")
    word.tap()
    expect(el("Find verses with this word"), "the word's page")
    capture("Word definition")
    goBack(to: el("Study"), "the Study page")
    expect(app.buttons.matching(NSPredicate(format: "label == %@", "Bible dictionary")).firstMatch,
           "the Bible dictionary button").tap()
    let topic = expect(app.textFields.firstMatch, "the dictionary search field")
    capture("Bible dictionary")
    topic.tap()
    topic.typeText("Bethel\n")
    expect(el("Bethel"), "Bethel in the dictionary").tap()
    gone(topic, "the dictionary search")
    capture("Dictionary entry")
    goBack(to: el("Bible dictionary"), "the dictionary")
    goBack(to: el("Study"), "the Study page")
    goBack(to: el("Choose Bible"), "the reader")

    // 17. Download Documents (nothing downloaded, the online lists not opened)
    openFromMenu("Download Documents")
    expect(el("Download Documents"), "the Download Documents page")
    capture("Download documents")
    goBack(to: el("Choose Bible"), "the reader")

    // 18. History (nothing opened or cleared)
    openFromMenu("History")
    expect(el("History"), "the History page")
    capture("History")
    goBack(to: el("Choose Bible"), "the reader")

    // 19. My Church (not connected, nothing refreshed)
    openFromMenu("My Church")
    expect(el("My Church"), "the My Church page")
    capture("My Church")
    goBack(to: el("Choose Bible"), "the reader")

    // 20. Backup and restore (nothing saved, shared or imported)
    openFromMenu("Backup and restore")
    expect(el("Import backup or modules"), "the Backup and restore page")
    capture("Backup and restore")
    goBack(to: el("Choose Bible"), "the reader")

    // 21. Copyrights (the about page): the list, one Bible's notice, and the app's own
    openFromMenu("Copyrights")
    expect(el("Copyrights"), "the Copyrights page")
    capture("Copyrights")
    expect(el(startingWith: "KJV - "), "the KJV notice").tap()
    expect(el("Licence"), "the KJV notice")
    capture("KJV notice")
    goBack(to: el("Copyrights"), "the Copyrights page")
    let appNotice = el("FirstDay Bible app")
    if appNotice.exists && appNotice.isHittable {
      appNotice.tap()
      expect(el("GPL-3.0-or-later"), "the app's notice")
      capture("About FirstDay Bible")
      goBack(to: el("Copyrights"), "the Copyrights page")
    } else {
      // reaching it needs a scroll (see step 23)
      XCTContext.runActivity(named: "The app's own notice is below the screen; not opened") { _ in }
    }
    goBack(to: el("Choose Bible"), "the reader")

    // 22. Back in the reader, still at the chapter it started on
    expect(passageTitle(startedAt), "the reader still at \(startedAt)")
    capture("Reader after the tour")

    // 23. Settings, looked at from top to bottom (nothing changed). Last, because once a Flutter page is scrolled by a
    // swipe, the app's accessibility tree comes back empty to XCUITest (seen on iOS 27.2 with Flutter 3.50), so
    // nothing can be found after it; the lower part is checked in the tree first (Flutter includes it) and then only
    // filmed.
    openFromMenu("Settings")
    expect(el("Phone"), "the Settings page")
    expect(el("Swipe to change chapter"), "the reading settings")
    expect(el("Show in the text (KJV and BSB)"), "the Strong's numbers settings")
    expect(el("Remind me to read each day"), "the reminder setting")
    capture("Settings")
    scrollDown()
    capture("Settings, reading and reminder")
  }
}

// What the walkthrough ran on, first in the test report and so on the same timeline as the screen recording: the
// device's model id (e.g. iPhone17,1), whether it is a simulator, and the iOS version and build. Never the device's
// own name or identifiers. (A connected-device run also writes the full details to device-info.txt.)
extension WalkthroughUITests {
    func recordDevice() {
        var u = utsname()
        uname(&u)
        let machine = withUnsafeBytes(of: &u.machine) { raw in String(decoding: raw.prefix { byte in byte != 0 }, as: UTF8.self) }
        let device = UIDevice.current
        #if targetEnvironment(simulator)
        let hardware = "\(device.model) simulator (\(ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] ?? machine))"
        #else
        let hardware = "\(device.model) (\(machine))"
        #endif
        let v = ProcessInfo.processInfo.operatingSystemVersionString    // "Version 26.2 (Build 23C55)"
        let build = v.range(of: #"Build [^)]+"#, options: .regularExpression).map { r in String(v[r].dropFirst(6)) } ?? "?"
        let summary = "\(hardware), \(device.systemName) \(device.systemVersion) (\(build))"
        XCTContext.runActivity(named: "Device: \(summary)") { activity in
            let a = XCTAttachment(string: summary)
            a.name = "00-device"
            a.lifetime = .keepAlways
            activity.add(a)
        }
    }
}

// iOS's own questions shown over the app right after launch. Flutter's debug and profile builds ask for the local
// network ("Allow Flutter tools on your computer to connect..."; never in App Store builds), and an interruption
// monitor only runs when a tap is blocked, which may be too late. Answers "Don't Allow" (or "Not Now") to each one.
extension WalkthroughUITests {
    func dismissSystemAlerts(for seconds: TimeInterval = 6) {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let end = Date().addingTimeInterval(seconds)
        while Date() < end {
            let alert = springboard.alerts.firstMatch
            if alert.waitForExistence(timeout: 1) {
                var answered = false
                for title in ["Don’t Allow", "Don't Allow", "Not Now"] where alert.buttons[title].exists {
                    // A tap at the button's place on the screen: iOS may rebuild the alert between finding the button
                    // and tapping it, and an element tap then fails the test.
                    let frame = alert.buttons[title].frame
                    let question = alert.label
                    XCTContext.runActivity(named: "iOS asked: \(question); answered \"\(title)\"") { _ in
                        springboard.coordinate(withNormalizedOffset: .zero)
                            .withOffset(CGVector(dx: frame.midX, dy: frame.midY)).tap()
                    }
                    _ = alert.waitForNonExistence(timeout: 3)
                    answered = true
                    break
                }
                if !answered { break }
            }
        }
    }
}

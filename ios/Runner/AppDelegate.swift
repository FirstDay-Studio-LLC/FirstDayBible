import Flutter
import UIKit
import UniformTypeIdentifiers
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate, UIDocumentPickerDelegate {
  private static let fileChannelName = "app.firstdaystudio.bible/files"
  private static let defaultMaxBytes = 48 * 1024 * 1024

  private var pendingFileResult: FlutterResult?
  private var pendingPickerIsExport = false
  private var pendingExportDir: URL?
  private var pendingMaxBytes = AppDelegate.defaultMaxBytes

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Lets the daily reading reminder show while the app is open.
    UNUserNotificationCenter.current().delegate = self as? UNUserNotificationCenterDelegate
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let channel = FlutterMethodChannel(
      name: AppDelegate.fileChannelName,
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else {
        result(FlutterError(code: "UNAVAILABLE", message: "App delegate unavailable.", details: nil))
        return
      }
      switch call.method {
      case "saveTextFile":
        let args = call.arguments as? [String: Any]
        let fileName = args?["fileName"] as? String ?? "backup.fdbak.json"
        let content = args?["content"] as? String ?? ""
        self.startSaveTextFile(fileName: fileName, content: content, result: result)
      case "openTextFile":
        let args = call.arguments as? [String: Any]
        let maxBytes = args?["maxBytes"] as? Int ?? AppDelegate.defaultMaxBytes
        self.startOpenTextFile(maxBytes: maxBytes, result: result)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private func topViewController() -> UIViewController? {
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    let window =
      scenes.first(where: { $0.activationState == .foregroundActive })?.windows.first(where: { $0.isKeyWindow })
      ?? scenes.flatMap(\.windows).first(where: { $0.isKeyWindow })
      ?? scenes.flatMap(\.windows).first
    var controller = window?.rootViewController
    while let presented = controller?.presentedViewController {
      controller = presented
    }
    return controller
  }

  private func startSaveTextFile(fileName: String, content: String, result: @escaping FlutterResult) {
    guard pendingFileResult == nil else {
      result(FlutterError(code: "BUSY", message: "Another file picker is already open.", details: nil))
      return
    }
    guard let presenter = topViewController() else {
      result(FlutterError(code: "UNAVAILABLE", message: "No active window to show the file picker.", details: nil))
      return
    }
    let safeName = URL(fileURLWithPath: fileName).lastPathComponent
    let tempDir = FileManager.default.temporaryDirectory
      .appendingPathComponent(UUID().uuidString, isDirectory: true)
    let tempUrl = tempDir.appendingPathComponent(safeName.isEmpty ? "backup.fdbak.json" : safeName)
    do {
      try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
      try Data(content.utf8).write(to: tempUrl, options: .atomic)
    } catch {
      try? FileManager.default.removeItem(at: tempDir)
      result(FlutterError(code: "IO_ERROR", message: "Could not prepare backup file.", details: error.localizedDescription))
      return
    }
    pendingFileResult = result
    pendingPickerIsExport = true
    pendingExportDir = tempDir
    let picker = UIDocumentPickerViewController(forExporting: [tempUrl], asCopy: true)
    picker.delegate = self
    presenter.present(picker, animated: true)
  }

  private func startOpenTextFile(maxBytes: Int, result: @escaping FlutterResult) {
    guard pendingFileResult == nil else {
      result(FlutterError(code: "BUSY", message: "Another file picker is already open.", details: nil))
      return
    }
    guard let presenter = topViewController() else {
      result(FlutterError(code: "UNAVAILABLE", message: "No active window to show the file picker.", details: nil))
      return
    }
    pendingFileResult = result
    pendingPickerIsExport = false
    pendingMaxBytes = max(1, maxBytes)
    let picker = UIDocumentPickerViewController(
      forOpeningContentTypes: [UTType.json, UTType.plainText, UTType.data],
      asCopy: false
    )
    picker.delegate = self
    picker.allowsMultipleSelection = false
    presenter.present(picker, animated: true)
  }

  private func cleanupExportTemp() {
    if let dir = pendingExportDir {
      try? FileManager.default.removeItem(at: dir)
      pendingExportDir = nil
    }
  }

  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
    let result = pendingFileResult
    let isExport = pendingPickerIsExport
    pendingFileResult = nil
    pendingPickerIsExport = false
    cleanupExportTemp()
    if isExport {
      result?(false)
    } else {
      result?(nil)
    }
  }

  func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
    let result = pendingFileResult
    let isExport = pendingPickerIsExport
    let maxBytes = pendingMaxBytes
    pendingFileResult = nil
    pendingPickerIsExport = false
    cleanupExportTemp()
    if isExport {
      result?(true)
      return
    }
    guard let url = urls.first else {
      result?(nil)
      return
    }
    DispatchQueue.global(qos: .userInitiated).async {
      let accessed = url.startAccessingSecurityScopedResource()
      defer {
        if accessed { url.stopAccessingSecurityScopedResource() }
      }
      var coordError: NSError?
      var readResult: Result<String?, Error> = .success(nil)
      let coordinator = NSFileCoordinator()
      coordinator.coordinate(readingItemAt: url, options: [], error: &coordError) { coordinatedUrl in
        do {
          let handle = try FileHandle(forReadingFrom: coordinatedUrl)
          defer { try? handle.close() }
          let data = try handle.read(upToCount: maxBytes + 1) ?? Data()
          if data.count > maxBytes {
            readResult = .failure(
              NSError(domain: "FirstDayBible", code: 413, userInfo: [NSLocalizedDescriptionKey: "TOO_LARGE"])
            )
            return
          }
          guard let text = String(data: data, encoding: .utf8) else {
            readResult = .failure(
              NSError(domain: "FirstDayBible", code: 400, userInfo: [NSLocalizedDescriptionKey: "Selected file is not UTF-8 text."])
            )
            return
          }
          readResult = .success(text)
        } catch {
          readResult = .failure(error)
        }
      }
      if let coordError {
        readResult = .failure(coordError)
      }
      DispatchQueue.main.async {
        switch readResult {
        case .success(let text):
          result?(text)
        case .failure(let error as NSError) where error.domain == "FirstDayBible" && error.code == 413:
          result?(FlutterError(code: "TOO_LARGE", message: "Backup file is too large.", details: nil))
        case .failure(let error):
          result?(FlutterError(code: "IO_ERROR", message: "Could not read backup file.", details: error.localizedDescription))
        }
      }
    }
  }
}

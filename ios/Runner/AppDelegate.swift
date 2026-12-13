import AuthenticationServices
import Flutter
import Security
import UIKit
import UniformTypeIdentifiers
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate, UIDocumentPickerDelegate, ASWebAuthenticationPresentationContextProviding {
  private static let fileChannelName = "app.firstdaystudio.bible/files"
  private static let authChannelName = "app.firstdaystudio.bible/google_drive_auth"
  private static let keychainService = "app.firstdaystudio.bible.google_drive"
  private static let keychainAccount = "refresh_token"
  private static let defaultMaxBytes = 48 * 1024 * 1024
  private static let maxCacheFileBytes: Int64 = 512 * 1024 * 1024
  private static let spaceMarginBytes: Int64 = 64 * 1024 * 1024

  private enum PickerMode {
    case save
    case openText
    case openBinary
    case openToCache
  }

  private var pendingFileResult: FlutterResult?
  private var pendingPickerMode: PickerMode = .openText
  private var pendingExportDir: URL?
  private var pendingMaxBytes = AppDelegate.defaultMaxBytes
  private var pendingCacheMaxBytes = AppDelegate.maxCacheFileBytes
  private var activeAuthSession: ASWebAuthenticationSession?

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
    let messenger = engineBridge.applicationRegistrar.messenger()

    let fileChannel = FlutterMethodChannel(
      name: AppDelegate.fileChannelName,
      binaryMessenger: messenger
    )
    fileChannel.setMethodCallHandler { [weak self] call, result in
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
        self.startOpenFile(maxBytes: maxBytes, mode: .openText, result: result)
      case "openBinaryFile":
        let args = call.arguments as? [String: Any]
        let maxBytes = args?["maxBytes"] as? Int ?? AppDelegate.defaultMaxBytes
        self.startOpenFile(maxBytes: maxBytes, mode: .openBinary, result: result)
      case "openBinaryFileToCache":
        let args = call.arguments as? [String: Any]
        let requested = (args?["maxBytes"] as? NSNumber)?.int64Value ?? AppDelegate.maxCacheFileBytes
        self.pendingCacheMaxBytes = min(max(1, requested), AppDelegate.maxCacheFileBytes)
        self.startOpenFile(maxBytes: Int.max - 1, mode: .openToCache, result: result)
      case "freeSpaceBytes":
        result(AppDelegate.freeSpaceBytes().map { NSNumber(value: $0) })
      default:
        result(FlutterMethodNotImplemented)
      }
    }

    let authChannel = FlutterMethodChannel(
      name: AppDelegate.authChannelName,
      binaryMessenger: messenger
    )
    authChannel.setMethodCallHandler { [weak self] call, result in
      guard let self else {
        result(FlutterError(code: "UNAVAILABLE", message: "App delegate unavailable.", details: nil))
        return
      }
      switch call.method {
      case "authorize":
        let args = call.arguments as? [String: Any]
        let authUrl = args?["authUrl"] as? String ?? ""
        let callbackScheme = args?["callbackScheme"] as? String ?? ""
        self.startOAuthSession(authUrl: authUrl, callbackScheme: callbackScheme, result: result)
      case "readRefreshToken":
        result(self.readKeychainToken())
      case "writeRefreshToken":
        let args = call.arguments as? [String: Any]
        let token = args?["token"] as? String ?? ""
        if self.writeKeychainToken(token) {
          result(nil)
        } else {
          result(FlutterError(code: "STORAGE_ERROR", message: "Could not save Google Drive token.", details: nil))
        }
      case "deleteRefreshToken":
        self.deleteKeychainToken()
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private func keyWindow() -> UIWindow? {
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    return scenes.first(where: { $0.activationState == .foregroundActive })?.windows.first(where: { $0.isKeyWindow })
      ?? scenes.flatMap(\.windows).first(where: { $0.isKeyWindow })
      ?? scenes.flatMap(\.windows).first
  }

  private func topViewController() -> UIViewController? {
    var controller = keyWindow()?.rootViewController
    while let presented = controller?.presentedViewController {
      controller = presented
    }
    return controller
  }

  func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
    return keyWindow() ?? ASPresentationAnchor()
  }

  private func startOAuthSession(authUrl: String, callbackScheme: String, result: @escaping FlutterResult) {
    guard activeAuthSession == nil else {
      result(FlutterError(code: "BUSY", message: "Google sign-in is already open.", details: nil))
      return
    }
    guard let url = URL(string: authUrl), !callbackScheme.isEmpty else {
      result(FlutterError(code: "INVALID_ARGS", message: "Missing authorization parameters.", details: nil))
      return
    }
    let session = ASWebAuthenticationSession(
      url: url,
      callbackURLScheme: callbackScheme
    ) { [weak self] callbackURL, error in
      DispatchQueue.main.async {
        self?.activeAuthSession = nil
        if let callbackURL {
          result(callbackURL.absoluteString)
          return
        }
        if let authError = error as? ASWebAuthenticationSessionError,
           authError.code == .canceledLogin {
          result(nil)
          return
        }
        result(FlutterError(
          code: "AUTH_ERROR",
          message: error?.localizedDescription ?? "Google sign-in failed.",
          details: nil
        ))
      }
    }
    session.presentationContextProvider = self
    session.prefersEphemeralWebBrowserSession = false
    activeAuthSession = session
    if !session.start() {
      activeAuthSession = nil
      result(FlutterError(code: "UNAVAILABLE", message: "Could not open Google sign-in.", details: nil))
    }
  }

  private func writeKeychainToken(_ token: String) -> Bool {
    guard let data = token.data(using: .utf8) else { return false }
    deleteKeychainToken()
    let query: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: AppDelegate.keychainService,
      kSecAttrAccount as String: AppDelegate.keychainAccount,
      kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
      kSecValueData as String: data,
    ]
    return SecItemAdd(query as CFDictionary, nil) == errSecSuccess
  }

  private func readKeychainToken() -> String? {
    let query: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: AppDelegate.keychainService,
      kSecAttrAccount as String: AppDelegate.keychainAccount,
      kSecReturnData as String: true,
      kSecMatchLimit as String: kSecMatchLimitOne,
    ]
    var item: CFTypeRef?
    let status = SecItemCopyMatching(query as CFDictionary, &item)
    guard status == errSecSuccess, let data = item as? Data else { return nil }
    return String(data: data, encoding: .utf8)
  }

  private func deleteKeychainToken() {
    let query: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: AppDelegate.keychainService,
      kSecAttrAccount as String: AppDelegate.keychainAccount,
    ]
    SecItemDelete(query as CFDictionary)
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
    pendingPickerMode = .save
    pendingExportDir = tempDir
    let picker = UIDocumentPickerViewController(forExporting: [tempUrl], asCopy: true)
    picker.delegate = self
    presenter.present(picker, animated: true)
  }

  private func startOpenFile(maxBytes: Int, mode: PickerMode, result: @escaping FlutterResult) {
    guard pendingFileResult == nil else {
      result(FlutterError(code: "BUSY", message: "Another file picker is already open.", details: nil))
      return
    }
    guard let presenter = topViewController() else {
      result(FlutterError(code: "UNAVAILABLE", message: "No active window to show the file picker.", details: nil))
      return
    }
    pendingFileResult = result
    pendingPickerMode = mode
    pendingMaxBytes = max(1, maxBytes)
    let types: [UTType] = mode == .openText
      ? [UTType.json, UTType.plainText, UTType.data]
      : [UTType.zip, UTType.data]
    // Large archives: let the picker copy the file into the app's own
    // storage, then move it into the cache folder without reading it.
    let picker = UIDocumentPickerViewController(
      forOpeningContentTypes: types,
      asCopy: mode == .openToCache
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
    let mode = pendingPickerMode
    pendingFileResult = nil
    cleanupExportTemp()
    if mode == .save {
      result?(false)
    } else {
      result?(nil)
    }
  }

  func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
    let result = pendingFileResult
    let mode = pendingPickerMode
    let maxBytes = pendingMaxBytes
    pendingFileResult = nil
    cleanupExportTemp()
    if mode == .save {
      result?(true)
      return
    }
    guard let url = urls.first else {
      result?(nil)
      return
    }
    if mode == .openToCache {
      let limit = pendingCacheMaxBytes
      DispatchQueue.global(qos: .userInitiated).async {
        let outcome = AppDelegate.moveIntoCache(url, maxBytes: limit)
        DispatchQueue.main.async {
          switch outcome {
          case .success(let (path, size)):
            result?(["path": path, "size": NSNumber(value: size)])
          case .failure(let error as NSError) where error.domain == "FirstDayBible" && error.code == 413:
            result?(FlutterError(code: "TOO_LARGE", message: "File is too large.", details: nil))
          case .failure(let error as NSError) where error.domain == "FirstDayBible" && error.code == 507:
            result?(FlutterError(code: "NO_SPACE", message: "Not enough free space.", details: nil))
          case .failure(let error):
            result?(FlutterError(code: "IO_ERROR", message: "Could not read the file.", details: error.localizedDescription))
          }
        }
      }
      return
    }
    DispatchQueue.global(qos: .userInitiated).async {
      let accessed = url.startAccessingSecurityScopedResource()
      defer {
        if accessed { url.stopAccessingSecurityScopedResource() }
      }
      var coordError: NSError?
      var readResult: Result<Data, Error> = .success(Data())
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
          readResult = .success(data)
        } catch {
          readResult = .failure(error)
        }
      }
      if let coordError {
        readResult = .failure(coordError)
      }
      DispatchQueue.main.async {
        switch readResult {
        case .success(let data):
          if mode == .openBinary {
            result?(FlutterStandardTypedData(bytes: data))
          } else if let text = String(data: data, encoding: .utf8) {
            result?(text)
          } else {
            result?(FlutterError(code: "IO_ERROR", message: "Selected file is not UTF-8 text.", details: nil))
          }
        case .failure(let error as NSError) where error.domain == "FirstDayBible" && error.code == 413:
          result?(FlutterError(code: "TOO_LARGE", message: "Backup file is too large.", details: nil))
        case .failure(let error):
          result?(FlutterError(code: "IO_ERROR", message: "Could not read backup file.", details: error.localizedDescription))
        }
      }
    }
  }

  /// Free bytes on the volume holding the app's files, or nil if unknown.
  private static func freeSpaceBytes() -> Int64? {
    let home = URL(fileURLWithPath: NSHomeDirectory())
    if let values = try? home.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]),
       let capacity = values.volumeAvailableCapacityForImportantUsage {
      return capacity
    }
    return nil
  }

  /// Moves a picked copy (made by the picker with asCopy) into
  /// Caches/imports, checking its size and the free space. The file is never
  /// read into memory.
  private static func moveIntoCache(_ url: URL, maxBytes: Int64) -> Result<(String, Int64), Error> {
    let fm = FileManager.default
    defer { try? fm.removeItem(at: url) }
    do {
      let attributes = try fm.attributesOfItem(atPath: url.path)
      let size = (attributes[.size] as? NSNumber)?.int64Value ?? 0
      if size > maxBytes {
        return .failure(NSError(domain: "FirstDayBible", code: 413, userInfo: nil))
      }
      guard let caches = fm.urls(for: .cachesDirectory, in: .userDomainMask).first else {
        return .failure(NSError(domain: "FirstDayBible", code: 500, userInfo: nil))
      }
      let dir = caches.appendingPathComponent("imports", isDirectory: true)
      // Earlier imports that were interrupted.
      try? fm.removeItem(at: dir)
      try fm.createDirectory(at: dir, withIntermediateDirectories: true)
      let target = dir.appendingPathComponent("import-\(UUID().uuidString).bin")
      do {
        try fm.moveItem(at: url, to: target)
      } catch {
        if let free = freeSpaceBytes(), free < size + spaceMarginBytes {
          return .failure(NSError(domain: "FirstDayBible", code: 507, userInfo: nil))
        }
        try fm.copyItem(at: url, to: target)
      }
      return .success((target.path, size))
    } catch {
      if let free = freeSpaceBytes(), free < spaceMarginBytes {
        return .failure(NSError(domain: "FirstDayBible", code: 507, userInfo: nil))
      }
      return .failure(error)
    }
  }
}

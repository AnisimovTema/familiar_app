import Flutter
import UIKit
import Security
import LocalAuthentication
import CryptoKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var pairingKeyBridge: PairingKeyBridge?
  private var pairingKeyChannel: FlutterMethodChannel?
  private var diagnosticChannel: FlutterMethodChannel?
  private var appearanceChannel: FlutterMethodChannel?
  private var localNotificationPermissionChannel: FlutterMethodChannel?
  private var localNotificationRequestId: String?
  private var localNotificationRequestCancelled = false
  private var diagnosticShareToken: UUID?
  private var diagnosticShareController: UIActivityViewController?
  private var diagnosticDismissObserver: DiagnosticShareDismissObserver?
  // A dismissed but not yet activity-completed file is not eligible for
  // stale cleanup in this process: an extension may still hold its URL.
  private var diagnosticRetainedDirectories = Set<String>()

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let diagnostics = engineBridge.pluginRegistry.registrar(forPlugin: "FamiliarDiagnosticShare") {
      let channel = FlutterMethodChannel(name: "tech.restoreinternet.familiar/diagnostic_share_v1", binaryMessenger: diagnostics.messenger())
      channel.setMethodCallHandler { [weak self] call, result in
        guard let self else { result(false); return }
        self.shareDiagnostic(call, result)
      }
      diagnosticChannel = channel
    }
    if Bundle.main.bundleIdentifier == "tech.restoreinternet.familiar.demo",
       let appearance = engineBridge.pluginRegistry.registrar(forPlugin: "FamiliarAppearancePreference") {
      let channel = FlutterMethodChannel(name: "tech.restoreinternet.familiar/appearance_preference_v1", binaryMessenger: appearance.messenger())
      channel.setMethodCallHandler { call, result in
        guard Thread.isMainThread else { result(FlutterError(code: "unavailable", message: nil, details: nil)); return }
        // One nonsecret app-private value only; no arbitrary key, suite or group.
        let key = "familiar.appearance.mode.v1"
        switch call.method {
        case "read":
          guard call.arguments == nil else { result(FlutterError(code: "invalid", message: nil, details: nil)); return }
          guard let value = UserDefaults.standard.object(forKey: key) else { result(nil); return }
          guard let mode = value as? String else { result(FlutterError(code: "invalid", message: nil, details: nil)); return }
          result(["system", "light", "dark"].contains(mode) ? mode : nil)
        case "write":
          guard let mode = call.arguments as? String, ["system", "light", "dark"].contains(mode) else { result(FlutterError(code: "invalid", message: nil, details: nil)); return }
          UserDefaults.standard.set(mode, forKey: key)
          // Accepted by platform API, not a crash-durability guarantee.
          result(true)
        default: result(FlutterMethodNotImplemented)
        }
      }
      appearanceChannel = channel
    }
    if Bundle.main.bundleIdentifier == "tech.restoreinternet.familiar.demo",
       let notifications = engineBridge.pluginRegistry.registrar(forPlugin: "FamiliarLocalNotificationPermission") {
      let channel = FlutterMethodChannel(name: "tech.restoreinternet.familiar/local_notification_permission_v1", binaryMessenger: notifications.messenger())
      channel.setMethodCallHandler { [weak self] call, result in
        guard let self else { result("unavailable"); return }
        self.localNotificationPermission(call, result)
      }
      localNotificationPermissionChannel = channel
    }
    guard let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "FamiliarPairingKeyBridge") else {
      return
    }
    let bridge = PairingKeyBridge()
    let channel = FlutterMethodChannel(
      name: "tech.restoreinternet.familiar/pairing_key_v1", binaryMessenger: registrar.messenger()
    )
    channel.setMethodCallHandler { [weak bridge] call, result in
      guard let bridge else { result(FlutterError(code: "unavailable", message: nil, details: nil)); return }
      bridge.handle(call, result)
    }
    pairingKeyBridge = bridge
    pairingKeyChannel = channel
  }
  private func localNotificationPermission(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    guard Thread.isMainThread else { result("unavailable"); return }
    let center = UNUserNotificationCenter.current()
    func category(_ settings: UNNotificationSettings) -> String {
      switch settings.authorizationStatus {
      case .notDetermined: return "notDetermined"
      case .denied: return "denied"
      case .authorized: return "authorized"
      case .provisional, .ephemeral: return "limited"
      @unknown default: return "unavailable"
      }
    }
    switch call.method {
    case "read":
      guard call.arguments == nil else { result("unavailable"); return }
      center.getNotificationSettings { settings in
        DispatchQueue.main.async { result(category(settings)) }
      }
    case "cancel":
      if let id = call.arguments as? String, localNotificationRequestId == id {
        localNotificationRequestCancelled = true
      }
      result(nil)
    case "request":
      guard let id = call.arguments as? String, id.utf8.count == 32,
            id.utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) }),
            localNotificationRequestId == nil, UIApplication.shared.applicationState == .active else { result("unavailable"); return }
      localNotificationRequestId = id
      localNotificationRequestCancelled = false
      center.getNotificationSettings { [weak self] settings in
        DispatchQueue.main.async {
          guard let self else { result("unavailable"); return }
          guard self.localNotificationRequestId == id else { result("unavailable"); return }
          guard !self.localNotificationRequestCancelled, UIApplication.shared.applicationState == .active else {
            self.localNotificationRequestId = nil; result("unavailable"); return
          }
          guard settings.authorizationStatus == .notDetermined else {
            self.localNotificationRequestId = nil; result(category(settings)); return
          }
          // Explicit app button only; no APNs registration, token or server.
          center.requestAuthorization(options: [.alert, .sound, .badge]) { _, error in
            center.getNotificationSettings { fresh in
              DispatchQueue.main.async {
                guard self.localNotificationRequestId == id else { result("unavailable"); return }
                let cancelled = self.localNotificationRequestCancelled
                self.localNotificationRequestId = nil
                result(error == nil && !cancelled ? category(fresh) : "unavailable")
              }
            }
          }
        }
      }
    default: result(FlutterMethodNotImplemented)
    }
  }
  private func shareDiagnostic(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    guard call.method == "share", let bytes = call.arguments as? FlutterStandardTypedData,
          !bytes.data.isEmpty, bytes.data.count <= 48 * 1024,
          Thread.isMainThread, diagnosticShareToken == nil, UIApplication.shared.applicationState == .active,
          let scenes = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
            .first(where: { $0.activationState == .foregroundActive }),
          let root = scenes.windows.first(where: { $0.isKeyWindow })?.rootViewController
    else { result(false); return }
    // A native sheet only. No configured receiver or networking.
    var presenter = root
    while let next = presenter.presentedViewController { presenter = next }
    func canPresent() -> Bool {
      guard UIApplication.shared.applicationState == .active,
            scenes.activationState == .foregroundActive,
            let window = presenter.viewIfLoaded?.window,
            window.isKeyWindow, window.windowScene === scenes,
            presenter.presentedViewController == nil
      else { return false }
      var current: UIViewController? = presenter
      while let controller = current {
        guard !controller.isBeingPresented, !controller.isBeingDismissed,
              controller.transitionCoordinator == nil
        else { return false }
        current = controller.presentingViewController ?? controller.parent
      }
      return true
    }
    guard canPresent() else { result(false); return }
    let fm = FileManager.default
    let reports = fm.temporaryDirectory.appendingPathComponent("familiar-diagnostic-reports-v1", isDirectory: true)
    let directory = reports.appendingPathComponent(UUID().uuidString, isDirectory: true)
    let file = directory.appendingPathComponent("familiar-diagnostics.json")
    do {
      try fm.createDirectory(at: reports, withIntermediateDirectories: true)
      let contents = try fm.contentsOfDirectory(at: reports, includingPropertiesForKeys: [.contentModificationDateKey, .isDirectoryKey, .isSymbolicLinkKey])
      for previous in contents {
        let v = try previous.resourceValues(forKeys: [.contentModificationDateKey, .isDirectoryKey, .isSymbolicLinkKey])
        if !diagnosticRetainedDirectories.contains(previous.standardizedFileURL.path),
           UUID(uuidString: previous.lastPathComponent) != nil, v.isDirectory == true, v.isSymbolicLink != true,
           let modified = v.contentModificationDate, Date().timeIntervalSince(modified) > 3600 {
          let targets = try fm.contentsOfDirectory(at: previous, includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey])
          if targets.count == 1, targets[0].lastPathComponent == "familiar-diagnostics.json" {
            let item = try targets[0].resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
            if item.isRegularFile == true, item.isSymbolicLink != true {
              try fm.removeItem(at: targets[0])
              try fm.removeItem(at: previous)
            }
          }
        }
      }
      guard try fm.contentsOfDirectory(at: reports, includingPropertiesForKeys: nil).count < 8 else {
        result(false); return
      }
      try fm.createDirectory(at: directory, withIntermediateDirectories: false)
      try bytes.data.write(to: file, options: [.atomic, .completeFileProtection])
    } catch {
      try? FileManager.default.removeItem(at: directory)
      result(false)
      return
    }
    guard canPresent() else {
      try? fm.removeItem(at: directory)
      result(false)
      return
    }
    let token = UUID()
    diagnosticShareToken = token
    let share = UIActivityViewController(activityItems: [file], applicationActivities: nil)
    if let popover = share.popoverPresentationController {
      popover.sourceView = presenter.view
      popover.sourceRect = CGRect(x: presenter.view.bounds.midX, y: presenter.view.bounds.midY, width: 1, height: 1)
    }
    // Retain the exact pending/active controller. UIKit may associate and
    // display it after returning from present(), with no rejection callback.
    diagnosticShareController = share
    diagnosticRetainedDirectories.insert(directory.standardizedFileURL.path)
    var reported = false
    var completed = false
    func report(_ accepted: Bool) {
      guard !reported else { return }
      reported = true
      result(accepted)
    }
    let release: () -> Void = { [weak self] in
      guard let self, self.diagnosticShareToken == token else { return }
      self.diagnosticShareToken = nil
      self.diagnosticShareController = nil
      self.diagnosticDismissObserver = nil
    }
    let finish: () -> Void = { [weak self] in
      guard !completed else { return }
      completed = true
      try? fm.removeItem(at: directory)
      self?.diagnosticRetainedDirectories.remove(directory.standardizedFileURL.path)
      release()
      report(true)
    }
    share.completionWithItemsHandler = { _, _, _, _ in
      if Thread.isMainThread { finish() }
      else { DispatchQueue.main.async(execute: finish) }
    }
    let dismissal = DiagnosticShareDismissObserver { [weak self, weak share] controller in
      guard let self, let share,
            self.diagnosticShareToken == token,
            self.diagnosticShareController === share,
            controller.presentedViewController === share
      else { return }
      // UIKit confirms the exact sheet was dismissed, but not that a
      // receiver has stopped reading. Permit retry, retaining only this
      // attempt's file until its activity completion or process restart.
      release()
      report(false)
    }
    diagnosticDismissObserver = dismissal
    share.presentationController?.delegate = dismissal
    presenter.present(share, animated: true) {
      report(true)
    }
    share.presentationController?.delegate = dismissal
    // A timeout only concludes the Dart request with an unconfirmed status.
    // It never concludes native presentation, frees its token or deletes
    // its file. A late successful presentation must retain exact bytes.
    DispatchQueue.main.asyncAfter(deadline: .now() + 10) {
      report(false)
    }
  }
}

private final class DiagnosticShareDismissObserver: NSObject, UIAdaptivePresentationControllerDelegate {
  private let dismissed: (UIPresentationController) -> Void
  init(_ dismissed: @escaping (UIPresentationController) -> Void) {
    self.dismissed = dismissed
  }
  func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
    dismissed(presentationController)
  }
}

// Off for every current build; requires review and a distinct authorized lab
// build before the first physical test. Not enabled by a Dart flag or app PIN.
private final class PairingKeyBridge {
  private static let enabled = false
  private let queue = DispatchQueue(label: "familiar.pairing.key.lab")
  private var busy = false
  private let prefix = Data("Assistessa/Familiar/Pairing/v1\u{0}".utf8)

  private struct Denied: Error {
    let code: String
    init(_ code: String) { self.code = code }
  }

  func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    guard Self.enabled, UIApplication.shared.applicationState == .active,
          SecureEnclave.isAvailable else {
      result(FlutterError(code: "unavailable", message: nil, details: nil)); return
    }
    guard !busy else {
      result(FlutterError(code: "busy", message: nil, details: nil)); return
    }
    do {
      guard let args = call.arguments as? [String: Any],
            let alias = args["alias"] as? String, alias.utf8.count == 52,
            alias.range(of: "^familiar\\.pairing\\.v1\\.[a-f0-9]{32}$", options: .regularExpression) != nil
      else { throw Denied("invalid") }
      let expectedFields: Set<String>
      switch call.method {
      case "create": expectedFields = ["alias"]
      case "publicKey", "delete": expectedFields = ["alias", "expected_fingerprint"]
      case "sign": expectedFields = ["alias", "expected_fingerprint", "payload"]
      default: throw Denied("invalid")
      }
      guard Set(args.keys) == expectedFields else { throw Denied("invalid") }
      let expected = args["expected_fingerprint"] as? String
      if call.method != "create" {
        guard let expected, expected.utf8.count == 64, expected.range(of: "^[a-f0-9]{64}$", options: .regularExpression) != nil
        else { throw Denied("invalid") }
      }
      var payload = Data()
      if call.method == "sign" {
        guard let typed = args["payload"] as? FlutterStandardTypedData,
              typed.data.count > prefix.count, typed.data.count <= 2048,
              typed.data.starts(with: prefix) else { throw Denied("invalid") }
        payload = typed.data
      }
      let approvedPayload = payload
      let context = LAContext()
      context.localizedFallbackTitle = ""
      context.touchIDAuthenticationAllowableReuseDuration = 0
      var error: NSError?
      guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error)
      else { throw Denied("unavailable") }
      busy = true
      let method = call.method
      let reason: String
      switch method {
      case "create": reason = "Create a hardware-protected Familiar pairing key"
      case "delete": reason = "Delete the selected Familiar pairing key"
      case "sign": reason = "Authorize this Familiar pairing signature"
      default: reason = "Access the selected Familiar pairing public key"
      }
      context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: reason) { [weak self] accepted, _ in
        DispatchQueue.main.async {
          guard let self else {
            context.invalidate()
            result(FlutterError(code: "cancelled", message: nil, details: nil)); return
          }
          guard accepted, UIApplication.shared.applicationState == .active else {
            context.invalidate()
            self.busy = false
            result(FlutterError(code: "cancelled", message: nil, details: nil)); return
          }
          self.queue.async {
            let response: Any
            do {
              response = try self.perform(method, alias, expected, approvedPayload, context)
            } catch let denial as Denied {
              response = FlutterError(code: denial.code, message: nil, details: nil)
            } catch {
              response = FlutterError(code: "unavailable", message: nil, details: nil)
            }
            context.invalidate()
            DispatchQueue.main.async {
              self.busy = false
              // A stale UI must never receive key data after backgrounding.
              guard UIApplication.shared.applicationState == .active else {
                result(FlutterError(code: "cancelled", message: nil, details: nil)); return
              }
              result(response)
            }
          }
        }
      }
    } catch let denial as Denied {
      result(FlutterError(code: denial.code, message: nil, details: nil))
    } catch {
      result(FlutterError(code: "unavailable", message: nil, details: nil))
    }
  }

  private func query(_ alias: String, _ context: LAContext) -> [String: Any] {
    return [
      kSecClass as String: kSecClassKey,
      kSecAttrApplicationTag as String: Data(alias.utf8),
      kSecAttrKeyType as String: kSecAttrKeyTypeECSECPrimeRandom,
      kSecAttrKeyClass as String: kSecAttrKeyClassPrivate,
      kSecAttrTokenID as String: kSecAttrTokenIDSecureEnclave,
      kSecUseAuthenticationContext as String: context
    ]
  }

  private func lookup(_ alias: String, _ context: LAContext) throws -> SecKey? {
    var attributes = query(alias, context)
    attributes[kSecReturnRef as String] = true
    attributes[kSecMatchLimit as String] = kSecMatchLimitAll
    var ref: CFTypeRef?
    let status = SecItemCopyMatching(attributes as CFDictionary, &ref)
    if status == errSecItemNotFound { return nil }
    guard status == errSecSuccess, let matches = ref as? [AnyObject], matches.count == 1,
          CFGetTypeID(matches[0]) == SecKeyGetTypeID()
    else { throw Denied("unavailable") }
    // The checked CF type is SecKey; only its public counterpart is exported.
    return (matches[0] as! SecKey)
  }

  private func spki(_ key: SecKey) throws -> Data {
    guard let attrs = SecKeyCopyAttributes(key) as? [String: Any],
          attrs[kSecAttrTokenID as String] as? String == kSecAttrTokenIDSecureEnclave as String,
          attrs[kSecAttrKeySizeInBits as String] as? Int == 256,
          let pub = SecKeyCopyPublicKey(key),
          let raw = SecKeyCopyExternalRepresentation(pub, nil) as Data?,
          raw.count == 65, raw.first == 0x04
    else { throw Denied("unavailable") }
    // Standard DER SubjectPublicKeyInfo header for id-ecPublicKey + prime256v1.
    // SecKey supplies the X9.63 point; no private key export or EC arithmetic.
    return Data([0x30,0x59,0x30,0x13,0x06,0x07,0x2a,0x86,0x48,0xce,0x3d,0x02,0x01,
                 0x06,0x08,0x2a,0x86,0x48,0xce,0x3d,0x03,0x01,0x07,0x03,0x42,0x00]) + raw
  }

  private func checked(_ key: SecKey, _ expected: String?) throws -> Data {
    let der = try spki(key)
    let digest = SHA256.hash(data: der).map { String(format: "%02x", $0) }.joined()
    if let expected, digest != expected { throw Denied("mismatch") }
    return der
  }

  private func deleteExact(_ key: SecKey, _ alias: String, _ context: LAContext) throws {
    guard let attrs = SecKeyCopyAttributes(key) as? [String: Any],
          let label = attrs[kSecAttrApplicationLabel as String] as? Data, !label.isEmpty
    else { throw Denied("unavailable") }
    var exact = query(alias, context)
    exact[kSecAttrApplicationLabel as String] = label
    guard SecItemDelete(exact as CFDictionary) == errSecSuccess
    else { throw Denied("unavailable") }
  }

  private func publicResult(_ alias: String, _ der: Data) -> [String: Any] {
    return ["alias": alias, "public_spki_der": FlutterStandardTypedData(bytes: der)]
  }

  private func perform(_ method: String, _ alias: String, _ expected: String?,
                       _ payload: Data, _ context: LAContext) throws -> [String: Any] {
    let existing = try lookup(alias, context)
    if method == "create" {
      guard existing == nil else { throw Denied("exists") }
      guard let access = SecAccessControlCreateWithFlags(nil, kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly,
        [.privateKeyUsage, .biometryCurrentSet], nil)
      else { throw Denied("unavailable") }
      let attributes: [String: Any] = [
        kSecAttrKeyType as String: kSecAttrKeyTypeECSECPrimeRandom,
        kSecAttrKeySizeInBits as String: 256,
        kSecAttrTokenID as String: kSecAttrTokenIDSecureEnclave,
        kSecPrivateKeyAttrs as String: [
          kSecAttrIsPermanent as String: true,
          kSecAttrApplicationTag as String: Data(alias.utf8),
          kSecAttrAccessControl as String: access
        ]
      ]
      guard let key = SecKeyCreateRandomKey(attributes as CFDictionary, nil)
      else { throw Denied("unavailable") }
      do {
        let der = try checked(key, nil)
        guard let persisted = try lookup(alias, context), try checked(persisted, nil) == der
        else { throw Denied("unavailable") }
        return publicResult(alias, der)
      }
      catch {
        // Only this just-created alias is cleaned up; never replace an old key.
        try? deleteExact(key, alias, context)
        throw error
      }
    }
    guard let key = existing else { throw Denied("missing") }
    let der = try checked(key, expected)
    switch method {
    case "publicKey": return publicResult(alias, der)
    case "delete":
      try deleteExact(key, alias, context)
      return ["alias": alias, "deleted": true]
    case "sign":
      let alg = SecKeyAlgorithm.ecdsaSignatureMessageX962SHA256
      guard SecKeyIsAlgorithmSupported(key, .sign, alg),
            let signature = SecKeyCreateSignature(key, alg, payload as CFData, nil) as Data?,
            (8...72).contains(signature.count)
      else { throw Denied("denied") }
      var result = publicResult(alias, der)
      result["signature_der"] = FlutterStandardTypedData(bytes: signature)
      return result
    default: throw Denied("invalid")
    }
  }
}

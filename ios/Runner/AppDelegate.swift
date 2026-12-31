import Flutter
import UIKit
import Security
import LocalAuthentication
import CryptoKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var pairingKeyBridge: PairingKeyBridge?
  private var pairingKeyChannel: FlutterMethodChannel?
  private var diagnosticChannel: FlutterMethodChannel?
  private var diagnosticSharing = false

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
  private func shareDiagnostic(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    guard call.method == "share", let bytes = call.arguments as? FlutterStandardTypedData,
          !bytes.data.isEmpty, bytes.data.count <= 48 * 1024,
          !diagnosticSharing, UIApplication.shared.applicationState == .active,
          let scenes = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
            .first(where: { $0.activationState == .foregroundActive }),
          let root = scenes.windows.first(where: { $0.isKeyWindow })?.rootViewController
    else { result(false); return }
    // A native sheet only. No configured receiver or networking.
    var presenter = root
    while let next = presenter.presentedViewController { presenter = next }
    let fm = FileManager.default
    let reports = fm.temporaryDirectory.appendingPathComponent("familiar-diagnostic-reports-v1", isDirectory: true)
    let directory = reports.appendingPathComponent(UUID().uuidString, isDirectory: true)
    let file = directory.appendingPathComponent("familiar-diagnostics.json")
    do {
      try fm.createDirectory(at: reports, withIntermediateDirectories: true)
      let contents = try fm.contentsOfDirectory(at: reports, includingPropertiesForKeys: [.contentModificationDateKey, .isDirectoryKey, .isSymbolicLinkKey])
      for previous in contents {
        let v = try previous.resourceValues(forKeys: [.contentModificationDateKey, .isDirectoryKey, .isSymbolicLinkKey])
        if UUID(uuidString: previous.lastPathComponent) != nil, v.isDirectory == true, v.isSymbolicLink != true,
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
    diagnosticSharing = true
    let share = UIActivityViewController(activityItems: [file], applicationActivities: nil)
    if let popover = share.popoverPresentationController {
      popover.sourceView = presenter.view
      popover.sourceRect = CGRect(x: presenter.view.bounds.midX, y: presenter.view.bounds.midY, width: 1, height: 1)
    }
    share.completionWithItemsHandler = { [weak self] _, _, _, _ in
      try? FileManager.default.removeItem(at: directory)
      self?.diagnosticSharing = false
    }
    presenter.present(share, animated: true)
    result(true)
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

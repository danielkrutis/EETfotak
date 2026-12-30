import Flutter
import Security
import UIKit

/// Nativní podepisování pro EET 2.0 (protějšek MainActivity.kt na Androidu).
///
/// Pokladní certifikát (.p12) se načte přes Security.framework (SecPKCS12Import)
/// a podpis RSA-SHA256 (PKCS#1 v1.5) se spočítá zde. Privátní klíč nikdy
/// neopouští nativní vrstvu a nikam se neposílá.
@main
@objc class AppDelegate: FlutterAppDelegate {
  private let queue = DispatchQueue(label: "cz.eetfotak.signer")

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)
    if let controller = window?.rootViewController as? FlutterViewController {
      let channel = FlutterMethodChannel(
        name: "cz.eetfotak/signer", binaryMessenger: controller.binaryMessenger)
      channel.setMethodCallHandler { [weak self] call, result in
        self?.handle(call, result: result)
      }
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard let args = call.arguments as? [String: Any],
      let path = args["path"] as? String
    else {
      result(FlutterError(code: "ARGUMENT", message: "Chybí cesta k certifikátu", details: nil))
      return
    }
    let password = args["password"] as? String ?? ""
    queue.async {
      let reply: Any
      do {
        let (key, cert) = try Self.loadP12(path: path, password: password)
        switch call.method {
        case "info":
          // Subjekt, vydavatele a platnost přečte Dart z DER (iOS nemá veřejné API).
          reply = ["certificate": FlutterStandardTypedData(bytes: SecCertificateCopyData(cert) as Data)]
        case "sign":
          guard let data = (args["data"] as? FlutterStandardTypedData)?.data else {
            throw SignerError.sign("Chybí data k podpisu")
          }
          var error: Unmanaged<CFError>?
          guard
            let sig = SecKeyCreateSignature(
              key, .rsaSignatureMessagePKCS1v15SHA256, data as CFData, &error) as Data?
          else {
            throw SignerError.sign(error?.takeRetainedValue().localizedDescription ?? "podpis selhal")
          }
          reply = FlutterStandardTypedData(bytes: sig)
        default:
          DispatchQueue.main.async { result(FlutterMethodNotImplemented) }
          return
        }
      } catch SignerError.load(let m) {
        DispatchQueue.main.async { result(FlutterError(code: "P12_LOAD", message: m, details: nil)) }
        return
      } catch {
        DispatchQueue.main.async {
          result(FlutterError(code: "SIGN", message: "\(error)", details: nil))
        }
        return
      }
      DispatchQueue.main.async { result(reply) }
    }
  }

  private enum SignerError: Error {
    case load(String)
    case sign(String)
  }

  private static func loadP12(path: String, password: String) throws -> (SecKey, SecCertificate) {
    guard let data = FileManager.default.contents(atPath: path) else {
      throw SignerError.load("Soubor certifikátu nelze přečíst")
    }
    var items: CFArray?
    let status = SecPKCS12Import(
      data as CFData, [kSecImportExportPassphrase as String: password] as CFDictionary, &items)
    guard status == errSecSuccess,
      let first = (items as? [[String: Any]])?.first,
      let identityRef = first[kSecImportItemIdentity as String]
    else {
      throw SignerError.load(status == errSecAuthFailed ? "Špatné heslo" : "Chyba \(status)")
    }
    let identity = identityRef as! SecIdentity
    var key: SecKey?
    var cert: SecCertificate?
    guard SecIdentityCopyPrivateKey(identity, &key) == errSecSuccess, let k = key,
      SecIdentityCopyCertificate(identity, &cert) == errSecSuccess, let c = cert
    else {
      throw SignerError.load("Soubor neobsahuje privátní klíč")
    }
    return (k, c)
  }
}

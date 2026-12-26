import Foundation
import Security

public let helperServiceName = "local.brisa.helper"
public let appIdentifier = "local.brisa.mac"

@objc public protocol BrisaHelperProtocol {
    /// Debe repetirse cada segundo: es también el latido.
    func setFan(rpm: Double, reply: @escaping @Sendable (Int) -> Void)
    func releaseFan(reply: @escaping @Sendable (Int) -> Void)
}

/// Requisito de firma del otro extremo: mismo equipo de desarrollo e identificador esperado.
public func peerRequirement(identifier: String) -> String? {
    var code: SecCode?
    var staticCode: SecStaticCode?
    var info: CFDictionary?
    guard SecCodeCopySelf([], &code) == errSecSuccess, let code,
          SecCodeCopyStaticCode(code, [], &staticCode) == errSecSuccess, let staticCode,
          SecCodeCopySigningInformation(staticCode, SecCSFlags(rawValue: kSecCSSigningInformation), &info) == errSecSuccess,
          let team = (info as? [String: Any])?[kSecCodeInfoTeamIdentifier as String] as? String
    else { return nil }
    return "identifier \"\(identifier)\" and anchor apple generic and certificate leaf[subject.OU] = \"\(team)\""
}

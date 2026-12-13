import Foundation
import Security
import CryptoKit

/// A Mac-generated pairing code binds the app token to one IP, port, and certificate.
/// No system-wide trust changes. Normal HTTPS endpoints still use Apple's default trust.
public struct LocalPairing: Sendable {
    public let server: String
    let host: String
    let port: Int
    let fingerprint: Data
    let token: String

    public init?(_ input: String) {
        let fields = input.components(separatedBy: "|")
        guard fields.count == 5, fields[0] == "bernard1",
              let port = Int(fields[2]), port == 8000,
              let digest = Data(base64Encoded: fields[3]), digest.count == 32,
              fields[4].utf8.count >= 32, !fields[4].hasPrefix("sk-"),
              fields[4].utf8.allSatisfy({ (33...126).contains($0) }) else { return nil }
        let octets = fields[1].components(separatedBy: ".").compactMap { UInt8($0) }
        guard octets.count == 4, fields[1] == octets.map(String.init).joined(separator: "."),
              octets[0] == 10 || (octets[0] == 172 && (16...31).contains(octets[1])) ||
                (octets[0] == 192 && octets[1] == 168) else { return nil }
        self.port = port
        host = fields[1]
        server = "https://\(host):\(port)"
        fingerprint = digest
        token = fields[4]
    }
}

final class ServerTrust: NSObject, URLSessionTaskDelegate {
    let pairing: LocalPairing?
    init(_ pairing: LocalPairing?) { self.pairing = pairing }

    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }

    func urlSession(_ session: URLSession, didReceive challenge: URLAuthenticationChallenge,
                    completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        guard let pairing else { return completionHandler(.performDefaultHandling, nil) }
        let space = challenge.protectionSpace
        guard space.authenticationMethod == NSURLAuthenticationMethodServerTrust,
              space.host == pairing.host, space.port == pairing.port,
              let trust = space.serverTrust,
              let leaf = (SecTrustCopyCertificateChain(trust) as? [SecCertificate])?.first,
              Data(SHA256.hash(data: SecCertificateCopyData(leaf) as Data)) == pairing.fingerprint,
              SecTrustSetPolicies(trust, SecPolicyCreateSSL(true, pairing.host as CFString)) == errSecSuccess,
              SecTrustSetAnchorCertificates(trust, [leaf] as CFArray) == errSecSuccess,
              SecTrustSetAnchorCertificatesOnly(trust, true) == errSecSuccess,
              SecTrustEvaluateWithError(trust, nil) else {
            return completionHandler(.cancelAuthenticationChallenge, nil)
        }
        completionHandler(.useCredential, URLCredential(trust: trust))
    }
}

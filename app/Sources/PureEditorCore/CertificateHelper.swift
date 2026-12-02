import Foundation
import Security

public enum CertificateDecodeResult: Sendable, Equatable {
    case pemText(String)
    case derCertificate(pemText: String)
    case unsupportedBinary
}

public enum CertificateHelper {
    /// Checks whether raw certificate/key data is DER-encoded binary rather than PEM text.
    public static func isLikelyDERBinary(_ data: Data) -> Bool {
        guard !data.isEmpty else { return false }

        // If valid UTF-8 containing a PEM boundary, it is definitely PEM text.
        if let utf8 = String(data: data, encoding: .utf8),
           utf8.contains("-----BEGIN ") {
            return false
        }

        // Authoritative check for DER-encoded X.509 certificate.
        if SecCertificateCreateWithData(nil, data as CFData) != nil {
            return true
        }

        // ASN.1 DER SEQUENCE tag (0x30) + non-UTF8 or NUL byte indicates binary DER.
        if data.first == 0x30 {
            if data.contains(0x00) || String(data: data, encoding: .utf8) == nil {
                return true
            }
        }

        return false
    }

    /// Converts DER-encoded X.509 certificate bytes into standard 64-column PEM text.
    public static func convertDERCertificateToPEM(_ data: Data) -> String? {
        guard SecCertificateCreateWithData(nil, data as CFData) != nil else {
            return nil
        }
        let base64 = data.base64EncodedString(options: [.lineLength64Characters, .endLineWithLineFeed])
        return "-----BEGIN CERTIFICATE-----\n\(base64)\n-----END CERTIFICATE-----\n"
    }

    /// Decodes a certificate/key file safely, distinguishing PEM text, DER X.509 certificates, and other binary data.
    public static func decodeCertificateData(_ data: Data) -> CertificateDecodeResult {
        if let pem = convertDERCertificateToPEM(data) {
            return .derCertificate(pemText: pem)
        }
        if isLikelyDERBinary(data) {
            return .unsupportedBinary
        }
        let decoded = String(data: data, encoding: .utf8)
            ?? String(data: data, encoding: .utf16)
            ?? String(decoding: data, as: UTF8.self)
        return .pemText(decoded)
    }
}

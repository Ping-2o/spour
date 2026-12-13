// Web player: the crypto the native side and the page share (WebPlayer.h). Everything crossing
// between them is sealed with AES-GCM under a key derived from the session secret, so a link alone
// never carries the key, and the page can only read what the phone sent it.
//
// Recovered from Chroma's SGWebPlayerCrypto (Swift, CryptoKit):
//   - randomSecret makes 16 bytes with SecRandomCopyBytes.
//   - the key is SHA256("chroma-live-key:" + secret), 32 bytes for AES-256-GCM.
//   - the associated data is "chroma-live:" + base64URL(SHA256("chroma-live:" + secret)[0..12])
//     + ":" + kind, so a blob sealed for one kind ("live", "command", "state"...) does not open as
//     another.
//   - liveIdentifier is base64URL(SHA256("chroma-live-id:" + data)[0..12]): a name for the session
//     the page may show, which cannot be turned back into the secret.
//   - base64URL is standard base64 with "+" -> "-", "/" -> "_" and the padding dropped.
import CryptoKit
import Foundation
import Security

@objc(SGWebPlayerCrypto)
public final class SGWebPlayerCrypto: NSObject {

    @objc public static func randomSecret() -> Data? {
        var bytes = [UInt8](repeating: 0, count: 16)
        let status = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        guard status == errSecSuccess else { return nil }
        return Data(bytes)
    }

    @objc public static func base64URL(_ data: Data) -> String {
        var text = data.base64EncodedString()
        text = text.replacingOccurrences(of: "+", with: "-")
        text = text.replacingOccurrences(of: "/", with: "_")
        while text.hasSuffix("=") { text.removeLast() }
        return text
    }

    private static func unbase64URL(_ text: String) -> Data? {
        var padded = text.replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        while padded.count % 4 != 0 { padded += "=" }
        return Data(base64Encoded: padded)
    }

    private static func head(_ digest: SHA256.Digest) -> Data {
        Data(digest.prefix(12))
    }

    private static func key(_ secret: Data) -> SymmetricKey {
        let digest = SHA256.hash(data: Data("chroma-live-key:".utf8) + secret)
        return SymmetricKey(data: Data(digest))
    }

    // The associated data: names the session and what the blob is for.
    private static func context(_ secret: Data, _ kind: String) -> Data {
        let name = base64URL(head(SHA256.hash(data: Data("chroma-live:".utf8) + secret)))
        return Data("chroma-live:\(name):\(kind)".utf8)
    }

    @objc public static func liveIdentifier(_ data: Data) -> String {
        base64URL(head(SHA256.hash(data: Data("chroma-live-id:".utf8) + data)))
    }

    @objc(sealData:secret:kind:)
    public static func seal(_ data: Data, secret: Data, kind: String) -> String? {
        do {
            let box = try AES.GCM.seal(data, using: key(secret), authenticating: context(secret, kind))
            guard let combined = box.combined else { return nil }
            return base64URL(combined)
        } catch {
            return nil
        }
    }

    @objc(openBlob:secret:kind:)
    public static func open(_ blob: String, secret: Data, kind: String) -> Data? {
        guard let combined = unbase64URL(blob),
              let box = try? AES.GCM.SealedBox(combined: combined) else { return nil }
        return try? AES.GCM.open(box, using: key(secret), authenticating: context(secret, kind))
    }
}

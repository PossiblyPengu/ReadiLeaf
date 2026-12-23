import Foundation
#if canImport(CommonCrypto)
import CommonCrypto
#endif
#if canImport(CryptoKit)
import CryptoKit
#endif

/// Quest Log's passphrase makes two keys: the sign-in token its server is shown (PBKDF2, its own salt, hex) and
/// the key its chat's AES-GCM uses (PBKDF2, another salt). The passphrase itself never leaves this phone.
///
/// The recipe is the same as Quest Log's `deriveAuthToken` / `deriveChatKey` (`src/js/utils.js`, `src/js/chat.js`),
/// BookMaster's old `secretChat.ts` and its `scripts/auth-token.mjs`, because a message written on either side has
/// to open on the other. `BMQuestLogCrypto.selfTest` holds Quest Log's known answers.
enum BMQuestLogCrypto {
    static let authSalt = "quest-log-auth-v1"
    static let chatSalt = "quest-log-chat-salt-v1"
    static let iterations = 100_000
    static let keyBytes = 32
    static let ivBytes = 12

    /// What Quest Log is shown instead of the passphrase, in hex.
    static func authToken(_ passphrase: String) -> String {
        let bytes = pbkdf2(passphrase, salt: authSalt)
        return bytes.map { String(format: "%02x", $0) }.joined()
    }

    /// The key that opens Quest Log's chat, as bytes (`BMQuestLogCrypto.chatKeyHex` for a check).
    static func chatKey(_ passphrase: String) -> Data {
        Data(pbkdf2(passphrase, salt: chatSalt))
    }

    static func chatKeyHex(_ passphrase: String) -> String {
        chatKey(passphrase).map { String(format: "%02x", $0) }.joined()
    }

    /// The plaintext sealed with a fresh 12-byte IV; base64, as WebCrypto's AES-GCM gives it.
    static func encrypt(_ plaintext: String, key: Data) throws -> (ciphertext: String, iv: String) {
        #if canImport(CryptoKit)
        let sealed = try AES.GCM.seal(Data(plaintext.utf8), using: SymmetricKey(data: key), nonce: AES.GCM.Nonce())
        let iv = sealed.nonce.withUnsafeBytes { Data($0) }
        let cipher = sealed.ciphertext + sealed.tag
        return (cipher.base64EncodedString(), iv.base64EncodedString())
        #else
        throw BMQuestLogCryptoError.unavailable
        #endif
    }

    /// The text, or nil when this key does not open it (or the ciphertext is not this room's).
    static func decrypt(_ ciphertext: String, iv: String, key: Data) -> String? {
        #if canImport(CryptoKit)
        guard let ivData = Data(base64Encoded: iv), ivData.count == ivBytes,
              let combined = Data(base64Encoded: ciphertext), combined.count >= 16 else { return nil }
        let body = combined.prefix(combined.count - 16)
        let tag = combined.suffix(16)
        do {
            let box = try AES.GCM.SealedBox(nonce: AES.GCM.Nonce(data: ivData), ciphertext: body, tag: tag)
            let opened = try AES.GCM.open(box, using: SymmetricKey(data: key))
            return String(data: opened, encoding: .utf8)
        } catch {
            return nil
        }
        #else
        return nil
        #endif
    }

    /// Quest Log's own answers, so a drift from its recipe is caught off the phone.
    static func selfTest() -> Bool {
        authToken("open sesame ✨")
            == "c2834e97ebc29b53220ada973bc91961897df59fc339b9bc8709c29dbe17e949"
            && authToken("pass") == "4926a8ec0a3bc5f3b381a2f8d593648ff025f9f4a0b9944e110f63e4f0bc46ba"
            && chatKeyHex("open sesame ✨")
            == "9b86e93e1221e5cb8ee6e54b5514b566a6493daae03fe56eecf6a57c47c6d6eb"
    }

    private static func pbkdf2(_ passphrase: String, salt: String) -> [UInt8] {
        #if canImport(CommonCrypto)
        let passwordData = Data(passphrase.utf8)
        let saltData = Data(salt.utf8)
        var derived = [UInt8](repeating: 0, count: keyBytes)
        let status: Int32 = passwordData.withUnsafeBytes { rawPassword -> Int32 in
            let password = rawPassword.bindMemory(to: Int8.self).baseAddress
            return saltData.withUnsafeBytes { rawSalt -> Int32 in
                let salt = rawSalt.bindMemory(to: UInt8.self).baseAddress
                return derived.withUnsafeMutableBufferPointer { out in
                    CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), password, passwordData.count,
                                         salt, saltData.count,
                                         CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
                                         UInt32(iterations), out.baseAddress, keyBytes)
                }
            }
        }
        return status == kCCSuccess ? derived : []
        #else
        return purePBKDF2(password: Array(passphrase.utf8), salt: Array(salt.utf8),
                          iterations: iterations, keyLength: keyBytes)
        #endif
    }
}

enum BMQuestLogCryptoError: Error {
    case unavailable
}

#if !canImport(CommonCrypto)
// Linux (the logic checks): PBKDF2-HMAC-SHA256, written out so the known answers can be checked there too.
extension BMQuestLogCrypto {
    private static let k: [UInt32] = [
        0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
        0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
        0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
        0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
        0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
        0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
        0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
        0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
    ]

    private static func rotate(_ value: UInt32, _ count: UInt32) -> UInt32 {
        (value >> count) | (value << (32 - count))
    }

    private static func sha256(_ message: [UInt8]) -> [UInt8] {
        var hash: [UInt32] = [0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a,
                              0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19]
        var data = message
        let bitLength = UInt64(message.count) * 8
        data.append(0x80)
        while data.count % 64 != 56 { data.append(0) }
        for shift in stride(from: 56, through: 0, by: -8) {
            data.append(UInt8((bitLength >> UInt64(shift)) & 0xff))
        }
        var w = [UInt32](repeating: 0, count: 64)
        var chunk = 0
        while chunk < data.count {
            for i in 0..<16 {
                let j = chunk + i * 4
                w[i] = (UInt32(data[j]) << 24) | (UInt32(data[j + 1]) << 16)
                    | (UInt32(data[j + 2]) << 8) | UInt32(data[j + 3])
            }
            for i in 16..<64 {
                let s0 = rotate(w[i - 15], 7) ^ rotate(w[i - 15], 18) ^ (w[i - 15] >> 3)
                let s1 = rotate(w[i - 2], 17) ^ rotate(w[i - 2], 19) ^ (w[i - 2] >> 10)
                w[i] = w[i - 16] &+ s0 &+ w[i - 7] &+ s1
            }
            var a = hash[0], b = hash[1], c = hash[2], d = hash[3]
            var e = hash[4], f = hash[5], g = hash[6], h = hash[7]
            for i in 0..<64 {
                let s1 = rotate(e, 6) ^ rotate(e, 11) ^ rotate(e, 25)
                let ch = (e & f) ^ ((~e) & g)
                let temp1 = h &+ s1 &+ ch &+ k[i] &+ w[i]
                let s0 = rotate(a, 2) ^ rotate(a, 13) ^ rotate(a, 22)
                let maj = (a & b) ^ (a & c) ^ (b & c)
                let temp2 = s0 &+ maj
                h = g; g = f; f = e; e = d &+ temp1
                d = c; c = b; b = a; a = temp1 &+ temp2
            }
            hash[0] = hash[0] &+ a; hash[1] = hash[1] &+ b
            hash[2] = hash[2] &+ c; hash[3] = hash[3] &+ d
            hash[4] = hash[4] &+ e; hash[5] = hash[5] &+ f
            hash[6] = hash[6] &+ g; hash[7] = hash[7] &+ h
            chunk += 64
        }
        var out: [UInt8] = []
        out.reserveCapacity(32)
        for value in hash {
            out.append(UInt8((value >> 24) & 0xff))
            out.append(UInt8((value >> 16) & 0xff))
            out.append(UInt8((value >> 8) & 0xff))
            out.append(UInt8(value & 0xff))
        }
        return out
    }

    private static func hmac(_ key: [UInt8], _ message: [UInt8]) -> [UInt8] {
        var block = [UInt8](repeating: 0, count: 64)
        if key.count > 64 {
            let hashed = sha256(key)
            for i in 0..<hashed.count { block[i] = hashed[i] }
        } else {
            for i in 0..<key.count { block[i] = key[i] }
        }
        var inner = [UInt8](repeating: 0, count: 64 + message.count)
        for i in 0..<64 { inner[i] = block[i] ^ 0x36 }
        for i in 0..<message.count { inner[64 + i] = message[i] }
        let innerHash = sha256(inner)
        var outer = [UInt8](repeating: 0, count: 64 + 32)
        for i in 0..<64 { outer[i] = block[i] ^ 0x5c }
        for i in 0..<32 { outer[64 + i] = innerHash[i] }
        return sha256(outer)
    }

    fileprivate static func purePBKDF2(password: [UInt8], salt: [UInt8], iterations: Int,
                                       keyLength: Int) -> [UInt8] {
        var out: [UInt8] = []
        var block: UInt32 = 1
        while out.count < keyLength {
            var input = salt
            input.append(UInt8((block >> 24) & 0xff))
            input.append(UInt8((block >> 16) & 0xff))
            input.append(UInt8((block >> 8) & 0xff))
            input.append(UInt8(block & 0xff))
            var u = hmac(password, input)
            var t = u
            if iterations > 1 {
                for _ in 2...iterations {
                    u = hmac(password, u)
                    for i in 0..<t.count { t[i] ^= u[i] }
                }
            }
            out.append(contentsOf: t)
            block += 1
        }
        return Array(out.prefix(keyLength))
    }
}
#endif

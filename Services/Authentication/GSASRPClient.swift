import Foundation
import CommonCrypto
import Security

/// Stored authenticated session payload persisted strictly inside the iOS Keychain.
/// Never log `idmsToken`, `sessionKeyBase64`, or `adsid`.
public struct GSAAuthSession: Codable, Equatable, Sendable {
    public let appleID: String
    public let adsid: String
    public let idmsToken: String
    public let sessionKeyBase64: String?
    public let authenticatedAt: Date

    public init(
        appleID: String,
        adsid: String,
        idmsToken: String,
        sessionKeyBase64: String? = nil,
        authenticatedAt: Date = Date()
    ) {
        self.appleID = appleID
        self.adsid = adsid
        self.idmsToken = idmsToken
        self.sessionKeyBase64 = sessionKeyBase64
        self.authenticatedAt = authenticatedAt
    }

    public var identityTokenHeader: String {
        Data("\(adsid):\(idmsToken)".utf8).base64EncodedString()
    }
}

public enum GSAAuthResult: Sendable {
    case authenticated(GSAAuthSession)
    case twoFactorRequired(pendingSession: GSAAuthSession, anisette: AnisetteData)
}

/// Apple GrandSlam (GSA) SRP-6a authentication client.
/// - 2048-bit modular arithmetic (`modExp`, `addMod`, `subMod`, `mulMod`, `pad 256 bytes big-endian`)
///   runs in the C `__uint128_t` / Montgomery core (`Core/Crypto/srp_bigint.c`) via Bridging Header.
/// - SHA-256, PBKDF2-HMAC-SHA256 (`s2k` & `s2k_fo`), HMAC-SHA256, and AES-256-CBC (`spd`)
///   run via Apple's native `CommonCrypto`.
/// - Secrets (passwords, proofs, session keys, Anisette headers) are NEVER logged.
public final class GSASRPClient: Sendable {
    /// RFC 5054 2048-bit safe prime `N` (exact 256 bytes big-endian).
    public static let rfc5054PrimeHex =
        "AC6BDB41324A9A9BF166DE5E1389582FAF72B6651987EE07FC3192943DB56050" +
        "A37329CBB4A099ED8193E0757767A13DD52312AB4B03310DCD7F48A9DA04FD50" +
        "E8083969EDB767B0CF6095179A163AB3661A05FBD5FAAAE82918A9962F0B93B8" +
        "55F97993EC975EEAA80D740ADBF4FF747359D041D5C33EA71D281E446B14773B" +
        "CA97B43A23FB801676BD207A436C6481F1D2B9078717461A5B9D32E688F87748" +
        "544523B524B0D57D5EA77A2775D2ECFA032CFBDBF52FB3786160279004E57AE6" +
        "AF874E7303CE53299CCC041C7BC308D82A5698F3A8D0C38271AE35F8E9DBFBB6" +
        "94B5C803D89F7AE435DE236D525F54759B65E372FCD68EF20FA7111F9E4AFF73"

    public static let groupLengthBytes = Int(SRP_GROUP_BYTES) // 256
    public static let generatorByte: UInt8 = 2
    public static let clientInfoHeader = "<MacBookPro18,3> <macOS;15.0;24A335> <com.apple.AuthKit/1 (com.apple.akd/1.0)>"

    public static let gsaURL = URL(string: "https://gsa.apple.com/grandslam/GsService2")!
    public static let verifyCodeURL = URL(string: "https://gsa.apple.com/grandslam/GsService2/validate")!
    public static let resendCodeURL = URL(string: "https://gsa.apple.com/auth/verify/trusteddevice")!

    private let session: URLSession

    public init(session: URLSession? = nil) {
        if let session {
            self.session = session
        } else {
            let config = URLSessionConfiguration.ephemeral
            config.timeoutIntervalForRequest = 20
            config.timeoutIntervalForResource = 40
            config.httpCookieAcceptPolicy = .never
            config.urlCache = nil
            self.session = URLSession(configuration: config)
        }
    }

    // MARK: - Group & Padding Helpers

    public static func primeNBytes() -> Data {
        dataFromHex(rfc5054PrimeHex)!
    }

    public static func generatorPadded256() -> Data {
        padBigEndian(Data([generatorByte]), to: groupLengthBytes)
    }

    public static func padBigEndian(_ data: Data, to length: Int = groupLengthBytes) -> Data {
        if data.count == length { return data }
        if data.count > length {
            return Data(data.suffix(length))
        }
        return Data(repeating: 0, count: length - data.count) + data
    }

    public static func dataFromHex(_ hex: String) -> Data? {
        let clean = hex.filter { !$0.isWhitespace }
        guard clean.count % 2 == 0 else { return nil }
        var out = Data()
        out.reserveCapacity(clean.count / 2)
        var idx = clean.startIndex
        while idx < clean.endIndex {
            let next = clean.index(idx, offsetBy: 2)
            guard let byte = UInt8(clean[idx..<next], radix: 16) else { return nil }
            out.append(byte)
            idx = next
        }
        return out
    }

    // MARK: - CommonCrypto Primitives

    public static func sha256(_ data: Data) -> Data {
        var digest = [UInt8](repeating: 0, count: Int(CC_SHA256_DIGEST_LENGTH))
        data.withUnsafeBytes { bytes in
            _ = CC_SHA256(bytes.baseAddress, CC_LONG(data.count), &digest)
        }
        return Data(digest)
    }

    public static func hmacSHA256(key: Data, data: Data) -> Data {
        var digest = [UInt8](repeating: 0, count: Int(CC_SHA256_DIGEST_LENGTH))
        key.withUnsafeBytes { keyBytes in
            data.withUnsafeBytes { dataBytes in
                CCHmac(
                    CCHmacAlgorithm(kCCHmacAlgSHA256),
                    keyBytes.baseAddress,
                    key.count,
                    dataBytes.baseAddress,
                    data.count,
                    &digest
                )
            }
        }
        return Data(digest)
    }

    public static func pbkdf2SHA256(password: Data, salt: Data, iterations: Int, keyLength: Int = 32) throws -> Data {
        var derived = Data(count: keyLength)
        let status = derived.withUnsafeMutableBytes { derivedBytes in
            salt.withUnsafeBytes { saltBytes in
                password.withUnsafeBytes { passwordBytes in
                    CCKeyDerivationPBKDF(
                        CCPBKDFAlgorithm(kCCPBKDF2),
                        passwordBytes.bindMemory(to: Int8.self).baseAddress,
                        password.count,
                        saltBytes.bindMemory(to: UInt8.self).baseAddress,
                        salt.count,
                        CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
                        UInt32(max(1, iterations)),
                        derivedBytes.bindMemory(to: UInt8.self).baseAddress,
                        keyLength
                    )
                }
            }
        }
        guard status == kCCSuccess else {
            throw LocSignError.authenticationFailed(reason: "PBKDF2 derivation failed (status \(status)).")
        }
        return derived
    }

    /// Derives the Apple GSA password key:
    /// - `s2k`:    PBKDF2-HMAC-SHA256(raw 32-byte SHA-256(password), salt, iterations)
    /// - `s2k_fo`: PBKDF2-HMAC-SHA256(lowercase 64-byte ASCII hex of SHA-256(password), salt, iterations)
    public static func derivePasswordKey(password: String, salt: Data, iterations: Int, protocolName: String) throws -> Data {
        let rawHash = sha256(Data(password.utf8)) // 32 raw bytes
        let input: Data
        switch protocolName {
        case "s2k":
            input = rawHash
        case "s2k_fo":
            let lowerHex = rawHash.map { String(format: "%02x", $0) }.joined() // 64 ASCII bytes
            input = Data(lowerHex.utf8)
        default:
            throw LocSignError.authenticationFailed(reason: "Unsupported GSA password derivation protocol '\(protocolName)'.")
        }
        return try pbkdf2SHA256(password: input, salt: salt, iterations: iterations, keyLength: 32)
    }

    public static func randomBytes(count: Int) throws -> Data {
        var data = Data(count: count)
        let status = data.withUnsafeMutableBytes { ptr in
            SecRandomCopyBytes(kSecRandomDefault, count, ptr.baseAddress!)
        }
        guard status == errSecSuccess else {
            throw LocSignError.authenticationFailed(reason: "Secure random generation failed.")
        }
        return data
    }

    // MARK: - C BigInt Bridge Wrappers

    public static func modExp(_ base: Data, _ exp: Data, _ mod: Data, paddedTo length: Int = groupLengthBytes) throws -> Data {
        var out = Data(count: length)
        let rc: Int32 = base.withUnsafeBytes { bPtr in
            exp.withUnsafeBytes { ePtr in
                mod.withUnsafeBytes { mPtr in
                    out.withUnsafeMutableBytes { oPtr in
                        srp_be_mod_exp(
                            bPtr.bindMemory(to: UInt8.self).baseAddress, base.count,
                            ePtr.bindMemory(to: UInt8.self).baseAddress, exp.count,
                            mPtr.bindMemory(to: UInt8.self).baseAddress, mod.count,
                            oPtr.bindMemory(to: UInt8.self).baseAddress, length
                        )
                    }
                }
            }
        }
        guard rc == 0 else {
            throw LocSignError.authenticationFailed(reason: "SRP modular exponentiation failed (code \(rc)).")
        }
        return out
    }

    public static func addMod(_ a: Data, _ b: Data, _ mod: Data, paddedTo length: Int = groupLengthBytes) throws -> Data {
        var out = Data(count: length)
        let rc: Int32 = a.withUnsafeBytes { aPtr in
            b.withUnsafeBytes { bPtr in
                mod.withUnsafeBytes { mPtr in
                    out.withUnsafeMutableBytes { oPtr in
                        srp_be_add_mod(
                            aPtr.bindMemory(to: UInt8.self).baseAddress, a.count,
                            bPtr.bindMemory(to: UInt8.self).baseAddress, b.count,
                            mPtr.bindMemory(to: UInt8.self).baseAddress, mod.count,
                            oPtr.bindMemory(to: UInt8.self).baseAddress, length
                        )
                    }
                }
            }
        }
        guard rc == 0 else {
            throw LocSignError.authenticationFailed(reason: "SRP addMod failed (code \(rc)).")
        }
        return out
    }

    public static func subMod(_ a: Data, _ b: Data, _ mod: Data, paddedTo length: Int = groupLengthBytes) throws -> Data {
        var out = Data(count: length)
        let rc: Int32 = a.withUnsafeBytes { aPtr in
            b.withUnsafeBytes { bPtr in
                mod.withUnsafeBytes { mPtr in
                    out.withUnsafeMutableBytes { oPtr in
                        srp_be_sub_mod(
                            aPtr.bindMemory(to: UInt8.self).baseAddress, a.count,
                            bPtr.bindMemory(to: UInt8.self).baseAddress, b.count,
                            mPtr.bindMemory(to: UInt8.self).baseAddress, mod.count,
                            oPtr.bindMemory(to: UInt8.self).baseAddress, length
                        )
                    }
                }
            }
        }
        guard rc == 0 else {
            throw LocSignError.authenticationFailed(reason: "SRP subMod failed (code \(rc)).")
        }
        return out
    }

    public static func mulMod(_ a: Data, _ b: Data, _ mod: Data, paddedTo length: Int = groupLengthBytes) throws -> Data {
        var out = Data(count: length)
        let rc: Int32 = a.withUnsafeBytes { aPtr in
            b.withUnsafeBytes { bPtr in
                mod.withUnsafeBytes { mPtr in
                    out.withUnsafeMutableBytes { oPtr in
                        srp_be_mul_mod(
                            aPtr.bindMemory(to: UInt8.self).baseAddress, a.count,
                            bPtr.bindMemory(to: UInt8.self).baseAddress, b.count,
                            mPtr.bindMemory(to: UInt8.self).baseAddress, mod.count,
                            oPtr.bindMemory(to: UInt8.self).baseAddress, length
                        )
                    }
                }
            }
        }
        guard rc == 0 else {
            throw LocSignError.authenticationFailed(reason: "SRP mulMod failed (code \(rc)).")
        }
        return out
    }

    public static func isZeroMod(_ a: Data, _ mod: Data) -> Bool {
        let rc: Int32 = a.withUnsafeBytes { aPtr in
            mod.withUnsafeBytes { mPtr in
                srp_be_is_zero_mod(
                    aPtr.bindMemory(to: UInt8.self).baseAddress, a.count,
                    mPtr.bindMemory(to: UInt8.self).baseAddress, mod.count
                )
            }
        }
        return rc != 0
    }

    public static func constantTimeEqual(_ lhs: Data, _ rhs: Data) -> Bool {
        guard lhs.count == rhs.count else { return false }
        let rc: Int32 = lhs.withUnsafeBytes { lPtr in
            rhs.withUnsafeBytes { rPtr in
                srp_ct_equal(
                    lPtr.bindMemory(to: UInt8.self).baseAddress,
                    rPtr.bindMemory(to: UInt8.self).baseAddress,
                    lhs.count
                )
            }
        }
        return rc == 1
    }

    // MARK: - SRP-6a Proof Computation (Strict 256-byte big-endian padding)

    public static func computeClientProofs(
        appleID: String,
        derivedPassword: Data,
        salt: Data,
        privateA: Data,
        publicA: Data,
        serverB: Data
    ) throws -> (M1: Data, expectedM2: Data, sessionKeyK: Data) {
        let nBytes = primeNBytes()                // exactly 256 bytes
        let gBytes = generatorPadded256()         // exactly 256 bytes
        let aBytes = padBigEndian(publicA)        // exactly 256 bytes
        let bBytes = padBigEndian(serverB)        // exactly 256 bytes

        // RFC 5054 safety check: abort if B mod N == 0
        guard !isZeroMod(bBytes, nBytes) else {
            throw LocSignError.authenticationFailed(reason: "Server returned an invalid SRP public value (B mod N == 0).")
        }

        // k = H(PAD(N) || PAD(g))
        let kBytes = sha256(nBytes + gBytes)
        // u = H(PAD(A) || PAD(B))
        let uBytes = sha256(aBytes + bBytes)
        guard !uBytes.allSatisfy({ $0 == 0 }) else {
            throw LocSignError.authenticationFailed(reason: "SRP scrambling parameter u was zero.")
        }

        // Apple GSA x = H(salt || H(":" || derivedPassword))
        let inner = sha256(Data(":".utf8) + derivedPassword)
        let xBytes = sha256(salt + inner)

        // S = (B - k * g^x)^(a + u * x) mod N, returned padded to exactly 256 bytes big-endian
        var sBytes = Data(count: groupLengthBytes)
        let rc: Int32 = nBytes.withUnsafeBytes { nPtr in
            gBytes.withUnsafeBytes { gPtr in
                kBytes.withUnsafeBytes { kPtr in
                    privateA.withUnsafeBytes { aPtr in
                        bBytes.withUnsafeBytes { bPtr in
                            uBytes.withUnsafeBytes { uPtr in
                                xBytes.withUnsafeBytes { xPtr in
                                    sBytes.withUnsafeMutableBytes { sPtr in
                                        srp_compute_shared_secret(
                                            nPtr.bindMemory(to: UInt8.self).baseAddress, nBytes.count,
                                            gPtr.bindMemory(to: UInt8.self).baseAddress, gBytes.count,
                                            kPtr.bindMemory(to: UInt8.self).baseAddress, kBytes.count,
                                            aPtr.bindMemory(to: UInt8.self).baseAddress, privateA.count,
                                            bPtr.bindMemory(to: UInt8.self).baseAddress, bBytes.count,
                                            uPtr.bindMemory(to: UInt8.self).baseAddress, uBytes.count,
                                            xPtr.bindMemory(to: UInt8.self).baseAddress, xBytes.count,
                                            sPtr.bindMemory(to: UInt8.self).baseAddress, groupLengthBytes
                                        )
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        guard rc == 0 else {
            throw LocSignError.authenticationFailed(reason: "SRP shared secret computation failed (code \(rc)).")
        }

        // Strip leading 0x00 bytes to match AppleIDAuthSupport (ccsrp minimal big-endian)
        let sMin = minimalBigEndian(sBytes)
        let aMin = minimalBigEndian(aBytes)
        let bMin = minimalBigEndian(bBytes)

        // K = H(min_be(S))
        let K = sha256(sMin)

        // M1 = H( (H(N) XOR H(pad256(g))) || H(username) || salt || min_be(A) || min_be(B) || K )
        let hN = sha256(nBytes)
        let hg = sha256(gBytes)
        let hNG = Data(zip(hN, hg).map { $0 ^ $1 })
        let hUser = sha256(Data(appleID.lowercased().utf8))
        let M1 = sha256(hNG + hUser + salt + aMin + bMin + K)

        // M2 = H(min_be(A) || M1 || K)
        let expectedM2 = sha256(aMin + M1 + K)
        return (M1, expectedM2, K)
    }

    /// Strips leading zero bytes (returning at least 1 zero byte if the value is zero).
    public static func minimalBigEndian(_ data: Data) -> Data {
        var idx = data.startIndex
        let end = data.index(before: data.endIndex)
        while idx < end && data[idx] == 0 {
            idx = data.index(after: idx)
        }
        return Data(data[idx...])
    }

    // MARK: - GSA Handshake (`init` -> `complete` -> optional `2FA`)

    public func authenticate(
        appleID: String,
        password: String,
        anisette: AnisetteData
    ) async throws -> GSAAuthResult {
        let normalizedID = appleID.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let nBytes = Self.primeNBytes()
        let gBytes = Self.generatorPadded256()
        let privateA = try Self.randomBytes(count: 32)
        let publicA = try Self.modExp(gBytes, privateA, nBytes, paddedTo: Self.groupLengthBytes)

        let cpd = Self.makeCPD(from: anisette)

        // Step 1: init
        let initPayload: [String: Any] = [
            "Header": ["Version": "1.0.1"],
            "Request": [
                "A2k": publicA,
                "cpd": cpd,
                "o": "init",
                "ps": ["s2k", "s2k_fo"],
                "u": normalizedID
            ]
        ]

        let initResponse = try await postGSAPlist(initPayload, anisette: anisette)
        guard let initBody = initResponse["Response"] as? [String: Any] else {
            throw LocSignError.authenticationFailed(reason: "Missing GSA init response payload.")
        }
        try validateGSAStatus(in: initBody)

        guard
            let protocolName = initBody["sp"] as? String,
            let salt = initBody["s"] as? Data,
            let iterations = initBody["i"] as? Int,
            let serverBData = initBody["B"] as? Data,
            let cookie = initBody["c"] as? String
        else {
            throw LocSignError.authenticationFailed(reason: "GSA init response is missing SRP challenge parameters.")
        }

        guard !salt.isEmpty, salt.count <= 256 else {
            throw LocSignError.authenticationFailed(reason: "GSA init returned an invalid salt length.")
        }
        guard iterations >= 1, iterations <= 1_000_000 else {
            throw LocSignError.authenticationFailed(reason: "GSA init returned unsafe PBKDF2 iteration count.")
        }
        guard !cookie.isEmpty else {
            throw LocSignError.authenticationFailed(reason: "GSA init returned an empty session cookie.")
        }

        var derivedPassword = try Self.derivePasswordKey(
            password: password,
            salt: salt,
            iterations: iterations,
            protocolName: protocolName
        )
        defer {
            derivedPassword.resetBytes(in: 0..<derivedPassword.count)
        }

        let proofs = try Self.computeClientProofs(
            appleID: normalizedID,
            derivedPassword: derivedPassword,
            salt: salt,
            privateA: privateA,
            publicA: publicA,
            serverB: serverBData
        )

        // Step 2: complete
        let completePayload: [String: Any] = [
            "Header": ["Version": "1.0.1"],
            "Request": [
                "M1": proofs.M1,
                "c": cookie,
                "cpd": cpd,
                "o": "complete",
                "u": normalizedID
            ]
        ]

        let completeResponse = try await postGSAPlist(completePayload, anisette: anisette)
        guard let completeBody = completeResponse["Response"] as? [String: Any] else {
            throw LocSignError.authenticationFailed(reason: "Missing GSA complete response payload.")
        }

        if let status = completeBody["Status"] as? [String: Any],
           let ec = status["ec"] as? Int, ec != 0 {
            let em = (status["em"] as? String) ?? "Apple authentication rejected."
            throw LocSignError.authenticationFailed(reason: "\(em) (code \(ec))")
        }

        // Strict mutual authentication: M2 MUST be present and match in constant time.
        guard let serverM2 = completeBody["M2"] as? Data else {
            throw LocSignError.authenticationFailed(reason: "Server did not return SRP proof M2.")
        }
        guard Self.constantTimeEqual(serverM2, proofs.expectedM2) else {
            throw LocSignError.authenticationFailed(reason: "Server SRP proof verification (M2) failed.")
        }

        var adsid = ""
        var idmsToken = ""
        var sessionKeyBase64: String?

        guard let spd = completeBody["spd"] as? Data else {
            throw LocSignError.authenticationFailed(reason: "GSA response is missing encrypted session payload (spd).")
        }
        let decrypted = try Self.decryptSPD(spd, sessionKeyK: proofs.sessionKeyK)
        let plistData: Data
        if decrypted.starts(with: Data("bplist".utf8)) || decrypted.starts(with: Data("<?xml".utf8)) {
            plistData = decrypted
        } else {
            plistData = Data("<?xml version=\"1.0\" encoding=\"UTF-8\"?><plist version=\"1.0\">".utf8) + decrypted + Data("</plist>".utf8)
        }
        guard let plist = try PropertyListSerialization.propertyList(from: plistData, options: [], format: nil) as? [String: Any] else {
            throw LocSignError.authenticationFailed(reason: "Decrypted GSA spd payload is not a valid plist.")
        }
        adsid = (plist["adsid"] as? String) ?? ""
        idmsToken = (plist["GsIdmsToken"] as? String) ?? ""
        if let sk = plist["sk"] as? Data {
            sessionKeyBase64 = sk.base64EncodedString()
        }

        guard !adsid.isEmpty && !idmsToken.isEmpty else {
            throw LocSignError.authenticationFailed(reason: "Apple authenticated the request but did not return an IDMS session token.")
        }

        let authSession = GSAAuthSession(
            appleID: normalizedID,
            adsid: adsid,
            idmsToken: idmsToken,
            sessionKeyBase64: sessionKeyBase64
        )

        if let status = completeBody["Status"] as? [String: Any],
           let au = status["au"] as? String,
           au == "trustedDeviceSecondaryAuth" || au == "secondaryAuth" {
            return .twoFactorRequired(pendingSession: authSession, anisette: anisette)
        }

        return .authenticated(authSession)
    }

    public func submitTwoFactorCode(
        _ code: String,
        pendingSession: GSAAuthSession,
        anisette: AnisetteData
    ) async throws -> GSAAuthSession {
        var request = URLRequest(url: Self.verifyCodeURL)
        request.httpMethod = "GET"
        request.setValue("*/*", forHTTPHeaderField: "Accept")
        Self.applyAnisetteHeaders(to: &request, anisette: anisette)
        request.setValue(pendingSession.identityTokenHeader, forHTTPHeaderField: "X-Apple-Identity-Token")
        request.setValue(code.trimmingCharacters(in: .whitespacesAndNewlines), forHTTPHeaderField: "security-code")

        let (_, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw LocSignError.authenticationFailed(reason: "Invalid 2FA server response.")
        }
        guard (200...299).contains(http.statusCode) else {
            throw LocSignError.authenticationFailed(reason: "2FA verification rejected (HTTP \(http.statusCode)).")
        }
        return pendingSession
    }

    public func resendTwoFactorCode(
        pendingSession: GSAAuthSession,
        anisette: AnisetteData
    ) async throws {
        var request = URLRequest(url: Self.resendCodeURL)
        request.httpMethod = "GET"
        request.setValue("*/*", forHTTPHeaderField: "Accept")
        Self.applyAnisetteHeaders(to: &request, anisette: anisette)
        request.setValue(pendingSession.identityTokenHeader, forHTTPHeaderField: "X-Apple-Identity-Token")

        let (_, response) = try await session.data(for: request)
        // Note: Apple returns HTTP 401 on GET /auth/verify/trusteddevice while still sending the push notification.
        guard let http = response as? HTTPURLResponse,
              (200...299).contains(http.statusCode) || http.statusCode == 401 else {
            throw LocSignError.authenticationFailed(reason: "Failed to request 2FA code resend.")
        }
    }

    // MARK: - Synchronized Anisette v3 Headers

    public static func makeCPD(from anisette: AnisetteData) -> [String: Any] {
        let clientTime = ISO8601DateFormatter().string(from: anisette.generatedAt)
        let timeZone = TimeZone.current.abbreviation() ?? "UTC"
        let locale = Locale.current.identifier
        let clientInfo = anisette.clientInfo ?? clientInfoHeader
        return [
            "bootstrap": true,
            "icscrec": true,
            "pbe": false,
            "prkgen": true,
            "svct": "iCloud",
            "loc": locale,
            "X-Apple-I-MD": anisette.oneTimePassword,
            "X-Apple-I-MD-M": anisette.machineID,
            "X-Apple-I-MD-RINFO": anisette.routingInfo,
            "X-Apple-I-MD-LU": anisette.localUserID,
            "X-Mme-Device-Id": anisette.deviceUniqueIdentifier,
            "X-MMe-Client-Info": clientInfo,
            "X-Apple-I-Client-Time": clientTime,
            "X-Apple-I-TimeZone": timeZone
        ]
    }

    /// Applies the exact same synchronized Anisette v3 headers across `init`, `complete`, and `2FA`.
    public static func applyAnisetteHeaders(to request: inout URLRequest, anisette: AnisetteData) {
        let clientTime = ISO8601DateFormatter().string(from: anisette.generatedAt)
        let timeZone = TimeZone.current.abbreviation() ?? "UTC"
        let locale = Locale.current.identifier
        let clientInfo = anisette.clientInfo ?? clientInfoHeader
        request.setValue("0", forHTTPHeaderField: "X-Apple-I-Auth-Type")
        request.setValue("com.apple.iCloudHelper", forHTTPHeaderField: "X-Apple-I-Client-Bundle-Id")
        request.setValue(anisette.oneTimePassword, forHTTPHeaderField: "X-Apple-I-MD")
        request.setValue(anisette.machineID, forHTTPHeaderField: "X-Apple-I-MD-M")
        request.setValue(anisette.routingInfo, forHTTPHeaderField: "X-Apple-I-MD-RINFO")
        request.setValue(anisette.localUserID, forHTTPHeaderField: "X-Apple-I-MD-LU")
        request.setValue(anisette.deviceUniqueIdentifier, forHTTPHeaderField: "X-Mme-Device-Id")
        request.setValue(clientInfo, forHTTPHeaderField: "X-MMe-Client-Info")
        request.setValue(clientTime, forHTTPHeaderField: "X-Apple-I-Client-Time")
        request.setValue(timeZone, forHTTPHeaderField: "X-Apple-I-TimeZone")
        request.setValue(locale, forHTTPHeaderField: "X-Apple-Locale")
    }

    private func postGSAPlist(_ body: [String: Any], anisette: AnisetteData) async throws -> [String: Any] {
        var request = URLRequest(url: Self.gsaURL)
        request.httpMethod = "POST"
        request.setValue("text/x-xml-plist", forHTTPHeaderField: "Content-Type")
        request.setValue("*/*", forHTTPHeaderField: "Accept")
        Self.applyAnisetteHeaders(to: &request, anisette: anisette)
        request.httpBody = try PropertyListSerialization.data(fromPropertyList: body, format: .xml, options: 0)

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw LocSignError.authenticationFailed(reason: "Invalid HTTP response from Apple GSA.")
        }
        guard (200...299).contains(http.statusCode) else {
            throw LocSignError.authenticationFailed(reason: "Apple GSA returned HTTP \(http.statusCode).")
        }
        guard let plist = try PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any] else {
            throw LocSignError.authenticationFailed(reason: "Apple GSA returned an invalid plist response.")
        }
        return plist
    }

    private func validateGSAStatus(in responseBody: [String: Any]) throws {
        guard let status = responseBody["Status"] as? [String: Any] else { return }
        if let ec = status["ec"] as? Int, ec != 0 {
            let em = (status["em"] as? String) ?? "Apple GSA error."
            throw LocSignError.authenticationFailed(reason: "\(em) (code \(ec))")
        }
    }

    private static func decryptSPD(_ spd: Data, sessionKeyK: Data) throws -> Data {
        let extraDataKey = hmacSHA256(key: sessionKeyK, data: Data("extra data key:".utf8))
        let extraDataIVFull = hmacSHA256(key: sessionKeyK, data: Data("extra data iv:".utf8))
        let iv = extraDataIVFull.prefix(16)

        let outCapacity = spd.count + kCCBlockSizeAES128
        var outData = Data(count: outCapacity)
        var outLength = 0

        let status = outData.withUnsafeMutableBytes { outBytes in
            spd.withUnsafeBytes { inBytes in
                extraDataKey.withUnsafeBytes { keyBytes in
                    iv.withUnsafeBytes { ivBytes in
                        CCCrypt(
                            CCOperation(kCCDecrypt),
                            CCAlgorithm(kCCAlgorithmAES),
                            CCOptions(kCCOptionPKCS7Padding),
                            keyBytes.baseAddress,
                            extraDataKey.count,
                            ivBytes.baseAddress,
                            inBytes.baseAddress,
                            spd.count,
                            outBytes.baseAddress,
                            outCapacity,
                            &outLength
                        )
                    }
                }
            }
        }

        guard status == kCCSuccess else {
            throw LocSignError.authenticationFailed(reason: "Failed to decrypt GSA spd payload (status \(status)).")
        }
        return outData.prefix(outLength)
    }
}

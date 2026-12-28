import Foundation
import CryptoKit
import CommonCrypto
import Security

/// Stored authenticated session payload persisted strictly inside the iOS Keychain.
/// Never log `idmsToken`, `sessionKey`, or `adsid`.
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

/// Pure-Swift implementation of Apple's GrandSlam (GSA) SRP-6a authentication protocol
/// (RFC 5054 2048-bit group, SHA-256, `s2k` / `s2k_fo` PBKDF2 derivation, AES-256-CBC `spd`).
/// Secrets (passwords, proofs, session keys, Anisette headers) are NEVER logged.
public final class GSASRPClient: Sendable {
    /// RFC 5054 2048-bit safe prime `N`.
    public static let rfc5054PrimeHex =
        "AC6BDB41324A9A9BF166DE5E1389582FAF72B6651987EE07FC3192943DB56050" +
        "A37329CBB4A099ED8193E0757767A13DD52312AB4B03310DCD7F48A9DA04FD50" +
        "E8083969EDB767B0CF6095179A163AB3661A05FBD5FAAAE82918A9962F0B93B8" +
        "55F97993EC975EEAA80D740ADBF4FF747359D041D5C33EA71D281E446B14773B" +
        "CA97B43A23FB801676BD207A436C6481F1D2B9078717461A5B9D32E688F87748" +
        "544523B524B0D57D5EA77A2775D2ECFA032CFBDBF52FB3786160279004E57AE6" +
        "AF874E7303CE53299CCC041C7BC308D82A5698F3A8D0C38271AE35F8E9DBFBB6" +
        "94B5C803D89F7AE435DE236D525F54759B65E372FCD68EF20FA7111F9E4AFF73"

    public static let groupLengthBytes = 256
    public static let generator = SRPBigUInt(2)
    public static let gsaURL = URL(string: "https://gsa.apple.com/grandslam/GsService2")!
    public static let verifyCodeURL = URL(string: "https://gsa.apple.com/auth/verify/trusteddevice/securitycode")!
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

    // MARK: - SRP-6a Core Helpers (Testable)

    public static func primeN() -> SRPBigUInt {
        SRPBigUInt(hex: rfc5054PrimeHex)!
    }

    public static func sha256(_ data: Data) -> Data {
        Data(SHA256.hash(data: data))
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

    public static func derivePasswordKey(password: String, salt: Data, iterations: Int, protocolName: String) throws -> Data {
        let hash = sha256(Data(password.utf8))
        let input: Data
        if protocolName == "s2k_fo" {
            let hex = hash.map { String(format: "%02x", $0) }.joined()
            input = Data(hex.utf8)
        } else {
            input = hash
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

    public static func computeClientProofs(
        appleID: String,
        derivedPassword: Data,
        salt: Data,
        privateA: SRPBigUInt,
        publicA: SRPBigUInt,
        serverB: SRPBigUInt
    ) throws -> (M1: Data, expectedM2: Data, sessionKeyK: Data) {
        let N = primeN()
        let g = generator
        let nBytes = N.bigEndianBytes(paddedTo: groupLengthBytes)
        let gBytes = g.bigEndianBytes(paddedTo: groupLengthBytes)
        let aBytes = publicA.bigEndianBytes(paddedTo: groupLengthBytes)
        let bBytes = serverB.bigEndianBytes(paddedTo: groupLengthBytes)

        // RFC 5054 safety check: abort if B mod N == 0
        if SRPBigUInt.mod(serverB, N).isZero {
            throw LocSignError.authenticationFailed(reason: "Server returned an invalid SRP public value (B mod N == 0).")
        }

        // k = H(N | PAD(g))
        let k = SRPBigUInt(bigEndian: sha256(nBytes + gBytes))
        // u = H(PAD(A) | PAD(B))
        let u = SRPBigUInt(bigEndian: sha256(aBytes + bBytes))
        guard !u.isZero else {
            throw LocSignError.authenticationFailed(reason: "SRP scrambling parameter u was zero.")
        }

        // Apple GSA x = H(salt | H(":" | derivedPassword))
        let inner = sha256(Data(":".utf8) + derivedPassword)
        let x = SRPBigUInt(bigEndian: sha256(salt + inner))

        // S = (B - k * g^x)^(a + u * x) mod N
        let gx = SRPBigUInt.modExp(g, x, N)
        let kgx = SRPBigUInt.mulMod(k, gx, N)
        let base = SRPBigUInt.subMod(serverB, kgx, N)
        let exp = SRPBigUInt.add(privateA, SRPBigUInt.multiply(u, x))
        let S = SRPBigUInt.modExp(base, exp, N)
        let K = sha256(S.bigEndianBytes(paddedTo: groupLengthBytes))

        // M1 = H( (H(N) XOR H(g)) | H(username) | salt | PAD(A) | PAD(B) | K )
        let hN = sha256(nBytes)
        let hg = sha256(gBytes)
        let hNG = Data(zip(hN, hg).map { $0 ^ $1 })
        let hUser = sha256(Data(appleID.lowercased().utf8))
        let M1 = sha256(hNG + hUser + salt + aBytes + bBytes + K)

        // M2 = H(PAD(A) | M1 | K)
        let expectedM2 = sha256(aBytes + M1 + K)
        return (M1, expectedM2, K)
    }

    public static func constantTimeEqual(_ lhs: Data, _ rhs: Data) -> Bool {
        guard lhs.count == rhs.count else { return false }
        var diff: UInt8 = 0
        for (a, b) in zip(lhs, rhs) {
            diff |= a ^ b
        }
        return diff == 0
    }

    // MARK: - GSA Handshake

    public func authenticate(
        appleID: String,
        password: String,
        anisette: AnisetteData
    ) async throws -> GSAAuthResult {
        let normalizedID = appleID.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let N = Self.primeN()
        let privateA = SRPBigUInt(bigEndian: try Self.randomBytes(count: 32))
        let publicA = SRPBigUInt.modExp(Self.generator, privateA, N)
        let aBytes = publicA.bigEndianBytes(paddedTo: Self.groupLengthBytes)

        let cpd = Self.makeCPD(from: anisette)

        // Step 1: init
        let initPayload: [String: Any] = [
            "Header": ["Version": "1.0.1"],
            "Request": [
                "A2k": aBytes,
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

        let serverB = SRPBigUInt(bigEndian: serverBData)
        let derivedPassword = try Self.derivePasswordKey(
            password: password,
            salt: salt,
            iterations: iterations,
            protocolName: protocolName
        )

        let proofs = try Self.computeClientProofs(
            appleID: normalizedID,
            derivedPassword: derivedPassword,
            salt: salt,
            privateA: privateA,
            publicA: publicA,
            serverB: serverB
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
            let em = (status["em"] as? String) ?? "Apple authentication rejected (code \(ec))."
            throw LocSignError.authenticationFailed(reason: em)
        }

        if let serverM2 = completeBody["M2"] as? Data {
            guard Self.constantTimeEqual(serverM2, proofs.expectedM2) else {
                throw LocSignError.authenticationFailed(reason: "Server SRP proof verification (M2) failed.")
            }
        }

        var adsid = ""
        var idmsToken = ""
        var sessionKeyBase64: String?

        if let spd = completeBody["spd"] as? Data,
           let decrypted = try? Self.decryptSPD(spd, sessionKeyK: proofs.sessionKeyK),
           let plist = try? PropertyListSerialization.propertyList(from: decrypted, options: [], format: nil) as? [String: Any] {
            adsid = (plist["adsid"] as? String) ?? ""
            idmsToken = (plist["GsIdmsToken"] as? String) ?? ""
            if let sk = plist["sk"] as? Data {
                sessionKeyBase64 = sk.base64EncodedString()
            }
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

        guard !adsid.isEmpty && !idmsToken.isEmpty else {
            throw LocSignError.authenticationFailed(reason: "Apple authenticated the request but did not return an IDMS session token.")
        }
        return .authenticated(authSession)
    }

    public func submitTwoFactorCode(
        _ code: String,
        pendingSession: GSAAuthSession,
        anisette: AnisetteData
    ) async throws -> GSAAuthSession {
        var request = URLRequest(url: Self.verifyCodeURL)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        applyAnisetteHeaders(to: &request, anisette: anisette)
        request.setValue(pendingSession.identityTokenHeader, forHTTPHeaderField: "X-Apple-Identity-Token")

        let payload = ["securityCode": ["code": code.trimmingCharacters(in: .whitespacesAndNewlines)]]
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)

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
        request.httpMethod = "PUT"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        applyAnisetteHeaders(to: &request, anisette: anisette)
        request.setValue(pendingSession.identityTokenHeader, forHTTPHeaderField: "X-Apple-Identity-Token")

        let (_, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw LocSignError.authenticationFailed(reason: "Failed to request 2FA code resend.")
        }
    }

    // MARK: - Private Helpers

    private static func makeCPD(from anisette: AnisetteData) -> [String: Any] {
        [
            "bootstrap": true,
            "icscrec": true,
            "pbe": false,
            "prkgen": true,
            "svct": "iCloud",
            "X-Apple-I-MD": anisette.oneTimePassword,
            "X-Apple-I-MD-M": anisette.machineID,
            "X-Apple-I-MD-RINFO": anisette.routingInfo,
            "X-Apple-I-MD-LU": anisette.localUserID,
            "X-Mme-Device-Id": anisette.deviceUniqueIdentifier,
            "X-Apple-I-Client-Time": ISO8601DateFormatter().string(from: anisette.generatedAt),
            "X-Apple-I-TimeZone": TimeZone.current.abbreviation() ?? "UTC",
            "X-Apple-Locale": Locale.current.identifier
        ]
    }

    private func applyAnisetteHeaders(to request: inout URLRequest, anisette: AnisetteData) {
        request.setValue(anisette.oneTimePassword, forHTTPHeaderField: "X-Apple-I-MD")
        request.setValue(anisette.machineID, forHTTPHeaderField: "X-Apple-I-MD-M")
        request.setValue(anisette.routingInfo, forHTTPHeaderField: "X-Apple-I-MD-RINFO")
        request.setValue(anisette.localUserID, forHTTPHeaderField: "X-Apple-I-MD-LU")
        request.setValue(anisette.deviceUniqueIdentifier, forHTTPHeaderField: "X-Mme-Device-Id")
        request.setValue("Xcode/15.0 (iPhone; iOS 16.0)", forHTTPHeaderField: "X-MMe-Client-Info")
    }

    private func postGSAPlist(_ body: [String: Any], anisette: AnisetteData) async throws -> [String: Any] {
        var request = URLRequest(url: Self.gsaURL)
        request.httpMethod = "POST"
        request.setValue("text/x-xml-plist", forHTTPHeaderField: "Content-Type")
        request.setValue("*/*", forHTTPHeaderField: "Accept")
        applyAnisetteHeaders(to: &request, anisette: anisette)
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
            let em = (status["em"] as? String) ?? "Apple GSA error (code \(ec))."
            throw LocSignError.authenticationFailed(reason: em)
        }
    }

    private static func decryptSPD(_ spd: Data, sessionKeyK: Data) throws -> Data {
        let symKey = SymmetricKey(data: sessionKeyK)
        let extraDataKey = Data(HMAC<SHA256>.authenticationCode(for: Data("extra data key:".utf8), using: symKey))
        let extraDataIVFull = Data(HMAC<SHA256>.authenticationCode(for: Data("extra data iv:".utf8), using: symKey))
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

import XCTest
@testable import LocSign

final class GSASRPTests: XCTestCase {
    func testCBigIntModExpAndSubModVectors() throws {
        // 4^13 mod 497 = 445
        let expOut = try GSASRPClient.modExp(Data([4]), Data([13]), Data([0x01, 0xF1]), paddedTo: 2)
        XCTAssertEqual(expOut, Data([0x01, 0xBD])) // 445 = 0x01BD

        // (3 - 10) mod 17 = 10
        let subOut = try GSASRPClient.subMod(Data([3]), Data([10]), Data([17]), paddedTo: 1)
        XCTAssertEqual(subOut, Data([10]))

        // (14 + 9) mod 17 = 6
        let addOut = try GSASRPClient.addMod(Data([14]), Data([9]), Data([17]), paddedTo: 1)
        XCTAssertEqual(addOut, Data([6]))

        // (7 * 8) mod 17 = 5
        let mulOut = try GSASRPClient.mulMod(Data([7]), Data([8]), Data([17]), paddedTo: 1)
        XCTAssertEqual(mulOut, Data([5]))
    }

    func testRFC5054PrimePaddingAndPublicKey() throws {
        let nBytes = GSASRPClient.primeNBytes()
        let gBytes = GSASRPClient.generatorPadded256()
        XCTAssertEqual(nBytes.count, 256)
        XCTAssertEqual(gBytes.count, 256)
        XCTAssertEqual(gBytes.last, 2)
        XCTAssertTrue(GSASRPClient.isZeroMod(nBytes, nBytes))
        XCTAssertFalse(GSASRPClient.isZeroMod(gBytes, nBytes))

        let privA = try GSASRPClient.randomBytes(count: 32)
        let pubA = try GSASRPClient.modExp(gBytes, privA, nBytes, paddedTo: 256)
        XCTAssertEqual(pubA.count, 256)
        XCTAssertFalse(GSASRPClient.isZeroMod(pubA, nBytes))
    }

    func testFullRFC5054SRP6aClientServerAgreement() throws {
        let nBytes = GSASRPClient.primeNBytes()
        let gBytes = GSASRPClient.generatorPadded256()
        let salt = Data(repeating: 0x3A, count: 16)
        let derived = try GSASRPClient.derivePasswordKey(
            password: "locsign-test-password",
            salt: salt,
            iterations: 50,
            protocolName: "s2k"
        )

        // Compute x = H(salt || H(":" || derived)) and verifier v = g^x mod N
        let inner = GSASRPClient.sha256(Data(":".utf8) + derived)
        let xBytes = GSASRPClient.sha256(salt + inner)
        let vBytes = try GSASRPClient.modExp(gBytes, xBytes, nBytes, paddedTo: 256)
        let kBytes = GSASRPClient.sha256(nBytes + gBytes)

        let privA = try GSASRPClient.randomBytes(count: 32)
        let pubA = try GSASRPClient.modExp(gBytes, privA, nBytes, paddedTo: 256)

        let privB = try GSASRPClient.randomBytes(count: 32)
        let gb = try GSASRPClient.modExp(gBytes, privB, nBytes, paddedTo: 256)
        let kv = try GSASRPClient.mulMod(kBytes, vBytes, nBytes, paddedTo: 256)
        let pubB = try GSASRPClient.addMod(kv, gb, nBytes, paddedTo: 256)

        // Client computes M1, M2, K via C core
        let clientProofs = try GSASRPClient.computeClientProofs(
            appleID: "user@example.com",
            derivedPassword: derived,
            salt: salt,
            privateA: privA,
            publicA: pubA,
            serverB: pubB
        )

        // Server independently computes S_srv = (A * v^u)^b mod N
        let uBytes = GSASRPClient.sha256(pubA + pubB)
        let vu = try GSASRPClient.modExp(vBytes, uBytes, nBytes, paddedTo: 256)
        let avu = try GSASRPClient.mulMod(pubA, vu, nBytes, paddedTo: 256)
        let sServer = try GSASRPClient.modExp(avu, privB, nBytes, paddedTo: 256)
        let sServerMin = GSASRPClient.minimalBigEndian(sServer)
        let pubAMin = GSASRPClient.minimalBigEndian(pubA)
        let kServer = GSASRPClient.sha256(sServerMin)

        XCTAssertEqual(clientProofs.sessionKeyK, kServer)
        XCTAssertEqual(clientProofs.expectedM2, GSASRPClient.sha256(pubAMin + clientProofs.M1 + kServer))
    }

    func testPasswordKeyDerivationS2KAndS2KFO() throws {
        let salt = Data(repeating: 0xAB, count: 16)
        let s2k = try GSASRPClient.derivePasswordKey(password: "correct-horse", salt: salt, iterations: 10, protocolName: "s2k")
        let s2kFO = try GSASRPClient.derivePasswordKey(password: "correct-horse", salt: salt, iterations: 10, protocolName: "s2k_fo")
        XCTAssertEqual(s2k.count, 32)
        XCTAssertEqual(s2kFO.count, 32)
        XCTAssertNotEqual(s2k, s2kFO)

        XCTAssertThrowsError(
            try GSASRPClient.derivePasswordKey(password: "correct-horse", salt: salt, iterations: 10, protocolName: "unknown")
        )
    }

    func testClientProofsRejectZeroServerB() throws {
        let salt = Data(repeating: 0x11, count: 16)
        let derived = Data(repeating: 0x22, count: 32)
        let privA = Data([42])
        let pubA = try GSASRPClient.modExp(GSASRPClient.generatorPadded256(), privA, GSASRPClient.primeNBytes())

        XCTAssertThrowsError(
            try GSASRPClient.computeClientProofs(
                appleID: "user@example.com",
                derivedPassword: derived,
                salt: salt,
                privateA: privA,
                publicA: pubA,
                serverB: Data(repeating: 0, count: 256)
            )
        )
    }

    func testSynchronizedAnisetteHeaders() {
        let anisette = AnisetteData(
            machineID: "mid",
            oneTimePassword: "otp",
            routingInfo: "17106176",
            deviceUniqueIdentifier: "dev-id",
            localUserID: "lu-id"
        )
        var req = URLRequest(url: GSASRPClient.gsaURL)
        GSASRPClient.applyAnisetteHeaders(to: &req, anisette: anisette)
        let cpd = GSASRPClient.makeCPD(from: anisette)

        for header in ["X-Apple-I-MD", "X-Apple-I-MD-M", "X-Apple-I-MD-RINFO", "X-Apple-I-MD-LU", "X-Mme-Device-Id", "X-MMe-Client-Info"] {
            XCTAssertEqual(req.value(forHTTPHeaderField: header), cpd[header] as? String)
        }
        XCTAssertEqual(req.value(forHTTPHeaderField: "X-Apple-Locale"), cpd["loc"] as? String)
        XCTAssertEqual(req.value(forHTTPHeaderField: "X-Apple-I-Auth-Type"), "0")
        XCTAssertEqual(req.value(forHTTPHeaderField: "X-Apple-I-Client-Bundle-Id"), "com.apple.iCloudHelper")
    }

    func testConstantTimeEqual() {
        XCTAssertTrue(GSASRPClient.constantTimeEqual(Data([1, 2, 3]), Data([1, 2, 3])))
        XCTAssertFalse(GSASRPClient.constantTimeEqual(Data([1, 2, 3]), Data([1, 2, 4])))
        XCTAssertFalse(GSASRPClient.constantTimeEqual(Data([1, 2]), Data([1, 2, 3])))
    }
}

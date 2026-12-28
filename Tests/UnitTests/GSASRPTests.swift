import XCTest
@testable import LocSign

final class GSASRPTests: XCTestCase {
    func testSRPBigUIntModExpBasic() {
        // 4^13 mod 497 = 445 (classic textbook vector)
        let base = SRPBigUInt(4)
        let exp = SRPBigUInt(13)
        let mod = SRPBigUInt(497)
        let result = SRPBigUInt.modExp(base, exp, mod)
        XCTAssertEqual(result, SRPBigUInt(445))
    }

    func testSRPBigUIntSubModWrapAround() {
        // (3 - 10) mod 17 = 10
        let result = SRPBigUInt.subMod(SRPBigUInt(3), SRPBigUInt(10), SRPBigUInt(17))
        XCTAssertEqual(result, SRPBigUInt(10))
    }

    func testRFC5054PrimeLengthAndPublicKey() throws {
        let N = GSASRPClient.primeN()
        XCTAssertEqual(N.bigEndianBytes().count, 256)
        XCTAssertTrue(N.isOdd)

        let privA = SRPBigUInt(bigEndian: try GSASRPClient.randomBytes(count: 32))
        let pubA = SRPBigUInt.modExp(GSASRPClient.generator, privA, N)
        XCTAssertFalse(pubA.isZero)
        XCTAssertEqual(pubA.bigEndianBytes(paddedTo: 256).count, 256)
    }

    func testPasswordKeyDerivationDiffersBetweenS2KAndS2KFO() throws {
        let salt = Data(repeating: 0xAB, count: 16)
        let s2k = try GSASRPClient.derivePasswordKey(password: "correct-horse", salt: salt, iterations: 10, protocolName: "s2k")
        let s2kFO = try GSASRPClient.derivePasswordKey(password: "correct-horse", salt: salt, iterations: 10, protocolName: "s2k_fo")
        XCTAssertEqual(s2k.count, 32)
        XCTAssertEqual(s2kFO.count, 32)
        XCTAssertNotEqual(s2k, s2kFO)
    }

    func testClientProofsRejectZeroServerB() throws {
        let salt = Data(repeating: 0x11, count: 16)
        let derived = Data(repeating: 0x22, count: 32)
        let privA = SRPBigUInt(42)
        let pubA = SRPBigUInt.modExp(GSASRPClient.generator, privA, GSASRPClient.primeN())

        XCTAssertThrowsError(
            try GSASRPClient.computeClientProofs(
                appleID: "user@example.com",
                derivedPassword: derived,
                salt: salt,
                privateA: privA,
                publicA: pubA,
                serverB: .zero
            )
        )
    }

    func testConstantTimeEqual() {
        XCTAssertTrue(GSASRPClient.constantTimeEqual(Data([1, 2, 3]), Data([1, 2, 3])))
        XCTAssertFalse(GSASRPClient.constantTimeEqual(Data([1, 2, 3]), Data([1, 2, 4])))
        XCTAssertFalse(GSASRPClient.constantTimeEqual(Data([1, 2]), Data([1, 2, 3])))
    }
}

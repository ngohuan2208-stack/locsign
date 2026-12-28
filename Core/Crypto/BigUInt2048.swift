import Foundation

/// Minimal, zero-dependency, pure-Swift unsigned arbitrary-precision integer
/// tailored for RFC 5054 2048-bit SRP-6a modular arithmetic (`modExp`, add, sub, mul, mod).
/// Uses little-endian `UInt32` limbs so `UInt64` holds every intermediate product without overflow.
public struct SRPBigUInt: Equatable, Sendable {
    /// Little-endian limbs: `limbs[0]` is least significant.
    private var limbs: [UInt32]

    public static let zero = SRPBigUInt(limbs: [])
    public static let one = SRPBigUInt(limbs: [1])

    private init(limbs: [UInt32]) {
        var normalized = limbs
        while let last = normalized.last, last == 0 {
            normalized.removeLast()
        }
        self.limbs = normalized
    }

    public init(_ value: UInt64) {
        if value == 0 {
            self.limbs = []
        } else {
            let lo = UInt32(truncatingIfNeeded: value)
            let hi = UInt32(truncatingIfNeeded: value >> 32)
            self.limbs = hi == 0 ? [lo] : [lo, hi]
        }
    }

    public init(bigEndian data: Data) {
        let bytes = Array(data)
        var limbs: [UInt32] = []
        var i = bytes.count
        while i > 0 {
            let start = max(0, i - 4)
            var limb: UInt32 = 0
            for j in start..<i {
                limb = (limb << 8) | UInt32(bytes[j])
            }
            limbs.append(limb)
            i = start
        }
        self.init(limbs: limbs)
    }

    public init?(hex: String) {
        let clean = hex.filter { !$0.isWhitespace }
        guard clean.count % 2 == 0 else { return nil }
        var bytes = Data()
        bytes.reserveCapacity(clean.count / 2)
        var index = clean.startIndex
        while index < clean.endIndex {
            let next = clean.index(index, offsetBy: 2)
            guard let byte = UInt8(clean[index..<next], radix: 16) else { return nil }
            bytes.append(byte)
            index = next
        }
        self.init(bigEndian: bytes)
    }

    public var isZero: Bool { limbs.isEmpty }
    public var isOdd: Bool { (limbs.first ?? 0) & 1 == 1 }

    public var bitWidth: Int {
        guard let last = limbs.last else { return 0 }
        return (limbs.count - 1) * 32 + (32 - last.leadingZeroBitCount)
    }

    public func bit(at index: Int) -> Bool {
        let limbIndex = index / 32
        let bitIndex = index % 32
        guard limbIndex < limbs.count else { return false }
        return (limbs[limbIndex] & (1 << bitIndex)) != 0
    }

    public func bigEndianBytes(paddedTo length: Int? = nil) -> Data {
        var bytes: [UInt8] = []
        bytes.reserveCapacity(limbs.count * 4)
        for limb in limbs.reversed() {
            bytes.append(UInt8((limb >> 24) & 0xFF))
            bytes.append(UInt8((limb >> 16) & 0xFF))
            bytes.append(UInt8((limb >> 8) & 0xFF))
            bytes.append(UInt8(limb & 0xFF))
        }
        while let first = bytes.first, first == 0 {
            bytes.removeFirst()
        }
        if let length, bytes.count < length {
            bytes = Array(repeating: 0, count: length - bytes.count) + bytes
        }
        return Data(bytes)
    }

    // MARK: - Comparison

    public static func compare(_ a: SRPBigUInt, _ b: SRPBigUInt) -> ComparisonResult {
        if a.limbs.count != b.limbs.count {
            return a.limbs.count < b.limbs.count ? .orderedAscending : .orderedDescending
        }
        for i in stride(from: a.limbs.count - 1, through: 0, by: -1) {
            if a.limbs[i] != b.limbs[i] {
                return a.limbs[i] < b.limbs[i] ? .orderedAscending : .orderedDescending
            }
        }
        return .orderedSame
    }

    public static func < (lhs: SRPBigUInt, rhs: SRPBigUInt) -> Bool {
        compare(lhs, rhs) == .orderedAscending
    }

    public static func >= (lhs: SRPBigUInt, rhs: SRPBigUInt) -> Bool {
        compare(lhs, rhs) != .orderedAscending
    }

    // MARK: - Arithmetic

    public static func add(_ a: SRPBigUInt, _ b: SRPBigUInt) -> SRPBigUInt {
        let count = max(a.limbs.count, b.limbs.count)
        var result: [UInt32] = []
        result.reserveCapacity(count + 1)
        var carry: UInt64 = 0
        for i in 0..<count {
            let av = i < a.limbs.count ? UInt64(a.limbs[i]) : 0
            let bv = i < b.limbs.count ? UInt64(b.limbs[i]) : 0
            let sum = av + bv + carry
            result.append(UInt32(truncatingIfNeeded: sum))
            carry = sum >> 32
        }
        if carry != 0 {
            result.append(UInt32(truncatingIfNeeded: carry))
        }
        return SRPBigUInt(limbs: result)
    }

    /// Assumes `a >= b`. Returns `.zero` if `a < b`.
    public static func subtract(_ a: SRPBigUInt, _ b: SRPBigUInt) -> SRPBigUInt {
        guard a >= b else { return .zero }
        var result: [UInt32] = []
        result.reserveCapacity(a.limbs.count)
        var borrow: Int64 = 0
        for i in 0..<a.limbs.count {
            let av = Int64(a.limbs[i])
            let bv = i < b.limbs.count ? Int64(b.limbs[i]) : 0
            var diff = av - bv - borrow
            if diff < 0 {
                diff += 1 << 32
                borrow = 1
            } else {
                borrow = 0
            }
            result.append(UInt32(truncatingIfNeeded: diff))
        }
        return SRPBigUInt(limbs: result)
    }

    public static func multiply(_ a: SRPBigUInt, _ b: SRPBigUInt) -> SRPBigUInt {
        guard !a.isZero && !b.isZero else { return .zero }
        var result = Array(repeating: UInt32(0), count: a.limbs.count + b.limbs.count)
        for i in 0..<a.limbs.count {
            var carry: UInt64 = 0
            let av = UInt64(a.limbs[i])
            for j in 0..<b.limbs.count {
                let prod = av * UInt64(b.limbs[j]) + UInt64(result[i + j]) + carry
                result[i + j] = UInt32(truncatingIfNeeded: prod)
                carry = prod >> 32
            }
            var idx = i + b.limbs.count
            while carry != 0 {
                let sum = UInt64(result[idx]) + carry
                result[idx] = UInt32(truncatingIfNeeded: sum)
                carry = sum >> 32
                idx += 1
            }
        }
        return SRPBigUInt(limbs: result)
    }

    /// Computes `a << 1` (plus optional carry bit `lsb`).
    private func shiftedLeftByOne(insertingLSB lsb: Bool) -> SRPBigUInt {
        var result: [UInt32] = []
        result.reserveCapacity(limbs.count + 1)
        var carry: UInt32 = lsb ? 1 : 0
        for limb in limbs {
            let nextCarry = limb >> 31
            result.append((limb << 1) | carry)
            carry = nextCarry
        }
        if carry != 0 {
            result.append(carry)
        }
        return SRPBigUInt(limbs: result)
    }

    /// Computes `a mod m` using binary long division (simple, exact, zero overflow risk).
    public static func mod(_ a: SRPBigUInt, _ m: SRPBigUInt) -> SRPBigUInt {
        precondition(!m.isZero, "Modulo by zero")
        if a < m { return a }
        var remainder = SRPBigUInt.zero
        for i in stride(from: a.bitWidth - 1, through: 0, by: -1) {
            remainder = remainder.shiftedLeftByOne(insertingLSB: a.bit(at: i))
            if remainder >= m {
                remainder = subtract(remainder, m)
            }
        }
        return remainder
    }

    public static func addMod(_ a: SRPBigUInt, _ b: SRPBigUInt, _ m: SRPBigUInt) -> SRPBigUInt {
        mod(add(a, b), m)
    }

    public static func subMod(_ a: SRPBigUInt, _ b: SRPBigUInt, _ m: SRPBigUInt) -> SRPBigUInt {
        let am = mod(a, m)
        let bm = mod(b, m)
        if am >= bm {
            return subtract(am, bm)
        }
        return subtract(add(am, m), bm)
    }

    public static func mulMod(_ a: SRPBigUInt, _ b: SRPBigUInt, _ m: SRPBigUInt) -> SRPBigUInt {
        mod(multiply(a, b), m)
    }

    /// Computes `(base ^ exponent) mod modulus` via binary square-and-multiply.
    public static func modExp(_ base: SRPBigUInt, _ exponent: SRPBigUInt, _ modulus: SRPBigUInt) -> SRPBigUInt {
        precondition(!modulus.isZero, "Modulo by zero")
        if modulus == .one { return .zero }
        var result = SRPBigUInt.one
        var b = mod(base, modulus)
        let totalBits = exponent.bitWidth
        for i in 0..<totalBits {
            if exponent.bit(at: i) {
                result = mulMod(result, b, modulus)
            }
            if i + 1 < totalBits {
                b = mulMod(b, b, modulus)
            }
        }
        return result
    }
}

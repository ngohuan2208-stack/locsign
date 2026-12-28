#include "srp_bigint.h"
#include <string.h>

/*
 * 64-bit limb representation (little-endian: limbs[0] is least significant).
 * 64 limbs = 4096 bits = 512 bytes, enough to hold the full product of two 2048-bit integers
 * without overflow, and fast on 64-bit ARM64 / x86_64 using native __uint128_t.
 */
#define SRP_LIMBS 64
#define SRP_WIDE_LIMBS (SRP_LIMBS + 1)

typedef struct {
    uint64_t limbs[SRP_LIMBS];
} srp_uint;

static void srp_secure_zero(void *ptr, size_t len) {
    volatile uint8_t *p = (volatile uint8_t *)ptr;
    while (len-- > 0) {
        *p++ = 0;
    }
}

static void srp_zero(srp_uint *x) {
    memset(x->limbs, 0, sizeof(x->limbs));
}

static void srp_set_one(srp_uint *x) {
    srp_zero(x);
    x->limbs[0] = 1ULL;
}

static int srp_is_zero(const srp_uint *x) {
    uint64_t acc = 0;
    for (int i = 0; i < SRP_LIMBS; i++) {
        acc |= x->limbs[i];
    }
    return acc == 0;
}

static int srp_cmp(const srp_uint *a, const srp_uint *b) {
    for (int i = SRP_LIMBS - 1; i >= 0; i--) {
        if (a->limbs[i] != b->limbs[i]) {
            return (a->limbs[i] < b->limbs[i]) ? -1 : 1;
        }
    }
    return 0;
}

static int srp_bit_length(const srp_uint *x) {
    for (int i = SRP_LIMBS - 1; i >= 0; i--) {
        if (x->limbs[i] != 0) {
            return i * 64 + (64 - __builtin_clzll(x->limbs[i]));
        }
    }
    return 0;
}

static int srp_get_bit(const srp_uint *x, int bit_index) {
    if (bit_index < 0 || bit_index >= SRP_LIMBS * 64) {
        return 0;
    }
    return (int)((x->limbs[bit_index >> 6] >> (bit_index & 63)) & 1ULL);
}

static int srp_from_be(srp_uint *out, const uint8_t *bytes, size_t len) {
    if (out == NULL || (bytes == NULL && len > 0) || len > SRP_MAX_BYTES) {
        return -1;
    }
    srp_zero(out);
    if (len == 0) {
        return 0;
    }
    for (size_t i = 0; i < len; i++) {
        uint8_t b = bytes[len - 1 - i];
        size_t limb_idx = i >> 3;
        size_t shift = (i & 7) << 3;
        out->limbs[limb_idx] |= ((uint64_t)b) << shift;
    }
    return 0;
}

static int srp_to_be(const srp_uint *in, uint8_t *out, size_t out_len) {
    if (in == NULL || out == NULL) {
        return -1;
    }
    /* Ensure the value fits in out_len bytes */
    int bits = srp_bit_length(in);
    if ((size_t)((bits + 7) / 8) > out_len) {
        return -2;
    }
    memset(out, 0, out_len);
    for (size_t i = 0; i < out_len; i++) {
        size_t limb_idx = i >> 3;
        if (limb_idx >= SRP_LIMBS) {
            break;
        }
        size_t shift = (i & 7) << 3;
        out[out_len - 1 - i] = (uint8_t)((in->limbs[limb_idx] >> shift) & 0xFFU);
    }
    return 0;
}

/* Returns carry (0 or 1). */
static uint64_t srp_add_raw(srp_uint *out, const srp_uint *a, const srp_uint *b) {
    __uint128_t carry = 0;
    for (int i = 0; i < SRP_LIMBS; i++) {
        __uint128_t sum = (__uint128_t)a->limbs[i] + (__uint128_t)b->limbs[i] + carry;
        out->limbs[i] = (uint64_t)sum;
        carry = sum >> 64;
    }
    return (uint64_t)carry;
}

/* Assumes a >= b. Returns borrow (0 or 1). */
static uint64_t srp_sub_raw(srp_uint *out, const srp_uint *a, const srp_uint *b) {
    __uint128_t borrow = 0;
    for (int i = 0; i < SRP_LIMBS; i++) {
        __uint128_t ai = (__uint128_t)a->limbs[i];
        __uint128_t bi = (__uint128_t)b->limbs[i] + borrow;
        if (ai < bi) {
            out->limbs[i] = (uint64_t)(((__uint128_t)1 << 64) + ai - bi);
            borrow = 1;
        } else {
            out->limbs[i] = (uint64_t)(ai - bi);
            borrow = 0;
        }
    }
    return (uint64_t)borrow;
}

/* Exact binary long-division modulo: out = a mod m (supports full 4096-bit a). */
static void srp_mod_limbs(srp_uint *out, const uint64_t *a_limbs, int a_limb_count, const srp_uint *m) {
    srp_uint rem;
    srp_zero(&rem);

    /* Find highest non-zero bit of a */
    int highest_bit = -1;
    for (int i = a_limb_count - 1; i >= 0; i--) {
        if (a_limbs[i] != 0) {
            highest_bit = i * 64 + (63 - __builtin_clzll(a_limbs[i]));
            break;
        }
    }

    for (int bit = highest_bit; bit >= 0; bit--) {
        uint64_t carry = (uint64_t)((a_limbs[bit >> 6] >> (bit & 63)) & 1ULL);
        uint64_t top_carry = 0;
        for (int i = 0; i < SRP_LIMBS; i++) {
            uint64_t next_carry = rem.limbs[i] >> 63;
            rem.limbs[i] = (rem.limbs[i] << 1) | carry;
            carry = next_carry;
        }
        top_carry = carry;
        if (top_carry || srp_cmp(&rem, m) >= 0) {
            srp_sub_raw(&rem, &rem, m);
        }
    }

    *out = rem;
}

static void srp_mod(srp_uint *out, const srp_uint *a, const srp_uint *m) {
    if (srp_cmp(a, m) < 0) {
        *out = *a;
        return;
    }
    srp_mod_limbs(out, a->limbs, SRP_LIMBS, m);
}

static void srp_add_mod(srp_uint *out, const srp_uint *a, const srp_uint *b, const srp_uint *m) {
    srp_uint am, bm, sum;
    srp_mod(&am, a, m);
    srp_mod(&bm, b, m);
    uint64_t carry = srp_add_raw(&sum, &am, &bm);
    if (carry || srp_cmp(&sum, m) >= 0) {
        srp_sub_raw(&sum, &sum, m);
    }
    *out = sum;
}

static void srp_sub_mod(srp_uint *out, const srp_uint *a, const srp_uint *b, const srp_uint *m) {
    srp_uint am, bm;
    srp_mod(&am, a, m);
    srp_mod(&bm, b, m);
    if (srp_cmp(&am, &bm) >= 0) {
        srp_sub_raw(out, &am, &bm);
    } else {
        srp_uint tmp;
        srp_add_raw(&tmp, &am, m);
        srp_sub_raw(out, &tmp, &bm);
        srp_secure_zero(&tmp, sizeof(tmp));
    }
}

/* Full product multiplication followed by exact modular reduction (supports up to 4096-bit products). */
static void srp_mul_mod(srp_uint *out, const srp_uint *a, const srp_uint *b, const srp_uint *m) {
    srp_uint am, bm;
    srp_mod(&am, a, m);
    srp_mod(&bm, b, m);

    /* Fast path: count active limbs */
    int a_len = 0, b_len = 0;
    for (int i = SRP_LIMBS - 1; i >= 0; i--) {
        if (am.limbs[i] != 0) { a_len = i + 1; break; }
    }
    for (int i = SRP_LIMBS - 1; i >= 0; i--) {
        if (bm.limbs[i] != 0) { b_len = i + 1; break; }
    }
    if (a_len == 0 || b_len == 0) {
        srp_zero(out);
        return;
    }

    uint64_t prod[SRP_LIMBS * 2];
    memset(prod, 0, sizeof(prod));

    for (int i = 0; i < a_len; i++) {
        __uint128_t carry = 0;
        __uint128_t ai = (__uint128_t)am.limbs[i];
        for (int j = 0; j < b_len; j++) {
            __uint128_t cur = ai * (__uint128_t)bm.limbs[j] + (__uint128_t)prod[i + j] + carry;
            prod[i + j] = (uint64_t)cur;
            carry = cur >> 64;
        }
        int idx = i + b_len;
        while (carry != 0 && idx < SRP_LIMBS * 2) {
            __uint128_t cur = (__uint128_t)prod[idx] + carry;
            prod[idx] = (uint64_t)cur;
            carry = cur >> 64;
            idx++;
        }
    }

    srp_mod_limbs(out, prod, a_len + b_len, m);
    srp_secure_zero(prod, sizeof(prod));
    srp_secure_zero(&am, sizeof(am));
    srp_secure_zero(&bm, sizeof(bm));
}

/*
 * Fast 2048-bit modular exponentiation using Montgomery multiplication when `mod` is odd
 * (RFC 5054 prime N is always odd!), falling back to exact srp_mul_mod for even moduli.
 */
static uint64_t srp_mont_inv64(uint64_t n0) {
    /* Computes -n0^(-1) mod 2^64 via Newton's method */
    uint64_t inv = 1ULL;
    for (int i = 0; i < 6; i++) {
        inv *= 2ULL - n0 * inv;
    }
    return ~inv + 1ULL;
}

static void srp_mont_mul(
    srp_uint *out,
    const srp_uint *a,
    const srp_uint *b,
    const srp_uint *m,
    int n_limbs,
    uint64_t m_inv
) {
    /* CIOS (Coarsely Integrated Operand Scanning) Montgomery multiplication */
    uint64_t t[SRP_LIMBS + 2];
    memset(t, 0, sizeof(t));

    for (int i = 0; i < n_limbs; i++) {
        __uint128_t carry = 0;
        __uint128_t ai = (__uint128_t)a->limbs[i];
        for (int j = 0; j < n_limbs; j++) {
            __uint128_t cur = (__uint128_t)t[j] + ai * (__uint128_t)b->limbs[j] + carry;
            t[j] = (uint64_t)cur;
            carry = cur >> 64;
        }
        __uint128_t sum_hi = (__uint128_t)t[n_limbs] + carry;
        t[n_limbs] = (uint64_t)sum_hi;
        t[n_limbs + 1] = (uint64_t)(sum_hi >> 64);

        uint64_t u = t[0] * m_inv;
        __uint128_t m_carry = ((__uint128_t)t[0] + (__uint128_t)u * (__uint128_t)m->limbs[0]) >> 64;
        for (int j = 1; j < n_limbs; j++) {
            __uint128_t cur = (__uint128_t)t[j] + (__uint128_t)u * (__uint128_t)m->limbs[j] + m_carry;
            t[j - 1] = (uint64_t)cur;
            m_carry = cur >> 64;
        }
        __uint128_t tail = (__uint128_t)t[n_limbs] + m_carry;
        t[n_limbs - 1] = (uint64_t)tail;
        t[n_limbs] = t[n_limbs + 1] + (uint64_t)(tail >> 64);
        t[n_limbs + 1] = 0;
    }

    srp_uint res;
    srp_zero(&res);
    for (int i = 0; i < n_limbs; i++) {
        res.limbs[i] = t[i];
    }
    if (t[n_limbs] != 0 || srp_cmp(&res, m) >= 0) {
        srp_sub_raw(&res, &res, m);
    }
    *out = res;
    srp_secure_zero(t, sizeof(t));
}

static void srp_mod_exp(srp_uint *out, const srp_uint *base, const srp_uint *exp, const srp_uint *m) {
    srp_uint one;
    srp_set_one(&one);
    if (srp_cmp(m, &one) == 0) {
        srp_zero(out);
        return;
    }
    int exp_bits = srp_bit_length(exp);
    if (exp_bits == 0) {
        *out = one;
        return;
    }

    int n_limbs = 0;
    for (int i = SRP_LIMBS - 1; i >= 0; i--) {
        if (m->limbs[i] != 0) { n_limbs = i + 1; break; }
    }

    /* Fast Montgomery path for odd modulus (always true for RFC 5054 2048-bit prime N) */
    if ((m->limbs[0] & 1ULL) == 1ULL && n_limbs <= SRP_LIMBS / 2) {
        uint64_t m_inv = srp_mont_inv64(m->limbs[0]);

        /* R^2 mod m where R = 2^(64 * n_limbs) */
        srp_uint r2;
        srp_zero(&r2);
        r2.limbs[0] = 1ULL;
        int shift_bits = 2 * 64 * n_limbs;
        for (int i = 0; i < shift_bits; i++) {
            srp_add_mod(&r2, &r2, &r2, m);
        }

        srp_uint b_mod;
        srp_mod(&b_mod, base, m);

        srp_uint acc, b_mont;
        srp_mont_mul(&acc, &one, &r2, m, n_limbs, m_inv);
        srp_mont_mul(&b_mont, &b_mod, &r2, m, n_limbs, m_inv);

        for (int i = exp_bits - 1; i >= 0; i--) {
            srp_mont_mul(&acc, &acc, &acc, m, n_limbs, m_inv);
            if (srp_get_bit(exp, i)) {
                srp_mont_mul(&acc, &acc, &b_mont, m, n_limbs, m_inv);
            }
        }

        srp_mont_mul(out, &acc, &one, m, n_limbs, m_inv);
        srp_secure_zero(&acc, sizeof(acc));
        srp_secure_zero(&b_mont, sizeof(b_mont));
        srp_secure_zero(&b_mod, sizeof(b_mod));
        srp_secure_zero(&r2, sizeof(r2));
        return;
    }

    /* Generic fallback for even moduli */
    srp_uint result;
    srp_set_one(&result);
    srp_uint b;
    srp_mod(&b, base, m);

    for (int i = 0; i < exp_bits; i++) {
        if (srp_get_bit(exp, i)) {
            srp_mul_mod(&result, &result, &b, m);
        }
        if (i + 1 < exp_bits) {
            srp_mul_mod(&b, &b, &b, m);
        }
    }

    *out = result;
    srp_secure_zero(&result, sizeof(result));
    srp_secure_zero(&b, sizeof(b));
}

/* MARK: - Public API */

int srp_be_is_zero_mod(
    const uint8_t *a, size_t a_len,
    const uint8_t *mod, size_t mod_len
) {
    srp_uint av, mv, rem;
    if (srp_from_be(&av, a, a_len) != 0 || srp_from_be(&mv, mod, mod_len) != 0) {
        return -1;
    }
    if (srp_is_zero(&mv)) {
        return -1;
    }
    srp_mod(&rem, &av, &mv);
    int zero = srp_is_zero(&rem);
    srp_secure_zero(&av, sizeof(av));
    srp_secure_zero(&rem, sizeof(rem));
    return zero;
}

int srp_be_add_mod(
    const uint8_t *a, size_t a_len,
    const uint8_t *b, size_t b_len,
    const uint8_t *mod, size_t mod_len,
    uint8_t *out, size_t out_len
) {
    srp_uint av, bv, mv, res;
    if (srp_from_be(&av, a, a_len) != 0 || srp_from_be(&bv, b, b_len) != 0 || srp_from_be(&mv, mod, mod_len) != 0) {
        return -1;
    }
    if (srp_is_zero(&mv)) {
        return -1;
    }
    srp_add_mod(&res, &av, &bv, &mv);
    int rc = srp_to_be(&res, out, out_len);
    srp_secure_zero(&av, sizeof(av));
    srp_secure_zero(&bv, sizeof(bv));
    srp_secure_zero(&res, sizeof(res));
    return rc;
}

int srp_be_sub_mod(
    const uint8_t *a, size_t a_len,
    const uint8_t *b, size_t b_len,
    const uint8_t *mod, size_t mod_len,
    uint8_t *out, size_t out_len
) {
    srp_uint av, bv, mv, res;
    if (srp_from_be(&av, a, a_len) != 0 || srp_from_be(&bv, b, b_len) != 0 || srp_from_be(&mv, mod, mod_len) != 0) {
        return -1;
    }
    if (srp_is_zero(&mv)) {
        return -1;
    }
    srp_sub_mod(&res, &av, &bv, &mv);
    int rc = srp_to_be(&res, out, out_len);
    srp_secure_zero(&av, sizeof(av));
    srp_secure_zero(&bv, sizeof(bv));
    srp_secure_zero(&res, sizeof(res));
    return rc;
}

int srp_be_mul_mod(
    const uint8_t *a, size_t a_len,
    const uint8_t *b, size_t b_len,
    const uint8_t *mod, size_t mod_len,
    uint8_t *out, size_t out_len
) {
    srp_uint av, bv, mv, res;
    if (srp_from_be(&av, a, a_len) != 0 || srp_from_be(&bv, b, b_len) != 0 || srp_from_be(&mv, mod, mod_len) != 0) {
        return -1;
    }
    if (srp_is_zero(&mv)) {
        return -1;
    }
    srp_mul_mod(&res, &av, &bv, &mv);
    int rc = srp_to_be(&res, out, out_len);
    srp_secure_zero(&av, sizeof(av));
    srp_secure_zero(&bv, sizeof(bv));
    srp_secure_zero(&res, sizeof(res));
    return rc;
}

int srp_be_mod_exp(
    const uint8_t *base, size_t base_len,
    const uint8_t *exp, size_t exp_len,
    const uint8_t *mod, size_t mod_len,
    uint8_t *out, size_t out_len
) {
    srp_uint bv, ev, mv, res;
    if (srp_from_be(&bv, base, base_len) != 0 || srp_from_be(&ev, exp, exp_len) != 0 || srp_from_be(&mv, mod, mod_len) != 0) {
        return -1;
    }
    if (srp_is_zero(&mv)) {
        return -1;
    }
    srp_mod_exp(&res, &bv, &ev, &mv);
    int rc = srp_to_be(&res, out, out_len);
    srp_secure_zero(&bv, sizeof(bv));
    srp_secure_zero(&ev, sizeof(ev));
    srp_secure_zero(&res, sizeof(res));
    return rc;
}

int srp_compute_shared_secret(
    const uint8_t *N, size_t N_len,
    const uint8_t *g, size_t g_len,
    const uint8_t *k, size_t k_len,
    const uint8_t *a, size_t a_len,
    const uint8_t *B, size_t B_len,
    const uint8_t *u, size_t u_len,
    const uint8_t *x, size_t x_len,
    uint8_t *out_S, size_t out_len
) {
    srp_uint Nv, gv, kv, av, Bv, uv, xv;
    srp_uint gx, kgx, base, ux, exp, S;
    int rc = -1;

    if (srp_from_be(&Nv, N, N_len) != 0 ||
        srp_from_be(&gv, g, g_len) != 0 ||
        srp_from_be(&kv, k, k_len) != 0 ||
        srp_from_be(&av, a, a_len) != 0 ||
        srp_from_be(&Bv, B, B_len) != 0 ||
        srp_from_be(&uv, u, u_len) != 0 ||
        srp_from_be(&xv, x, x_len) != 0) {
        goto cleanup;
    }

    if (srp_is_zero(&Nv)) {
        goto cleanup;
    }

    /* RFC 5054 safety checks: abort if B mod N == 0 or u == 0 */
    {
        srp_uint Bmod;
        srp_mod(&Bmod, &Bv, &Nv);
        int bad_B = srp_is_zero(&Bmod);
        srp_secure_zero(&Bmod, sizeof(Bmod));
        if (bad_B || srp_is_zero(&uv)) {
            goto cleanup;
        }
    }

    /* gx = g^x mod N */
    srp_mod_exp(&gx, &gv, &xv, &Nv);
    /* kgx = (k * gx) mod N */
    srp_mul_mod(&kgx, &kv, &gx, &Nv);
    /* base = (B - kgx) mod N */
    srp_sub_mod(&base, &Bv, &kgx, &Nv);

    /* exp = a + u * x (exact integer sum; u is 256-bit, x is 256-bit -> u*x is 512-bit, fits easily in 4096-bit) */
    srp_zero(&ux);
    {
        uint64_t prod[SRP_LIMBS * 2];
        memset(prod, 0, sizeof(prod));
        int u_len_l = 0, x_len_l = 0;
        for (int i = SRP_LIMBS - 1; i >= 0; i--) {
            if (uv.limbs[i] != 0) { u_len_l = i + 1; break; }
        }
        for (int i = SRP_LIMBS - 1; i >= 0; i--) {
            if (xv.limbs[i] != 0) { x_len_l = i + 1; break; }
        }
        if (u_len_l + x_len_l > SRP_LIMBS) {
            srp_secure_zero(prod, sizeof(prod));
            goto cleanup;
        }
        for (int i = 0; i < u_len_l; i++) {
            __uint128_t carry = 0;
            for (int j = 0; j < x_len_l; j++) {
                __uint128_t cur = (__uint128_t)uv.limbs[i] * (__uint128_t)xv.limbs[j] + (__uint128_t)prod[i + j] + carry;
                prod[i + j] = (uint64_t)cur;
                carry = cur >> 64;
            }
            int idx = i + x_len_l;
            while (carry != 0 && idx < SRP_LIMBS) {
                __uint128_t cur = (__uint128_t)prod[idx] + carry;
                prod[idx] = (uint64_t)cur;
                carry = cur >> 64;
                idx++;
            }
        }
        memcpy(ux.limbs, prod, sizeof(ux.limbs));
        srp_secure_zero(prod, sizeof(prod));
    }

    if (srp_add_raw(&exp, &av, &ux) != 0) {
        goto cleanup;
    }

    /* S = base^exp mod N */
    srp_mod_exp(&S, &base, &exp, &Nv);
    rc = srp_to_be(&S, out_S, out_len);

cleanup:
    srp_secure_zero(&av, sizeof(av));
    srp_secure_zero(&xv, sizeof(xv));
    srp_secure_zero(&gx, sizeof(gx));
    srp_secure_zero(&kgx, sizeof(kgx));
    srp_secure_zero(&base, sizeof(base));
    srp_secure_zero(&ux, sizeof(ux));
    srp_secure_zero(&exp, sizeof(exp));
    srp_secure_zero(&S, sizeof(S));
    return rc;
}

int srp_ct_equal(const uint8_t *a, const uint8_t *b, size_t len) {
    if (a == NULL || b == NULL) {
        return 0;
    }
    uint8_t diff = 0;
    for (size_t i = 0; i < len; i++) {
        diff |= (uint8_t)(a[i] ^ b[i]);
    }
    return diff == 0;
}

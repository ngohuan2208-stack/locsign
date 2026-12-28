#ifndef LOCSIGN_SRP_BIGINT_H
#define LOCSIGN_SRP_BIGINT_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

/**
 * Fixed-width 2048-bit (256-byte) big-endian modular arithmetic core for Apple GSA SRP-6a.
 * Uses 64-bit limbs with __uint128_t (native on ARM64 & x86_64) and zero heap allocations.
 *
 * All byte buffers are interpreted as unsigned big-endian integers.
 * All functions return 0 on success, non-zero on error (e.g., invalid pointer, zero modulus,
 * or buffer larger than SRP_MAX_BYTES).
 */

#define SRP_GROUP_BYTES 256
#define SRP_MAX_BYTES   512

/** Returns 1 if `a == 0 mod mod`, 0 otherwise, or -1 on error. */
int srp_be_is_zero_mod(
    const uint8_t *a, size_t a_len,
    const uint8_t *mod, size_t mod_len
);

/** Computes `out = (a + b) mod mod`, left-padded to `out_len` big-endian bytes. */
int srp_be_add_mod(
    const uint8_t *a, size_t a_len,
    const uint8_t *b, size_t b_len,
    const uint8_t *mod, size_t mod_len,
    uint8_t *out, size_t out_len
);

/** Computes `out = (a - b) mod mod`, left-padded to `out_len` big-endian bytes. */
int srp_be_sub_mod(
    const uint8_t *a, size_t a_len,
    const uint8_t *b, size_t b_len,
    const uint8_t *mod, size_t mod_len,
    uint8_t *out, size_t out_len
);

/** Computes `out = (a * b) mod mod`, left-padded to `out_len` big-endian bytes. */
int srp_be_mul_mod(
    const uint8_t *a, size_t a_len,
    const uint8_t *b, size_t b_len,
    const uint8_t *mod, size_t mod_len,
    uint8_t *out, size_t out_len
);

/** Computes `out = (base ^ exp) mod mod`, left-padded to `out_len` big-endian bytes. */
int srp_be_mod_exp(
    const uint8_t *base, size_t base_len,
    const uint8_t *exp, size_t exp_len,
    const uint8_t *mod, size_t mod_len,
    uint8_t *out, size_t out_len
);

/**
 * Computes the SRP-6a shared secret:
 *   S = (B - k * (g^x mod N))^(a + u * x) mod N
 * All intermediate sensitive buffers are securely zeroed before returning.
 * `out_S` is written as `out_len` (typically 256) big-endian zero-padded bytes.
 */
int srp_compute_shared_secret(
    const uint8_t *N, size_t N_len,
    const uint8_t *g, size_t g_len,
    const uint8_t *k, size_t k_len,
    const uint8_t *a, size_t a_len,
    const uint8_t *B, size_t B_len,
    const uint8_t *u, size_t u_len,
    const uint8_t *x, size_t x_len,
    uint8_t *out_S, size_t out_len
);

/** Constant-time byte comparison. Returns 1 if equal, 0 otherwise. */
int srp_ct_equal(const uint8_t *a, const uint8_t *b, size_t len);

#ifdef __cplusplus
}
#endif

#endif /* LOCSIGN_SRP_BIGINT_H */

#ifndef LIFEQUEST_IA45_H
#define LIFEQUEST_IA45_H
#include <stddef.h>
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif
/* ABI 4501. All lengths are element counts. All arrays must be nonnull,
 * initialized, contiguous, naturally aligned and live for the duration of
 * the call. The output must be writable and may not alias either input.
 * The caller validates finite weights before their first use.
 * nw = 525365 float32 weights, layout in rust45.py:_layout and _pack.
 * nt = 13*n int64 indices, n in 1..2048. Each row has a word [0,4096)
 * followed by twelve character indices [0,2048).
 * no = 96*n (hidden) or 117*n (hidden, labels, boundaries, in separate
 * contiguous row-major blocks n*96, n*19 and n*2).
 * Returns 0 on success. Ignore output after errors: 1 layout, 2 indices,
 * 3 non-finite result, 4 caught Rust panic. No pointer is retained.
 */
uint32_t lq45_abi(void);
int32_t lq45_infer(const float *weights, size_t nw, const int64_t *tokens,
                   size_t nt, float *out, size_t no);
#ifdef __cplusplus
}
#endif
#endif

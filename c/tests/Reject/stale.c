/* MUST FAIL (Reject.Stale): not the bytes that the hand-written unit records. */
#include <stdint.h>

uint64_t vx_reject_stale(uint64_t x) { return x + 1; }

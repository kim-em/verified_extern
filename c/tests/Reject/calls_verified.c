/* MUST FAIL (Reject.CallsVerified): a reference to another unit's verified symbol, with a
   declaration the reader never sees. */
#include <stdint.h>

uint64_t vx_fnv1a_word(uint64_t w);
uint64_t vx_reject_calls_verified(uint64_t x) { return vx_fnv1a_word(x) + 1; }

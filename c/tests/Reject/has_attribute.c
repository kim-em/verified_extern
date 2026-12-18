/* MUST FAIL (Reject.HasAttribute): clang answers __has_attribute itself. */
#include <stdint.h>

#if __has_attribute(cold)
uint64_t vx_reject_has_attribute(uint64_t x) { return x; }
#else
uint64_t vx_reject_has_attribute(uint64_t x) { return x + 1; }
#endif

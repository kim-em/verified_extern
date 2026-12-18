/* MUST FAIL (Reject.Dialect): its manifest gives the dialect c17. */
#include <stdint.h>

uint64_t vx_reject_dialect(uint64_t x) { return x; }

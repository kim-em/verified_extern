/* MUST FAIL (Reject.Debug): its manifest does not define NDEBUG. */
#include <stdint.h>

uint64_t vx_reject_debug(uint64_t x) { return x; }

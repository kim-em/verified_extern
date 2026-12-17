/* MUST FAIL (Reject.Warning): a `#warning`, which preprocessing alone would let through. */
#include <stdint.h>
#warning "reject: a preprocessor warning"
uint64_t vx_reject_warning(uint64_t x) { return x; }

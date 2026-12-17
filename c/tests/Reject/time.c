/* MUST FAIL (Reject.Time): `__TIME__` differs from one build to the next. */
#include <stdint.h>

uint64_t vx_reject_time(uint64_t x) { return x + sizeof(__TIME__); }

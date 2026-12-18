/* One unit, two bindings with different compilers (RejectLvcc.Mixed). */
#include <stdint.h>

uint64_t vx_reject_mixed_f(uint64_t x) { return x; }
uint64_t vx_reject_mixed_g(uint64_t x) { return x + 1; }

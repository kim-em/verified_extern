/* MUST FAIL (Reject.WrongType): the type differs from EmitC's prototype. */
#include <stdint.h>

uint32_t vx_reject_wrong_type(uint32_t x) { return x + 1; }

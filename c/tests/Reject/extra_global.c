/* MUST FAIL (Reject.ExtraGlobal): `reject_extra_helper` is a global definition, not `static`. Its
   own prototype keeps `-Wmissing-prototypes` quiet, so the object check is what refuses it. */
#include <stdint.h>

uint64_t reject_extra_helper(uint64_t x);
uint64_t reject_extra_helper(uint64_t x) { return x * 3; }

uint64_t vx_reject_extra_global(uint64_t x) { return reject_extra_helper(x); }

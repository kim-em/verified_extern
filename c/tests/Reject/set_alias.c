/* MUST FAIL (Reject.SetAlias): an assembler `.set` gives the bound function a second (local)
   name; the object check refuses another symbol at its address. */
#include <stdint.h>

uint64_t vx_reject_set_alias(uint64_t x) { return x + 1; }
__asm__(".set reject_second_name, vx_reject_set_alias");

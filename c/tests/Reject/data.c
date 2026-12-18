/* MUST FAIL (Reject.Data): `vx_reject_data` is a data object, named by an assembler label, so the
   declaration EmitC writes does not conflict with it; the object check refuses a non-`FUNC`. */
#include <stdint.h>

const uint64_t reject_table __asm__("vx_reject_data") = 3;

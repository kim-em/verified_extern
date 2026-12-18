/* MUST FAIL (Reject.AsmLabel): `reject_other` takes and returns 32 bits, but the assembler label
   names its definition `vx_reject_asm_label`, whose EmitC declaration (64 bits) it never meets. */
#include <stdint.h>

uint32_t reject_other(uint32_t x) __asm__("vx_reject_asm_label");
uint32_t reject_other(uint32_t x) { return x + 1; }

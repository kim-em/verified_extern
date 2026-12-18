#line 1 "<built-in>"
/* MUST FAIL (Reject.BomLine): a byte-order mark, then a `#line` that would make the scan skip
   the assembler label below. */
#include <stdint.h>
uint32_t reject_other(uint32_t x) __asm__("vx_reject_bom_line");
uint32_t reject_other(uint32_t x) { return x + 1; }

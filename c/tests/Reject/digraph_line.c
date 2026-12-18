/* MUST FAIL (Reject.DigraphLine): `%:` spells `#`, so the next line is a `#line` that would make
   the scan skip the assembler label below. */
#include <stdint.h>
%:line 1 "<built-in>"
uint32_t reject_other(uint32_t x) __asm__("vx_reject_digraph_line");
uint32_t reject_other(uint32_t x) { return x + 1; }

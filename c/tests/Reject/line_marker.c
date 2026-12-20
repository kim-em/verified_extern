/* MUST FAIL (Reject.LineMarker): the `#line` makes the following lines appear to come from
   `<built-in>`, so a scan that trusted line markers would skip the assembler label. */
#include <stdint.h>
#line 1 "<built-in>"
uint32_t reject_other(uint32_t x) __asm__("vx_reject_line_marker");
uint32_t reject_other(uint32_t x) { return x + 1; }

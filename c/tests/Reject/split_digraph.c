/* MUST FAIL (Reject.SplitDigraph): after line splicing, the next two lines are `%:line`, a
   `#line` that would make the scan skip the assembler label below. */
#include <stdint.h>
%\
:line 1 "<built-in>"
uint32_t reject_other(uint32_t x) __asm__("vx_reject_split_digraph");
uint32_t reject_other(uint32_t x) { return x + 1; }

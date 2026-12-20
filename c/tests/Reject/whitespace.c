/* MUST FAIL (Reject.Whitespace): a global whose name contains a space, through an assembler
   label; `nm -P`'s first field would see only `reject`. */
#include <stdint.h>

uint64_t reject_helper(uint64_t x) __asm__("reject helper");
uint64_t reject_helper(uint64_t x) { return x + 1; }

uint64_t vx_reject_whitespace(uint64_t x) { return reject_helper(x); }

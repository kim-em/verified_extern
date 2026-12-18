/* MUST FAIL (Reject.GnuAsm): as Reject.AsmLabel, with the GNU keyword `asm`, which clang accepts at
   the pinned `-std=gnu17` (and not at `-std=c11`). */
#include <stdint.h>

uint32_t reject_gnu_other(uint32_t x) asm("vx_reject_gnu_asm");
uint32_t reject_gnu_other(uint32_t x) { return x + 1; }

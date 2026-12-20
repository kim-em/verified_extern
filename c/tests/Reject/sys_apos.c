/* MUST FAIL (Reject.SysApostrophe): a header of a system root has a `#line` after a header name
   with an apostrophe. */
#include <stdint.h>
#include <vx_sys_apos.h>
uint64_t vx_reject_sys_apos(uint64_t x) { return x + VX_SYS_APOS_ONE; }

/* MUST FAIL (Reject.SysSplice): a header of a system root has a `#line` split across a
   backslash, a space and a newline. */
#include <stdint.h>
#include <vx_sys_splice.h>
uint64_t vx_reject_sys_splice(uint64_t x) { return x + VX_SYS_SPLICE_ONE; }

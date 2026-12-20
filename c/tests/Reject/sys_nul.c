/* MUST FAIL (Reject.SysNul): a header of a system root has a NUL byte before a `#line`. */
#include <stdint.h>
#include <vx_sys_nul.h>
uint64_t vx_reject_sys_nul(uint64_t x) { return x + VX_SYS_NUL_ONE; }

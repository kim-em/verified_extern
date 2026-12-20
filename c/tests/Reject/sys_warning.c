/* MUST FAIL (Reject.SysWarning): a header of a system root warns on the frontend's side only. */
#include <stdint.h>
#include <vx_sys_warning.h>
uint64_t vx_reject_sys_warning(uint64_t x) { return x + VX_SYS_WARNING_ONE; }

/* MUST FAIL (Reject.SysHeaderPragma): a user root's header becomes a system header through a
   system header's macro, the pragma operator with `GCC system_header`. */
#include <stdint.h>
#include <vx_sys_pragma.h>
#include <vx_user_pragma.h>
uint64_t vx_reject_sys_header_pragma(uint64_t x) { return x + VX_USER_ONE; }

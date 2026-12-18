/* MUST FAIL (Reject.SysNonAscii): a header of a system root has a non-ASCII character in a string
   literal, outside a comment. */
#include <stdint.h>
#include <vx_sys_nonascii.h>
uint64_t vx_reject_sys_nonascii(uint64_t x) { return x + VX_SYS_NONASCII_ONE; }

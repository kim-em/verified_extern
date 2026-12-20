/* MUST FAIL (Reject.SysImpersonate): a header of a system root gives an assembler label's line to
   the toolchain's <stdint.h> by a pair of GNU line markers. */
#include <stdint.h>
#include <vx_sys_impersonate.h>
uint32_t vx_sys_impersonate_other(uint32_t x) { return x + 1; }

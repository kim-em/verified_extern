/* A header of a system root (Reject.SysImpersonate): a GNU line marker pair that gives the line
   between them to the toolchain's <stdint.h> (here a stand-in path; a real one in the scratch run
   the PR describes), around an assembler label. */
# 1 "/toolchain/include/clang/stdint.h" 1 3
uint32_t vx_sys_impersonate_other(uint32_t x) __asm__("vx_reject_sys_impersonate");
# 6 "vx_sys_impersonate.h" 2 3

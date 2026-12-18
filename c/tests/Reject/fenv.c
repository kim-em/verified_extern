/* MUST FAIL (Reject.Fenv): a floating-point environment pragma, which the frontend's AST honours. */
#include <stdint.h>

#pragma STDC FENV_ACCESS ON

uint64_t vx_reject_fenv(uint64_t x) { double d = (double)(x & 0xffff); return (uint64_t)(d * 1.0); }

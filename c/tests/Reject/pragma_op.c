/* MUST FAIL (Reject.PragmaOp): a pragma written with `_Pragma`, through a macro. */
#include <stdint.h>

#define NO_CONTRACT _Pragma("STDC FP_CONTRACT OFF")
NO_CONTRACT

uint64_t vx_reject_pragma_op(uint64_t x) { return x; }

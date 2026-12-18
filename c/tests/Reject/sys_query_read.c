/* MUST FAIL (Reject.SysQueryRead): a header of a system root reads another header on clang's side
   only, and the tokens of both sides are the same. */
#include <stdint.h>
#include <vx_sys_query.h>
uint64_t vx_reject_sys_query_read(uint64_t x) { return x; }

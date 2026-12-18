/* MUST FAIL (Reject.QueryAlias): a query through a manifest macro. */
#include <stdint.h>

#if VX_HAS(cold)
uint64_t vx_reject_query_alias(uint64_t x) { return x; }
#else
uint64_t vx_reject_query_alias(uint64_t x) { return x + 1; }
#endif

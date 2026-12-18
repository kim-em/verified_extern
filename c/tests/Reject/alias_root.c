/* MUST FAIL (Reject.AliasRoot): its manifest has two roots at one directory. */
#include <alias_root.h>

uint64_t vx_reject_alias_root(uint64_t x) { return x; }

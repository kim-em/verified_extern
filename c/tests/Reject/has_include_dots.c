/* MUST FAIL (Reject.HasIncludeDots): the frontend and clang answer this query differently. */
#include <stdint.h>

#if __has_include(<no_such_dir/../stddef.h>)
uint64_t vx_reject_has_include_dots(uint64_t x) { return x; }
#else
uint64_t vx_reject_has_include_dots(uint64_t x) { return x + 1; }
#endif

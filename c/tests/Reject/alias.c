/* MUST FAIL (Reject.Alias): the bound symbol is an alias (`__attribute__((alias))`) of `impl`.
   Clang folds the two into one symbol here, so the object alone does not show it; the facet
   refuses the construct in the source. */
#include <stdint.h>

static uint64_t impl(uint64_t x) { return x + 1; }
uint64_t vx_reject_alias(uint64_t x) __attribute__((alias("impl")));

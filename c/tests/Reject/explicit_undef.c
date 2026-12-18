/* MUST FAIL (Reject.ExplicitUndef): its manifest, undef.json, undefines
   `__lean_cfront_has_extension_c_atomic`, which lean-c-frontend's set then lacks (`#undef`), while
   clang's forced features header defines it again. The unit does not use it, so the two
   preprocessed texts have the same tokens. */
#include <stdint.h>

uint64_t vx_reject_explicit_undef(uint64_t x) { return x; }

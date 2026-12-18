/* MUST FAIL (Reject.PredefModule): its manifest, predef.json, defines the frontend's internal
   macro `__lean_cfront_elementwise_builtins`, which lean-c-frontend keeps in its predefined-macro
   set, while clang, started with the frontend's own command line, has it removed by the frontend's
   features header. The unit does not use it, so the two preprocessed texts have the same tokens. */
#include <stdint.h>

uint64_t vx_reject_predefined(uint64_t x) { return x; }

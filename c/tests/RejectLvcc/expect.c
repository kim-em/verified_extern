/* An `lvcc` unit calling `__builtin_expect` (RejectLvcc.Expect), which `lvccBuiltins` does not
   have. */
#include <stdint.h>

uint64_t vx_reject_lvcc_expect(uint64_t x) { return (uint64_t)__builtin_expect((long)x, 1); }

/* RejectLvcc.BuiltinDecl: a helper named as an allowed builtin. For clang it is this function (7
   for 7), for lean-cc the builtin (3 for 7). */
#include <stdint.h>

static int __builtin_popcount(unsigned x) { return (int)x; }

uint64_t vx_reject_lvcc_builtin_decl(uint64_t x) { return x + (uint64_t)__builtin_popcount(7); }

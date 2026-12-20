/* MUST FAIL (Reject.BuiltinFile): a source-location builtin. */
#include <stdint.h>

uint64_t vx_reject_builtin_file(uint64_t x) { return x + sizeof(*__builtin_FILE()); }

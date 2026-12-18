/* MUST FAIL (Reject.WideEnum): an enumerator outside the range of `int`, which GCC and clang take
   (clang warns only under -pedantic) and lean-c-frontend's elaboration warns about. */
#include <stdint.h>
enum wide { WIDE_A = 0x100000000 };
_Static_assert(_Generic((enum wide)0, unsigned long: 1, default: 0), "enum wide is unsigned long");
uint64_t vx_reject_wide_enum(uint64_t x) { return x + (WIDE_A >> 32); }

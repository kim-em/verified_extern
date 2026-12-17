/* Accept.LvccView: clang's view of the conditionals is the one lean-cc compiles. */
#include <stdint.h>

#if __has_include(<stdio.h>) || defined(__PIE__) || !defined(__OPTIMIZE__)
#error "not clang's view: lean-cc preprocessed the unit itself"
#else
uint64_t vx_accept_lvcc_view(uint64_t x) { return x; }
#endif

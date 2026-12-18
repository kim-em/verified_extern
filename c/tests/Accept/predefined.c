/* MUST BUILD (Accept.Predefined): the frontend's predefined macros, not clang's own. */
#include <stdint.h>

#if defined(__OPTIMIZE__) || defined(__PIC__) || defined(__clang__)
#error "clang's own predefined macros reached the unit"
#endif
#if !defined(__x86_64__) || !defined(__linux__) || __STDC_VERSION__ != 201710L
#error "the frontend's predefined macros did not reach the unit"
#endif

uint64_t vx_accept_predefined(uint64_t x) { return x + 1; }

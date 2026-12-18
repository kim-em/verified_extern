/* MUST BUILD (Accept.LeanHeader): a `clang` unit that includes `lean.h`, at the pinned GNU C17
   dialect (`-std=gnu17`): not a strictly conforming mode (`__STRICT_ANSI__`), not another
   revision (`-std=c11`, `-std=gnu11`). */
#if !defined(__GNUC__) || __STDC_VERSION__ != 201710L || defined(__STRICT_ANSI__)
#error "not the pinned dialect, GNU C17"
#endif
#include <lean/lean.h>

uint64_t vx_accept_lean_header(uint64_t x) { return x + 1; }

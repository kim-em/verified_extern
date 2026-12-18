/* MUST BUILD (Accept.DeclsApart): nothing of the facet's declarations (nor of `lean.h`) reaches
   the unit's preprocessing, which is the one lean-c-frontend elaborated. */
#include <stdint.h>

#ifdef LEAN_CLOSURE_MAX_ARGS
#error "a macro of lean.h reached the unit's preprocessing"
#endif

uint64_t vx_accept_decls_apart(uint64_t x) { return x + 1; }

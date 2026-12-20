/* MUST FAIL (Reject.Constructor): `reject_init` is `static`, so its symbol is local, but the
   loader runs it at startup (`.init_array`) and it changes the unit's state. `reject_state` is
   `volatile`, so that clang cannot evaluate the constructor at compile time and drop it. */
#include <stdint.h>

static volatile uint64_t reject_state;
__attribute__((constructor)) static void reject_init(void) { reject_state = 1; }
uint64_t vx_reject_constructor(uint64_t x) { return x + reject_state; }

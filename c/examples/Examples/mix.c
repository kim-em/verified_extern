/* Phase 0's function, as `Examples.Mix.mix.prototype`; compiled by lean-cc (`lvcc`). */
#include <stdint.h>
#include "mix_shift.h"

uint64_t vx_mix(uint64_t a, uint64_t b) { return (a + b) ^ (b << MIX_SHIFT); }

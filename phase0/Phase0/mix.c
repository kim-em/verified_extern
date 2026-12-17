#include <stdint.h>
uint64_t vx_mix(uint64_t a, uint64_t b) { return (a + b) ^ (b << 3); }

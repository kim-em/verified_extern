/* MUST BUILD (Accept.AttrArgs): `alias` here is an enum constant, the argument of `aligned`. */
#include <stdint.h>

enum { alias = 16 };
static const uint64_t accept_k __attribute__((aligned(alias))) = 1;
uint64_t vx_accept_attr_args(uint64_t x) { return x + accept_k; }

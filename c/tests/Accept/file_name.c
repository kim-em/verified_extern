/* MUST BUILD (Accept.FileName): the facet presents the unit's bytes under its logical name, as
   lean-c-frontend elaborated them (the assertions hold for both). */
#include <stdint.h>

_Static_assert(sizeof(__FILE__) == sizeof("src/file_name.c"), "__FILE__ is the logical name");
_Static_assert(sizeof(__BASE_FILE__) == sizeof("src/file_name.c"), "__BASE_FILE__ too");

uint64_t vx_accept_file_name(uint64_t x) { return x + 1; }

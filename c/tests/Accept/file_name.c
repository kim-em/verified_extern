/* MUST BUILD (Accept.FileName): the facet presents the recorded bytes under this file's name. */
#include <stdint.h>

_Static_assert(sizeof(__FILE__) == sizeof("file_name.c"), "__FILE__ is the file's name");
_Static_assert(sizeof(__BASE_FILE__) == sizeof("file_name.c"), "__BASE_FILE__ too");

uint64_t vx_accept_file_name(uint64_t x) { return x + 1; }

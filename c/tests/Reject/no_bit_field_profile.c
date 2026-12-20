/* MUST FAIL (Reject.NoBitFieldProfile): its manifest does not reject `bit-field-type`. */
#include <stdint.h>

uint64_t vx_reject_no_bit_field_profile(uint64_t x) { return x; }

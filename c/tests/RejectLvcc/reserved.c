/* An `lvcc` unit naming `__PIE__` in its text (RejectLvcc.Reserved). */
#include <stdint.h>

static uint64_t __PIE__(uint64_t x) { return x; }

uint64_t vx_reject_lvcc_reserved(uint64_t x) { return __PIE__(x); }

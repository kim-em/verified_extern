/* An `lvcc` unit with a thread-local object: outside lean-cc's slices (RejectLvcc.ThreadLocal). */
#include <stdint.h>

static _Thread_local uint64_t last;

uint64_t vx_reject_lvcc_tls(uint64_t x) { last = x; return last; }

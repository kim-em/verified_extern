/* An `lvcc` unit naming `linux` after undefining clang's macro (RejectLvcc.UndefLinux). */
#include <stdint.h>

#ifndef linux
#error "clang does not predefine linux: not the pinned GNU dialect"
#endif
#undef linux
static uint64_t linux(uint64_t x) { return x; }

uint64_t vx_reject_lvcc_undef_linux(uint64_t x) { return linux(x); }

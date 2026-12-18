/* MUST FAIL for now (Glibc.Fnv1a), and MUST BUILD once lean-c-frontend#296 lands: a unit of
   lean-ffi-proofs' header profile (c/csrc/lean.json at 9a8fa0c: gnu17, NDEBUG, `bit-field-type`
   rejected, no elementwise builtins, the C library's headers as a machine root), written as their
   FNV-1a fixture is, against the toolchain's lean.h, which then includes <math.h>. */
#include <lean/lean.h>

uint64_t vx_glibc_fnv1a(uint64_t w) {
  uint64_t h = 0xcbf29ce484222325ULL;
  for (int i = 0; i < 8; i++) {
    h ^= (w >> (8 * i)) & 0xff;
    h *= 0x100000001b3ULL;
  }
  return h;
}

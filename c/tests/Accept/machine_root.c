/* MUST BUILD (Accept.MachineRoot): a unit whose manifest, machine.json, has the machine root
   `vx_fixture`, searched last, as a system root (lean-ffi-proofs' header profile has the
   machine root `usr`). */
#include <stdint.h>
#include <vx_machine.h>

uint64_t vx_accept_machine_root(uint64_t x) { return x + VX_MACHINE_STEP; }

/* MUST BUILD (Accept.MachineRoot): a unit whose manifest, machine.json, has the machine root
   `usr` (as lean-ffi-proofs' header profile has), searched last, as a system root. */
#include <stdint.h>
#include <vx_machine.h>

uint64_t vx_accept_machine_root(uint64_t x) { return x + VX_MACHINE_STEP; }

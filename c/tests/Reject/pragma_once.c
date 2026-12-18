/* MUST FAIL (Reject.PragmaOnce): its own header has `#pragma once`. */
#include <stdint.h>
#include "pragma_once.h"

uint64_t vx_reject_pragma_once(uint64_t x) { return x + VX_PRAGMA_ONCE_ADD; }

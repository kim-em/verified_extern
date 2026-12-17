/*
 * Copyright (c) 2026 Lean FRO, LLC.
 * Released under the Apache License 2.0; see LICENSE and NOTICE.
 *
 * C implementations of the test bindings (core/tests/VerifiedExternTests/Attr.lean, ModDef.lean
 * and DifftestFixtures/Wrong.lean), as each prototype says, for the difftest to call. Their
 * statements are `True`: nothing here is proved. `vx_wrong` is wrong on purpose.
 */
#include <lean/lean.h>
#include <stdint.h>
#include <stddef.h>

uint64_t vx_add(uint64_t a, uint64_t b) { return a + b; }
uint32_t vx_sub(uint32_t a, uint32_t b) { return a - b; }
size_t vx_width(size_t a, size_t b) { return a + b; }
size_t vx_width2(size_t a) { return a * 2; }
uint64_t vx_abbr(uint64_t a) { return a * 5; }
uint64_t vx_lv(uint64_t a) { return a * 7; }
uint64_t vx_lvo(uint64_t a) { return a * 9; }
uint64_t vx_fx(uint64_t a) { return a * 11; }
uint64_t vx_macro_lvcc(uint64_t a) { return a * 13; }
uint64_t vx_hygienic(uint64_t a) { return a + 3; }
uint64_t vx_dbl(uint64_t a) { return a + a; }

/* if d && e == 0 then a.toUInt8 + b.size.toUInt8 + c.size.toUInt8 else 0; c is owned. */
uint8_t vx_mixed(uint64_t a, b_lean_obj_arg b, lean_obj_arg c, uint8_t d, float e) {
  uint8_t r = 0;
  if (d && e == 0.0f)
    r = (uint8_t)((uint8_t)a + (uint8_t)lean_sarray_size(b) + (uint8_t)lean_array_size(c));
  lean_dec(c);
  return r;
}

/* a.push n.toUInt64; both owned. */
lean_obj_res vx_push(lean_obj_arg a, lean_obj_arg n) {
  uint64_t v = lean_uint64_of_nat(n);
  lean_dec(n);
  return lean_array_push(a, lean_box_uint64(v));
}

/* The prototype is `a * 3`; this is wrong at `a = 1`, one of the difftest's edge values. */
uint64_t vx_wrong(uint64_t a) { return a == 1 ? 4 : a * 3; }

/* DifftestFixtures/Scalars.lean, with EmitC's types (signed Lean integers are C's unsigned ones,
so the arithmetic wraps as Lean's does). */
double vx_fmul2(double x) { return x * 2; }
float vx_f32add(float a, float b) { return a + b; }
uint32_t vx_ineg(uint32_t a) { return 0u - a; }
uint8_t vx_bxor(uint8_t a, uint8_t b) { return a != b; }
uint32_t vx_cnext(uint32_t c, uint8_t k) { return c + k; }
uint64_t vx_i64sub(uint64_t a, uint64_t b, size_t c) { return a - b + c; }
uint64_t vx_implicit(uint64_t k, uint64_t a) { return a ^ k; }
uint64_t vx_alias(uint64_t a) { return a >> 3; }
uint32_t vx_halve(uint32_t a) { return a / 2; }
uint64_t vx_keep(uint64_t a) { return a; }
uint64_t vx_twice(uint64_t a) { return a * 2; }

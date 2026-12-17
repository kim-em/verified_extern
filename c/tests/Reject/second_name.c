/* MUST FAIL (Reject.SecondName): the bound symbol is declared as a second name of `reject_impl`
   by an attribute. Clang folds the two into one symbol here, so the object alone does not show
   it; the source scan refuses the attribute. Without it, this unit is an ordinary one that
   defines `reject_impl` only. */
#include <stdint.h>

static uint64_t reject_impl(uint64_t x) { return x + 1; }
uint64_t vx_reject_second_name(uint64_t x) __attribute__((alias("reject_impl")));

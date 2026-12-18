/* MUST BUILD (Accept.ImplChoices): the implementation-defined choices where lean-c-frontend's
   GCC-like x86-64 profile and clang could differ, asserted here, so that both must agree on each
   (the frontend checks these assertions when it elaborates the unit, clang when it compiles it). */
#include <stddef.h>
#include <stdint.h>

/* Plain `char` is signed. */
_Static_assert((char)-1 < 0, "plain char is signed");
_Static_assert(sizeof(wchar_t) == 4 && (wchar_t)-1 < 0, "wchar_t is a signed 32-bit type");

/* An enumeration's compatible type: `unsigned int` with no negative value, `int` with one, and
   the first wider type that holds every value; its constants are `int` when they fit. */
enum nonneg { NN_A, NN_B };
enum neg { NEG_A = -1, NEG_B };
enum wide { WIDE_A = 0x100000000 };
_Static_assert(_Generic((enum nonneg)0, unsigned int: 1, default: 0), "enum nonneg is unsigned int");
_Static_assert(_Generic((enum neg)0, int: 1, default: 0), "enum neg is int");
_Static_assert(_Generic((enum wide)0, unsigned long: 1, default: 0), "enum wide is unsigned long");
_Static_assert(_Generic(NN_A, int: 1, default: 0), "an enumeration constant that fits is int");
_Static_assert(sizeof(enum nonneg) == 4, "no short enums");

/* Structure layout (System V AMD64), packing and alignment. */
struct padded { char c; int i; char d; };
struct __attribute__((packed)) packed { char c; int i; };
struct aligned { char c; _Alignas(16) int i; };
struct bits { unsigned a : 3; unsigned b : 30; char c; };
struct bits_packed { char c; unsigned a : 12; } __attribute__((packed));
_Static_assert(sizeof(struct padded) == 12 && _Alignof(struct padded) == 4, "padding");
_Static_assert(sizeof(struct packed) == 5 && _Alignof(struct packed) == 1, "packed");
_Static_assert(sizeof(struct aligned) == 32 && _Alignof(struct aligned) == 16, "_Alignas");
_Static_assert(sizeof(struct bits) == 12, "bit-fields do not straddle their unit");
_Static_assert(sizeof(struct bits_packed) == 3, "packed bit-fields");
_Static_assert(sizeof(long double) == 16 && _Alignof(long double) == 16, "long double is x87");
_Static_assert(_Alignof(__int128) == 16 && _Alignof(double) == 8 && _Alignof(long long) == 8,
  "scalar alignments");

/* Integer conversions and shifts: modular, and arithmetic on negative values. */
_Static_assert((signed char)200 == -56, "conversion to a signed type is modular");
_Static_assert((-8 >> 1) == -4, "right shift of a negative value is arithmetic");

/* A bit-field of a type wider than `int` at its type's full width: its type is `unsigned long`
   for both, so its arithmetic is done at 64 bits by both. */
struct full { unsigned long x : 64; };
_Static_assert(sizeof(struct full) == 8, "a full-width bit-field");

uint64_t vx_accept_impl_choices(uint64_t x) {
  struct full v = { .x = x };
  v.x = v.x + 1;
  return (uint64_t)(v.x - 1) ^ 1;
}

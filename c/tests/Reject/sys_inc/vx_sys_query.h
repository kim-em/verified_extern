/* A header of a system root (Reject.SysQueryRead): a query clang answers itself, `__has_attribute`,
   which here decides only whether an empty header is read. */
#if __has_attribute(enable_if)
#include <vx_sys_empty.h>
#endif

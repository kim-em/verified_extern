/* A header of a system root (Reject.SysWarning): a `#warning`, which clang does not report in a
   system header, even under -Werror, and lean-c-frontend does. */
#warning "reject: a warning in a system header"
#define VX_SYS_WARNING_ONE 1

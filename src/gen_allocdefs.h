#ifndef GEN_ALLOC_DEFS_H
#define GEN_ALLOC_DEFS_H

#include "error.h"

/* The largest element count n for which the grown size, base + n + n/8
   elements of this type, still fits in an unsigned int.  Larger
   requests fail as out of memory instead of wrapping (CVE-2005-1513). */
#define GEN_ALLOC_max(type,base) \
  ((((unsigned int) -1) / sizeof(type) - (base)) / 9 * 8)

#define GEN_ALLOC_ready(ta,type,field,len,a,i,n,x,base,ta_ready) \
int ta_ready(x,n) register ta *x; register unsigned int n; \
{ register unsigned int i; \
  if (n > GEN_ALLOC_max(type,base)) { errno = error_nomem; return 0; } \
  if (x->field) { \
    i = x->a; \
    if (n > i) { \
      x->a = base + n + (n >> 3); \
      if (alloc_re(&x->field,i * sizeof(type),x->a * sizeof(type))) return 1; \
      x->a = i; return 0; } \
    return 1; } \
  x->len = 0; \
  return !!(x->field = (type *) alloc((x->a = n) * sizeof(type))); }

#define GEN_ALLOC_readyplus(ta,type,field,len,a,i,n,x,base,ta_rplus) \
int ta_rplus(x,n) register ta *x; register unsigned int n; \
{ register unsigned int i; \
  if (n > GEN_ALLOC_max(type,base)) { errno = error_nomem; return 0; } \
  if (x->field) { \
    if (x->len > GEN_ALLOC_max(type,base) - n) { errno = error_nomem; return 0; } \
    i = x->a; n += x->len; \
    if (n > i) { \
      x->a = base + n + (n >> 3); \
      if (alloc_re(&x->field,i * sizeof(type),x->a * sizeof(type))) return 1; \
      x->a = i; return 0; } \
    return 1; } \
  x->len = 0; \
  return !!(x->field = (type *) alloc((x->a = n) * sizeof(type))); }

#define GEN_ALLOC_append(ta,type,field,len,a,i,n,x,base,ta_rplus,ta_append) \
int ta_append(x,i) register ta *x; register type *i; \
{ if (!ta_rplus(x,1)) return 0; x->field[x->len++] = *i; return 1; }

#endif

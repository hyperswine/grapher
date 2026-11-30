#ifndef GRAPHER_BRIDGE_H
#define GRAPHER_BRIDGE_H

#include <stddef.h>

int grapher_run(void *host, int (*read)(void *, char **, size_t *),
                void (*publish)(void *, const char *, size_t));

#endif

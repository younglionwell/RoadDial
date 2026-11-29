#ifndef ROADDIAL_MONITOR_BRIDGE_H
#define ROADDIAL_MONITOR_BRIDGE_H
#include <stdint.h>

int64_t RDStart(const char *vin, const void *key, int enroll);
void RDStop(int64_t session);
void RDReceive(int64_t session, const void *bytes, int size);
void RDWritten(int64_t session, int64_t sequence, int ok);

#endif

#include <stdint.h>
void qaWrite(int64_t, int64_t, void*, int);
void qaEvent(void*, int);
void roadWrite(int64_t id, int64_t seq, void* p, int n) { qaWrite(id,seq,p,n); }
void roadEvent(int64_t id, void* p, int n) { qaEvent(p,n); }

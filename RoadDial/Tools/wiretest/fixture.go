package main

/*
#include <stdint.h>
#include <stdlib.h>
*/
import "C"
import (
	"crypto/ecdh"
	"crypto/rand"
	"unsafe"
)

type qaFrame struct {
	id, seq C.int64_t
	data    []byte
}

var writes = make(chan qaFrame, 20)
var events = make(chan []byte, 50)

//export qaWrite
func qaWrite(id, seq C.int64_t, p unsafe.Pointer, n C.int) {
	writes <- qaFrame{id, seq, C.GoBytes(p, n)}
}

//export qaEvent
func qaEvent(p unsafe.Pointer, n C.int) { events <- C.GoBytes(p, n) }
func beginFixture() C.int64_t {
	vin := C.CString("AAAAAAAAAAAAAAAAA")
	defer C.free(unsafe.Pointer(vin))
	key, err := ecdh.P256().GenerateKey(rand.Reader)
	if err != nil {
		panic(err)
	}
	bytes := key.Bytes()
	return RDStart(vin, unsafe.Pointer(&bytes[0]), 0)
}

func deliverFixture(f qaFrame, data []byte) {
	RDReceive(f.id, unsafe.Pointer(&data[0]), C.int(len(data)))
}

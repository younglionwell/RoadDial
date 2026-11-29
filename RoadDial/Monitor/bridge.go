package main

/*
#include <stdint.h>
void roadWrite(int64_t session, int64_t sequence, void *data, int size);
void roadEvent(int64_t session, void *data, int size);
*/
import "C"

import (
	"context"
	"crypto/ecdh"
	"encoding/json"
	"errors"
	"sync"
	"sync/atomic"
	"time"
	"unsafe"

	"roaddial.local/monitor/blewrite"

	"github.com/teslamotors/vehicle-command/pkg/connector"
	"github.com/teslamotors/vehicle-command/pkg/protocol"
	universal "github.com/teslamotors/vehicle-command/pkg/protocol/protobuf/universalmessage"
	"github.com/teslamotors/vehicle-command/pkg/vehicle"
	"google.golang.org/protobuf/proto"
)

type link struct {
	id          int64
	vin         string
	ctx         context.Context
	cancel      context.CancelFunc
	enroll      bool
	readyDomain atomic.Int32
	input       chan []byte
	writes      *blewrite.Gate
}

var links sync.Map
var serial atomic.Int64

func (l *link) VIN() string                               { return l.vin }
func (l *link) PreferredAuthMethod() connector.AuthMethod { return connector.AuthMethodGCM }
func (l *link) Receive() <-chan []byte                    { return l.input }
func (l *link) RetryInterval() time.Duration              { return time.Second }
func (l *link) AllowedLatency() time.Duration             { return 4 * time.Second }
func (l *link) Close()                                    { l.cancel() }
func (l *link) Send(ctx context.Context, data []byte) error {
	if len(data) == 0 || len(data) > 65535 {
		return errors.New("invalid frame")
	}
	return l.writes.Send(ctx, data, func(sequence int64, frame []byte) {
		C.roadWrite(C.int64_t(l.id), C.int64_t(sequence), unsafe.Pointer(&frame[0]), C.int(len(frame)))
	})
}
func (l *link) emit(event any) {
	data, err := json.Marshal(event)
	if err == nil && l.ctx.Err() == nil {
		C.roadEvent(C.int64_t(l.id), unsafe.Pointer(&data[0]), C.int(len(data)))
	}
}
func (l *link) status(message string, done bool) {
	l.emit(map[string]any{"kind": "status", "message": message, "done": done})
}

//export RDStart
func RDStart(vin *C.char, key unsafe.Pointer, enroll C.int) C.int64_t {
	if key == nil || vin == nil {
		return 0
	}
	scalar := C.GoBytes(key, 32)
	private, err := ecdh.P256().NewPrivateKey(scalar)
	if err != nil {
		return 0
	}
	ctx, cancel := context.WithCancel(context.Background())
	l := &link{id: serial.Add(1), vin: C.GoString(vin), ctx: ctx, cancel: cancel, enroll: enroll == 1, input: make(chan []byte, 8)}
	l.writes = blewrite.New(ctx, l.AllowedLatency(), func() {
		l.status("Connection failed.", true)
		l.cancel()
	})
	car, err := vehicle.NewVehicle(l, protocol.UnmarshalECDHPrivateKey(scalar), nil)
	clear(scalar)
	if err != nil {
		cancel()
		return 0
	}
	links.Store(l.id, l)
	go func() {
		defer links.Delete(l.id)
		defer car.Disconnect()
		l.run(car, private.PublicKey())
	}()
	return C.int64_t(l.id)
}

//export RDStop
func RDStop(id C.int64_t) {
	if v, ok := links.Load(int64(id)); ok {
		v.(*link).cancel()
	}
}

//export RDWritten
func RDWritten(id, sequence C.int64_t, ok C.int) {
	if v, found := links.Load(int64(id)); found {
		v.(*link).writes.Ack(int64(sequence), ok == 1)
	}
}

//export RDReceive
func RDReceive(id C.int64_t, p unsafe.Pointer, size C.int) {
	v, ok := links.Load(int64(id))
	if !ok || p == nil || size < 1 || size > 65535 {
		return
	}
	l := v.(*link)
	data := C.GoBytes(p, size)
	var envelope universal.RoutableMessage
	if proto.Unmarshal(data, &envelope) != nil {
		return
	}
	domain := envelope.GetFromDestination().GetDomain()
	sig := envelope.GetSignatureData()
	if l.enroll {
		// The unauthenticated inventory may only be used for this owner-requested enrollment.
		if domain != universal.Domain_DOMAIN_VEHICLE_SECURITY || sig != nil || envelope.GetProtobufMessageAsBytes() == nil {
			return
		}
	} else {
		if domain != universal.Domain_DOMAIN_VEHICLE_SECURITY && domain != universal.Domain_DOMAIN_INFOTAINMENT {
			return
		}
		switch envelope.Payload.(type) {
		case *universal.RoutableMessage_SessionInfo:
			if len(sig.GetSessionInfoTag().GetTag()) != 32 {
				return
			}
		case *universal.RoutableMessage_ProtobufMessageAsBytes:
			gcm := sig.GetAES_GCM_ResponseData()
			if int32(domain) > l.readyDomain.Load() || len(gcm.GetNonce()) != 12 || len(gcm.GetTag()) != 16 {
				return
			}
		default:
			return
		}
	}
	select {
	case l.input <- data:
	default:
	}
}
func main() {}

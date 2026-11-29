package drivestate

import (
	"errors"
	"math"
	"time"

	"github.com/teslamotors/vehicle-command/pkg/protocol"
	"github.com/teslamotors/vehicle-command/pkg/protocol/protobuf/carserver"
	universal "github.com/teslamotors/vehicle-command/pkg/protocol/protobuf/universalmessage"
)

// Stay on the same authenticated session. Charge, tires and role checks keep
// their own cadence even if firmware cannot fit its DriveState into one reply.
func RetryDelay(previous time.Duration, err error) time.Duration {
	if err == nil {
		return 0
	}
	var fault *protocol.RoutableMessageError
	if errors.As(err, &fault) && fault.Code == universal.MessageFault_E_MESSAGEFAULT_ERROR_RESPONSE_MTU_EXCEEDED {
		return 30 * time.Second
	}
	return min(30*time.Second, max(2*time.Second, previous*2))
}

func AddTripFields(event map[string]any, d *carserver.DriveState) {
	// Keep oneof presence, including explicit empty strings and numeric zeros.
	if d.GetOptionalActiveRouteDestination() != nil {
		name := d.GetActiveRouteDestination()
		if len(name) <= 1024 {
			event["destination"] = name
		}
	}
	add := func(key string, present bool, f float32) {
		v := float64(f)
		if present && !math.IsNaN(v) && !math.IsInf(v, 0) {
			event[key] = v
		}
	}
	add("remainingMiles", d.GetOptionalActiveRouteMilesToArrival() != nil, d.GetActiveRouteMilesToArrival())
	add("remainingMinutes", d.GetOptionalActiveRouteMinutesToArrival() != nil, d.GetActiveRouteMinutesToArrival())
}

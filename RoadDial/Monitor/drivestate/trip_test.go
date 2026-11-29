package drivestate

import (
	"context"
	"math"
	"strings"
	"testing"
	"time"

	"github.com/teslamotors/vehicle-command/pkg/protocol"
	c "github.com/teslamotors/vehicle-command/pkg/protocol/protobuf/carserver"
	u "github.com/teslamotors/vehicle-command/pkg/protocol/protobuf/universalmessage"
	"google.golang.org/protobuf/proto"
)

func wireFields(t *testing.T, state *c.DriveState) map[string]any {
	t.Helper()
	data, err := proto.Marshal(state)
	if err != nil {
		t.Fatal(err)
	}
	var decoded c.DriveState
	if err := proto.Unmarshal(data, &decoded); err != nil {
		t.Fatal(err)
	}
	result := map[string]any{}
	AddTripFields(result, &decoded)
	return result
}

func TestDriveTripPresenceAndSize(t *testing.T) {
	if len(wireFields(t, &c.DriveState{})) != 0 {
		t.Fatal("absent fields materialized")
	}
	d := &c.DriveState{
		OptionalActiveRouteDestination:      &c.DriveState_ActiveRouteDestination{ActiveRouteDestination: "Fixture Station"},
		OptionalActiveRouteMinutesToArrival: &c.DriveState_ActiveRouteMinutesToArrival{ActiveRouteMinutesToArrival: 0},
		OptionalActiveRouteMilesToArrival:   &c.DriveState_ActiveRouteMilesToArrival{ActiveRouteMilesToArrival: 5.25},
	}
	full := wireFields(t, d)
	if len(full) != 3 || full["destination"] != "Fixture Station" || full["remainingMinutes"] != float64(0) || full["remainingMiles"] != 5.25 {
		t.Fatal("field mapping")
	}
	d.OptionalActiveRouteDestination = &c.DriveState_ActiveRouteDestination{ActiveRouteDestination: ""}
	if wireFields(t, d)["destination"] != "" {
		t.Fatal("explicit cancellation lost")
	}
	d.OptionalActiveRouteDestination = &c.DriveState_ActiveRouteDestination{ActiveRouteDestination: strings.Repeat("x", 16000)}
	d.OptionalActiveRouteMilesToArrival = &c.DriveState_ActiveRouteMilesToArrival{ActiveRouteMilesToArrival: float32(math.NaN())}
	partial := wireFields(t, d)
	if len(partial) != 1 || partial["remainingMinutes"] != float64(0) {
		t.Fatal("invalid fields forwarded")
	}
}

func TestDriveRetryBound(t *testing.T) {
	mtu := &protocol.RoutableMessageError{Code: u.MessageFault_E_MESSAGEFAULT_ERROR_RESPONSE_MTU_EXCEEDED}
	if RetryDelay(0, mtu) != 30*time.Second {
		t.Fatal("size fault repeatedly polled")
	}
	delay := time.Duration(0)
	for _, seconds := range []time.Duration{2, 4, 8, 16, 30, 30} {
		delay = RetryDelay(delay, context.DeadlineExceeded)
		if delay != seconds*time.Second {
			t.Fatal("unexpected delay", delay)
		}
	}
	if RetryDelay(delay, nil) != 0 {
		t.Fatal("successful read did not recover")
	}
}

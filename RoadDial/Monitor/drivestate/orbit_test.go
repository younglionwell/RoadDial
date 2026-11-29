package drivestate

import (
	c "github.com/teslamotors/vehicle-command/pkg/protocol/protobuf/carserver"
	"testing"
)

func TestArrivalPercentFieldPresenceAndRange(t *testing.T) {
	empty := map[string]any{}
	AddOrbitDrive(empty, &c.DriveState{})
	if empty["arrivalPercent"] != nil {
		t.Fatal("missing arrival estimate appeared")
	}
	for _, value := range []float32{0, 35.5, 100, -1, 101} {
		e := map[string]any{}
		AddOrbitDrive(e, &c.DriveState{OptionalActiveRouteEnergyAtArrival: &c.DriveState_ActiveRouteEnergyAtArrival{ActiveRouteEnergyAtArrival: value}})
		if got, present := e["arrivalPercent"]; present != (value >= 0 && value <= 100) || (present && got != value) {
			t.Fatalf("unexpected arrival percentage for %v", value)
		}
	}
}

func TestOptionalOrbitFields(t *testing.T) {
	event := map[string]any{}
	AddClosures(event, &c.ClosuresState{OptionalDoorOpenDriverFront: &c.ClosuresState_DoorOpenDriverFront{DoorOpenDriverFront: false},
		OptionalDoorOpenTrunkRear: &c.ClosuresState_DoorOpenTrunkRear{DoorOpenTrunkRear: true}})
	panels := event["panels"].(map[string]bool)
	if v, ok := panels["df"]; !ok || v || !panels["rear"] || len(panels) != 2 {
		t.Fatal("closure presence")
	}
	if _, ok := event["locked"]; ok {
		t.Fatal("lock invented")
	}
	AddDetail(event, &c.MediaDetailState{OptionalNowPlayingElapsed: &c.MediaDetailState_NowPlayingElapsed{NowPlayingElapsed: 0}})
	if event["elapsedRaw"] != int32(0) || event["durationRaw"] != nil || event["timeUnit"] != nil {
		t.Fatal("timing presence or units")
	}
	AddOrbitDrive(event, &c.DriveState{ActiveRouteCoordinates: &c.LatLong{Latitude: 8, Longitude: 11}})
	if event["target"].(map[string]any)["datum"] != "unknown" {
		t.Fatal("target inherited a datum")
	}
}

func TestNativeDatumAndPartialLocation(t *testing.T) {
	e := map[string]any{}
	l := &c.LocationState{OptionalNativeLatitude: &c.LocationState_NativeLatitude{NativeLatitude: 12}}
	AddLocation(e, l)
	if e["position"] != nil {
		t.Fatal("incomplete pair")
	}
	l.OptionalNativeLongitude = &c.LocationState_NativeLongitude{NativeLongitude: 13}
	l.NativeType = &c.LocationState_GPSCoordinateType{Type: &c.LocationState_GPSCoordinateType_WGS{WGS: &c.Void{}}}
	AddLocation(e, l)
	if e["position"].(map[string]any)["datum"] != "WGS" || e["heading"] != nil {
		t.Fatal("datum or heading")
	}
}

func TestUnknownNativeDatumAndRawFallback(t *testing.T) {
	state := &c.LocationState{
		OptionalNativeLatitude:  &c.LocationState_NativeLatitude{NativeLatitude: 12},
		OptionalNativeLongitude: &c.LocationState_NativeLongitude{NativeLongitude: 13},
		NativeType:              &c.LocationState_GPSCoordinateType{Type: &c.LocationState_GPSCoordinateType_GCJ{GCJ: &c.Void{}}},
	}
	e := map[string]any{}
	AddLocation(e, state)
	if e["position"].(map[string]any)["datum"] != "GCJ" {
		t.Fatal("unverified datum changed")
	}
	state.OptionalGeoLatitude = &c.LocationState_GeoLatitude{GeoLatitude: 11}
	state.OptionalGeoLongitude = &c.LocationState_GeoLongitude{GeoLongitude: 14}
	state.OptionalHeading = &c.LocationState_Heading{Heading: 20}
	e = map[string]any{}
	AddLocation(e, state)
	if e["position"].(map[string]any)["datum"] != "WGS" || e["heading"] != nil {
		t.Fatal("raw GPS mixed with estimated heading")
	}
}

func TestDocumentedWGSFallbackAndZeroOdometer(t *testing.T) {
	e := map[string]any{}
	AddLocation(e, &c.LocationState{OptionalLatitude: &c.LocationState_Latitude{Latitude: 5}, OptionalLongitude: &c.LocationState_Longitude{Longitude: 1}})
	if e["position"].(map[string]any)["datum"] != "WGS" {
		t.Fatal("documented plain WGS pair dropped")
	}
	AddOrbitDrive(e, &c.DriveState{OptionalOdometerInHundredthsOfAMile: &c.DriveState_OdometerInHundredthsOfAMile{OdometerInHundredthsOfAMile: 0}})
	if e["odometerMiles100"] != int32(0) {
		t.Fatal("zero odometer dropped")
	}
}

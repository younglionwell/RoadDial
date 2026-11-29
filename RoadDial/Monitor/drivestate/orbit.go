package drivestate

import (
	"github.com/teslamotors/vehicle-command/pkg/protocol/protobuf/carserver"
	"math"
)

// LatLong has no per-component presence or datum. Forward a candidate only;
// the display must never inherit the vehicle's native datum for this point.
func AddOrbitDrive(event map[string]any, d *carserver.DriveState) {
	if d.GetOptionalOdometerInHundredthsOfAMile() != nil && d.GetOdometerInHundredthsOfAMile() >= 0 {
		event["odometerMiles100"] = d.GetOdometerInHundredthsOfAMile()
	}
	if p := d.GetActiveRouteCoordinates(); p != nil && p.Latitude != 0 && p.Longitude != 0 {
		addPoint(event, "target", p.Latitude, p.Longitude, "unknown")
	}
	// Tesla maps this exact DriveState field to ExpectedEnergyPercentAtTripArrival.
	if percent := d.GetActiveRouteEnergyAtArrival(); d.GetOptionalActiveRouteEnergyAtArrival() != nil && percent >= 0 && percent <= 100 {
		event["arrivalPercent"] = percent
	}
}

func addPoint(event map[string]any, name string, lat, lon float32, datum string) {
	if !(math.Abs(float64(lat)) <= 90 && math.Abs(float64(lon)) <= 180) || (lat == 0 && lon == 0) {
		return
	}
	event[name] = map[string]any{"latitude": lat, "longitude": lon, "datum": datum}
}

func AddLocation(event map[string]any, loc *carserver.LocationState) {
	if loc.GetOptionalGpsAsOf() != nil {
		event["fixTime"] = loc.GetGpsAsOf()
	}
	estimated := loc.GetOptionalEstimatedGpsValid() == nil || loc.GetEstimatedGpsValid()
	native := loc.GetOptionalNativeLocationSupported() == nil || loc.GetNativeLocationSupported()
	hasNative := loc.GetOptionalNativeLatitude() != nil && loc.GetOptionalNativeLongitude() != nil
	// v0.4.1 vehicle.proto documents the native datum, the plain WGS fallback
	// when native is absent, and the independent raw WGS GPS family.
	if estimated && native && hasNative && loc.GetNativeType().GetWGS() != nil {
		addPoint(event, "position", loc.GetNativeLatitude(), loc.GetNativeLongitude(), "WGS")
	} else if estimated && !hasNative && loc.GetOptionalLatitude() != nil && loc.GetOptionalLongitude() != nil {
		addPoint(event, "position", loc.GetLatitude(), loc.GetLongitude(), "WGS")
	} else if loc.GetOptionalGeoLatitude() != nil && loc.GetOptionalGeoLongitude() != nil {
		addPoint(event, "position", loc.GetGeoLatitude(), loc.GetGeoLongitude(), "WGS")
		if loc.GetOptionalGeoHeading() != nil && loc.GetGeoHeading() >= 0 && loc.GetGeoHeading() < 360 {
			event["heading"] = loc.GetGeoHeading()
		}
		return
	} else if estimated && native && hasNative {
		datum := "unknown"
		if loc.GetNativeType().GetGCJ() != nil {
			datum = "GCJ"
		}
		addPoint(event, "position", loc.GetNativeLatitude(), loc.GetNativeLongitude(), datum)
	}
	if event["position"] != nil && loc.GetOptionalHeading() != nil && loc.GetHeading() < 360 {
		event["heading"] = loc.GetHeading()
	}
}

func AddClosures(event map[string]any, c *carserver.ClosuresState) {
	panels := map[string]bool{}
	add := func(key string, present bool, value bool) {
		if present {
			panels[key] = value
		}
	}
	add("df", c.GetOptionalDoorOpenDriverFront() != nil, c.GetDoorOpenDriverFront())
	add("dr", c.GetOptionalDoorOpenDriverRear() != nil, c.GetDoorOpenDriverRear())
	add("pf", c.GetOptionalDoorOpenPassengerFront() != nil, c.GetDoorOpenPassengerFront())
	add("pr", c.GetOptionalDoorOpenPassengerRear() != nil, c.GetDoorOpenPassengerRear())
	add("front", c.GetOptionalDoorOpenTrunkFront() != nil, c.GetDoorOpenTrunkFront())
	add("rear", c.GetOptionalDoorOpenTrunkRear() != nil, c.GetDoorOpenTrunkRear())
	event["panels"] = panels
	if c.GetOptionalLocked() != nil {
		event["locked"] = c.GetLocked()
	}
}

func AddMedia(event map[string]any, m *carserver.MediaState) {
	if m.GetOptionalNowPlayingTitle() != nil && len(m.GetNowPlayingTitle()) <= 1024 {
		event["title"] = m.GetNowPlayingTitle()
	}
	if m.GetOptionalNowPlayingArtist() != nil && len(m.GetNowPlayingArtist()) <= 1024 {
		event["artist"] = m.GetNowPlayingArtist()
	}
	if m.GetOptionalNowPlayingSource() != nil {
		event["sourceID"] = int32(m.GetNowPlayingSource())
	}
}

func AddDetail(event map[string]any, m *carserver.MediaDetailState) {
	if m.GetOptionalNowPlayingElapsed() != nil {
		event["elapsedRaw"] = m.GetNowPlayingElapsed()
	}
	if m.GetOptionalNowPlayingDuration() != nil {
		event["durationRaw"] = m.GetNowPlayingDuration()
	}
	if m.GetOptionalNowPlayingSourceString() != nil && len(m.GetNowPlayingSourceString()) <= 256 {
		event["detailSource"] = m.GetNowPlayingSourceString()
	}
	// No declared time unit in this SDK. Never infer units from the magnitude.
}

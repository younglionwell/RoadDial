package main

import (
	"bytes"
	"context"
	"crypto/ecdh"
	"errors"
	"math"
	"math/bits"
	"time"

	"roaddial.local/monitor/drivestate"

	"github.com/teslamotors/vehicle-command/pkg/connector"
	"github.com/teslamotors/vehicle-command/pkg/protocol/protobuf/keys"
	universal "github.com/teslamotors/vehicle-command/pkg/protocol/protobuf/universalmessage"
	"github.com/teslamotors/vehicle-command/pkg/protocol/protobuf/vcsec"
	"github.com/teslamotors/vehicle-command/pkg/vehicle"
	"google.golang.org/protobuf/proto"
	"google.golang.org/protobuf/types/known/timestamppb"
)

const monitorRole = keys.Role_ROLE_VEHICLE_MONITOR
const optionalTimeout = 2 * time.Second
const pollStep = 500 * time.Millisecond

const roleFailure = "Read-only role could not be verified."

// Only this path can request a new key. It runs once per parked-owner action.
// Inspect existing slots first. An incomplete inventory cannot authorize enrollment.
func enroll(ctx context.Context, car *vehicle.Vehicle, pub *ecdh.PublicKey) string {
	summary, err := car.KeySummary(ctx)
	if err != nil || summary == nil || summary.GetSlotMask() == 0 || bits.OnesCount32(summary.GetSlotMask()) != int(summary.GetNumberOfEntries()) {
		return roleFailure
	}
	for slot, mask := uint32(0), summary.GetSlotMask(); mask != 0; slot, mask = slot+1, mask>>1 {
		if mask&1 == 0 {
			continue
		}
		entry, err := car.KeyInfoBySlot(ctx, slot)
		if err != nil || entry == nil || entry.GetSlot() != slot || len(entry.GetPublicKey().GetPublicKeyRaw()) != 65 {
			return roleFailure
		}
		if bytes.Equal(entry.GetPublicKey().GetPublicKeyRaw(), pub.Bytes()) {
			if entry.GetKeyRole() != monitorRole {
				return roleFailure
			}
			return "Key already listed. Connect to verify it."
		}
	}
	if car.SendAddKeyRequestWithRole(ctx, pub, monitorRole, vcsec.KeyFormFactor_KEY_FORM_FACTOR_IOS_DEVICE) != nil {
		return "Key request could not be confirmed."
	}
	return "Review Vehicle Monitor on the car, approve with your key card, then connect."
}

// Ask VCSEC about this specific public point inside the authenticated session.
func verifyRole(ctx context.Context, car *vehicle.Vehicle, pub *ecdh.PublicKey) bool {
	query := &vcsec.InformationRequest{
		InformationRequestType: vcsec.InformationRequestType_INFORMATION_REQUEST_TYPE_GET_WHITELIST_ENTRY_INFO,
		Key:                    &vcsec.InformationRequest_PublicKey{PublicKey: pub.Bytes()},
	}
	payload, err := proto.Marshal(&vcsec.UnsignedMessage{SubMessage: &vcsec.UnsignedMessage_InformationRequest{InformationRequest: query}})
	if err != nil {
		return false
	}
	data, err := car.Send(ctx, universal.Domain_DOMAIN_VEHICLE_SECURITY, payload, connector.AuthMethodGCM)
	var response vcsec.FromVCSECMessage
	if err != nil || proto.Unmarshal(data, &response) != nil {
		return false
	}
	entry := response.GetWhitelistEntryInfo()
	return entry != nil && entry.GetKeyRole() == monitorRole && bytes.Equal(entry.GetPublicKey().GetPublicKeyRaw(), pub.Bytes())
}
func (l *link) run(car *vehicle.Vehicle, pub *ecdh.PublicKey) {
	setup, cancel := context.WithTimeout(l.ctx, 20*time.Second)
	defer cancel()
	if car.Connect(setup) != nil {
		l.status("Connection failed.", true)
		return
	}
	if l.enroll {
		l.status(enroll(setup, car, pub), true)
		return
	}
	// Verify VCSEC role before establishing the infotainment session.
	if car.StartSession(setup, []universal.Domain{universal.Domain_DOMAIN_VEHICLE_SECURITY}) != nil {
		l.status(roleFailure, true)
		return
	}
	l.readyDomain.Store(int32(universal.Domain_DOMAIN_VEHICLE_SECURITY))
	if !verifyRole(setup, car, pub) {
		l.status(roleFailure, true)
		return
	}
	if car.StartSession(setup, []universal.Domain{universal.Domain_DOMAIN_INFOTAINMENT}) != nil {
		l.status("Vehicle data session unavailable.", true)
		return
	}
	l.readyDomain.Store(int32(universal.Domain_DOMAIN_INFOTAINMENT))
	cancel()
	l.status("Vehicle Monitor connected.", false)
	nextRole := time.Now().Add(20 * time.Second)
	var nextDrive time.Time
	type optionalPoll struct {
		category vehicle.StateCategory
		interval time.Duration
		due      time.Time
	}
	polls := []optionalPoll{
		{category: vehicle.StateCategoryCharge, interval: 15 * time.Second},
		{category: vehicle.StateCategoryMedia, interval: 2 * time.Second},
		{category: vehicle.StateCategoryMediaDetail, interval: 2 * time.Second},
		{category: vehicle.StateCategoryClosures, interval: 3 * time.Second},
		{category: vehicle.StateCategoryLocation, interval: 3 * time.Second},
		{category: vehicle.StateCategoryClimate, interval: 12 * time.Second},
	}
	// The SDK matches each encrypted reply to its request. A slow reply may
	// span several drive ticks, but only one optional RPC may occupy this slot.
	pollCtx, stopPolling := context.WithCancel(l.ctx)
	var completion <-chan time.Time
	var activeIndex int
	defer func() {
		stopPolling()
		if completion != nil {
			<-completion
		}
	}()
	cursor := 0
	var driveDelay time.Duration
	for l.ctx.Err() == nil {
		if !time.Now().Before(nextRole) {
			ctx, stop := context.WithTimeout(l.ctx, 3*time.Second)
			verified := verifyRole(ctx, car, pub)
			stop()
			if !verified {
				l.status(roleFailure, true)
				return
			}
			nextRole = time.Now().Add(20 * time.Second)
		}
		if !time.Now().Before(nextDrive) {
			err := l.read(pollCtx, car, vehicle.StateCategoryDrive, 2*time.Second)
			driveDelay = drivestate.RetryDelay(driveDelay, err)
			nextDrive = time.Now().Add(driveDelay)
		}
		select {
		case due := <-completion:
			polls[activeIndex].due = due
			completion = nil
		default:
		}
		// Leave room for role re-verification. No timer queues or waiting
		// optional reads are accumulated while the current RPC is outstanding.
		if completion == nil && time.Until(nextRole) > optionalTimeout {
			for n := 0; n < len(polls); n++ {
				idx := (cursor + n) % len(polls)
				poll := polls[idx]
				if time.Now().Before(poll.due) {
					continue
				}
				done := make(chan time.Time, 1)
				activeIndex, completion = idx, done
				cursor = (idx + 1) % len(polls)
				go func() {
					delay := poll.interval
					if err := l.read(pollCtx, car, poll.category, optionalTimeout); err != nil {
						delay = max(delay, 15*time.Second)
					}
					done <- time.Now().Add(delay)
				}()
				break
			}
		}
		select {
		case <-l.ctx.Done():
			return
		case <-time.After(pollStep):
		}
	}
}
func stamp(ts *timestamppb.Timestamp) float64 {
	if ts == nil || ts.CheckValid() != nil {
		return 0
	}
	return float64(ts.Seconds) + float64(ts.Nanos)/1e9
}
func (l *link) read(parent context.Context, car *vehicle.Vehicle, category vehicle.StateCategory, timeout time.Duration) error {
	ctx, stop := context.WithTimeout(parent, timeout)
	defer stop()
	data, err := car.GetState(ctx, category)
	if parent.Err() != nil {
		return parent.Err()
	}
	if ctx.Err() != nil {
		err = ctx.Err()
	}
	if err != nil {
		data = nil
	}
	event := map[string]any{}
	switch category {
	case vehicle.StateCategoryDrive:
		d := data.GetDriveState()
		event["kind"], event["time"] = "drive", stamp(d.GetTimestamp())
		if d == nil && err == nil {
			err = errors.New("missing drive state")
		}
		drivestate.AddTripFields(event, d)
		drivestate.AddOrbitDrive(event, d)
		// Newer firmware exposes fractional speed. Preserve zero and field absence.
		if d.GetOptionalSpeedFloat() != nil {
			v := float64(d.GetSpeedFloat())
			if !math.IsNaN(v) && !math.IsInf(v, 0) {
				event["mph"] = v
			}
		} else if d.GetOptionalSpeed() != nil {
			event["mph"] = d.GetSpeed()
		}
		if d.GetOptionalPower() != nil {
			event["kw"] = d.GetPower()
		}
		shift := d.GetShiftState()
		switch {
		case shift.GetP() != nil:
			event["gear"] = "P"
		case shift.GetR() != nil:
			event["gear"] = "R"
		case shift.GetN() != nil:
			event["gear"] = "N"
		case shift.GetD() != nil:
			event["gear"] = "D"
		}
	case vehicle.StateCategoryCharge:
		c := data.GetChargeState()
		event["kind"], event["time"] = "charge", stamp(c.GetTimestamp())
		if c.GetOptionalBatteryLevel() != nil {
			event["percent"] = c.GetBatteryLevel()
		}
	case vehicle.StateCategoryClosures:
		state := data.GetClosuresState()
		event["kind"], event["time"] = "closures", stamp(state.GetTimestamp())
		drivestate.AddClosures(event, state)
	case vehicle.StateCategoryClimate:
		state := data.GetClimateState()
		event["kind"], event["time"] = "climate", stamp(state.GetTimestamp())
		if state.GetOptionalSteeringWheelHeater() != nil {
			event["heater"] = state.GetSteeringWheelHeater()
		}
	case vehicle.StateCategoryMedia:
		state := data.GetMediaState()
		event["kind"], event["time"] = "media", stamp(state.GetTimestamp())
		drivestate.AddMedia(event, state)
	case vehicle.StateCategoryMediaDetail:
		state := data.GetMediaDetailState()
		event["kind"], event["time"] = "mediaDetail", stamp(state.GetTimestamp())
		event["readFailed"] = err != nil
		drivestate.AddDetail(event, state)
	case vehicle.StateCategoryLocation:
		state := data.GetLocationState()
		event["kind"], event["time"] = "location", stamp(state.GetTimestamp())
		drivestate.AddLocation(event, state)
	}
	l.emit(event)
	return err
}

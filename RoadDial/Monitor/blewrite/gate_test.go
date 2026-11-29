package blewrite

import (
	"context"
	"errors"
	"testing"
	"time"

	c "github.com/teslamotors/vehicle-command/pkg/protocol/protobuf/carserver"
	"google.golang.org/protobuf/proto"
)

func TestLateOptionalAckStillAllowsNextDriveRead(t *testing.T) {
	session, closeSession := context.WithCancel(context.Background())
	defer closeSession()
	gate := New(session, 2*time.Second, closeSession)
	type write struct {
		seq  int64
		kind string
	}
	outbound := make(chan write, 4)
	submit := func(seq int64, b []byte) { outbound <- write{seq, string(b)} }
	opt, stop := context.WithTimeout(session, 350*time.Millisecond)
	defer stop()
	optional := make(chan error, 1)
	go func() { optional <- gate.Send(opt, []byte("mediaDetail"), submit) }()
	first := <-outbound
	if err := <-optional; !errors.Is(err, context.DeadlineExceeded) {
		t.Fatal("optional request did not expire")
	}

	queued, cancel := context.WithCancel(session)
	dropped := make(chan error, 1)
	go func() { dropped <- gate.Send(queued, []byte("canceled"), submit) }()
	cancel()
	if !errors.Is(<-dropped, context.Canceled) {
		t.Fatal("cancellation lost")
	}

	// The next DriveState is due. The optional frame still waits on its GATT ACK.
	time.Sleep(160 * time.Millisecond)
	drive, stopDrive := context.WithTimeout(session, time.Second)
	defer stopDrive()
	sent := make(chan error, 1)
	inbound := make(chan []byte, 1)
	mph := make(chan uint32, 1)
	go func() {
		err := gate.Send(drive, []byte("drive"), submit)
		sent <- err
		if err != nil {
			return
		}
		select {
		case packet := <-inbound:
			var sample c.DriveState
			if proto.Unmarshal(packet, &sample) == nil && sample.GetOptionalSpeed() != nil {
				mph <- sample.GetSpeed()
			}
		case <-drive.Done():
		}
	}()
	select {
	case <-outbound:
		t.Fatal("overlapping physical frame")
	case <-time.After(40 * time.Millisecond):
	}
	gate.Ack(first.seq, true)
	var next write
	select {
	case next = <-outbound:
	case <-drive.Done():
		t.Fatal("drive frame was not submitted")
	}
	if next.kind != "drive" || next.seq <= first.seq {
		t.Fatal("incorrect queued frame")
	}
	gate.Ack(first.seq, true)
	select {
	case <-sent:
		t.Fatal("old ACK completed a new drive read")
	case <-time.After(5 * time.Millisecond):
	}
	gate.Ack(next.seq, true)
	if err := <-sent; err != nil || session.Err() != nil {
		t.Fatal("drive request lost the session")
	}

	packet, err := proto.Marshal(&c.DriveState{OptionalSpeed: &c.DriveState_Speed{Speed: 42}})
	if err != nil {
		t.Fatal(err)
	}
	inbound <- packet
	select {
	case v := <-mph:
		if v != 42 {
			t.Fatal("wrong speed on next drive sample")
		}
	case <-drive.Done():
		t.Fatal("drive speed sample unavailable")
	}
}

func TestMissingAckRetiresSessionAndLateAckCannotReviveIt(t *testing.T) {
	session, cancel := context.WithCancel(context.Background())
	defer cancel()
	failed := make(chan struct{})
	gate := New(session, 15*time.Millisecond, func() { close(failed); cancel() })
	var seq int64
	err := gate.Send(context.Background(), []byte("fixture"), func(id int64, _ []byte) { seq = id })
	if err == nil {
		t.Fatal("missing physical ACK succeeded")
	}
	select {
	case <-failed:
	case <-time.After(time.Second):
		t.Fatal("recovery never signaled")
	}
	gate.Ack(seq, true)
	if gate.Send(context.Background(), nil, func(int64, []byte) { t.Fatal("failed link reused") }) == nil {
		t.Fatal("failed link accepted new frame")
	}
}

// Package blewrite serializes physical GATT frames across logical read deadlines.
package blewrite

import (
	"context"
	"errors"
	"sync"
	"time"
)

var ErrWrite = errors.New("Bluetooth write failed")

type frame struct {
	sequence int64
	done     chan struct{}
	err      error
	timer    *time.Timer
}

// A request may stop waiting before CoreBluetooth acknowledges its last chunk.
// Only that acknowledgement or session failure retires the physical frame.
type Gate struct {
	session  context.Context
	timeout  time.Duration
	fail     func()
	mu       sync.Mutex
	sequence int64
	active   *frame
	failed   bool
}

func New(session context.Context, timeout time.Duration, fail func()) *Gate {
	return &Gate{session: session, timeout: timeout, fail: fail}
}

func (g *Gate) Send(ctx context.Context, data []byte, submit func(int64, []byte)) error {
	for {
		g.mu.Lock()
		if err := ctx.Err(); err != nil {
			g.mu.Unlock()
			return err
		}
		if err := g.session.Err(); err != nil {
			g.mu.Unlock()
			return err
		}
		if g.failed {
			g.mu.Unlock()
			return ErrWrite
		}
		if previous := g.active; previous != nil {
			g.mu.Unlock()
			select {
			case <-previous.done:
				continue
			case <-ctx.Done():
				return ctx.Err()
			case <-g.session.Done():
				return g.session.Err()
			}
		}
		g.sequence++
		f := &frame{sequence: g.sequence, done: make(chan struct{})}
		g.active = f
		f.timer = time.AfterFunc(g.timeout, func() { g.expire(f) })
		g.mu.Unlock()
		// submit synchronously copies the bytes into Swift before it returns.
		submit(f.sequence, data)
		select {
		case <-f.done:
			return f.err
		case <-ctx.Done():
			return ctx.Err()
		case <-g.session.Done():
			return g.session.Err()
		}
	}
}

func (g *Gate) Ack(sequence int64, ok bool) {
	g.mu.Lock()
	defer g.mu.Unlock()
	f := g.active
	if f == nil || f.sequence != sequence {
		return
	}
	f.timer.Stop()
	if !ok {
		f.err = ErrWrite
	}
	g.active = nil
	close(f.done)
}

func (g *Gate) expire(f *frame) {
	g.mu.Lock()
	if g.active != f {
		g.mu.Unlock()
		return
	}
	g.failed = true
	f.err = ErrWrite
	g.active = nil
	close(f.done)
	g.mu.Unlock()
	if g.session.Err() == nil {
		g.fail()
	}
}

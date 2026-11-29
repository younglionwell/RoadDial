package main

import (
	"bytes"
	"crypto/rand"
	"encoding/json"
	"testing"
	"time"

	auth "github.com/teslamotors/vehicle-command/internal/authentication"
	c "github.com/teslamotors/vehicle-command/pkg/protocol/protobuf/carserver"
	k "github.com/teslamotors/vehicle-command/pkg/protocol/protobuf/keys"
	u "github.com/teslamotors/vehicle-command/pkg/protocol/protobuf/universalmessage"
	v "github.com/teslamotors/vehicle-command/pkg/protocol/protobuf/vcsec"
	"google.golang.org/protobuf/proto"
	"google.golang.org/protobuf/types/known/timestamppb"
)

type peer struct {
	domains    map[u.Domain]*auth.Verifier
	mediaReads int
}

func (p *peer) encryptReply(t *testing.T, frame qaFrame) ([]byte, string) {
	t.Helper()
	msg := new(u.RoutableMessage)
	if err := proto.Unmarshal(frame.data, msg); err != nil {
		t.Fatal(err)
	}
	domain := msg.GetToDestination().GetDomain()
	response := &u.RoutableMessage{
		ToDestination: msg.FromDestination, FromDestination: msg.ToDestination,
		RequestUuid: msg.Uuid, Uuid: make([]byte, 16),
	}
	if _, err := rand.Read(response.Uuid); err != nil {
		t.Fatal(err)
	}
	kind := "setup"
	if handshake := msg.GetSessionInfoRequest(); handshake != nil {
		key, err := auth.NewECDHPrivateKey(rand.Reader)
		if err != nil {
			t.Fatal(err)
		}
		vf, err := auth.NewVerifier(key, []byte("AAAAAAAAAAAAAAAAA"), domain, handshake.PublicKey)
		if err != nil {
			t.Fatal(err)
		}
		p.domains[domain] = vf
		if err := vf.SetSessionInfo(msg.Uuid, response); err != nil {
			t.Fatal(err)
		}
	} else {
		vf := p.domains[domain]
		if vf == nil {
			t.Fatal("request before establishing session")
		}
		if msg.GetFlags()&(1<<u.Flags_FLAG_ENCRYPT_RESPONSE) == 0 {
			t.Fatal("plaintext reply requested")
		}
		plain, err := vf.Verify(msg)
		if err != nil {
			t.Fatal(err)
		}
		var data proto.Message
		switch domain {
		case u.Domain_DOMAIN_VEHICLE_SECURITY:
			query := new(v.UnsignedMessage)
			if err := proto.Unmarshal(plain, query); err != nil {
				t.Fatal(err)
			}
			request := query.GetInformationRequest()
			if request.GetInformationRequestType() != v.InformationRequestType_INFORMATION_REQUEST_TYPE_GET_WHITELIST_ENTRY_INFO {
				t.Fatal("unexpected role query")
			}
			data = &v.FromVCSECMessage{SubMessage: &v.FromVCSECMessage_WhitelistEntryInfo{WhitelistEntryInfo: &v.WhitelistEntryInfo{
				KeyRole: k.Role_ROLE_VEHICLE_MONITOR, PublicKey: &v.PublicKey{PublicKeyRaw: bytes.Clone(request.GetPublicKey())},
			}}}
		case u.Domain_DOMAIN_INFOTAINMENT:
			action := new(c.Action)
			if err := proto.Unmarshal(plain, action); err != nil {
				t.Fatal(err)
			}
			q := action.GetVehicleAction().GetGetVehicleData()
			if q == nil {
				t.Fatal("unexpected vehicle action")
			}
			sample := &c.VehicleData{}
			switch {
			case q.GetGetDriveState() != nil:
				kind = "drive"
				sample.DriveState = &c.DriveState{Timestamp: timestamppb.Now(), OptionalSpeed: &c.DriveState_Speed{Speed: 17}}
			case q.GetGetMediaState() != nil:
				kind = "media"
				p.mediaReads++
				titles := []string{"first", "expired", "current"}
				if p.mediaReads > len(titles) {
					t.Fatal("unexpected extra media request")
				}
				sample.MediaState = &c.MediaState{Timestamp: timestamppb.Now(), OptionalNowPlayingTitle: &c.MediaState_NowPlayingTitle{NowPlayingTitle: titles[p.mediaReads-1]}}
			default:
				kind = "optional"
			}
			data = &c.Response{ResponseMsg: &c.Response_VehicleData{VehicleData: sample}}
		default:
			t.Fatal("unexpected session domain")
		}
		payload, err := proto.Marshal(data)
		if err != nil {
			t.Fatal(err)
		}
		response.Payload = &u.RoutableMessage_ProtobufMessageAsBytes{ProtobufMessageAsBytes: payload}
		if err := vf.Encrypt(response, auth.RequestID(msg), 1); err != nil {
			t.Fatal(err)
		}
	}
	payload, err := proto.Marshal(response)
	if err != nil {
		t.Fatal(err)
	}
	return payload, kind
}

func TestOptionalReplyAcrossDriveTicks(t *testing.T) {
	p := peer{domains: make(map[u.Domain]*auth.Verifier)}
	session := beginFixture()
	if session == 0 {
		t.Fatal("fixture failed to start")
	}
	defer RDStop(session)
	var heldFrame qaFrame
	var held, expired []byte
	var delivery <-chan time.Time
	var issued time.Time
	var drives, drivesAtIssue int
	var acceptedFirst, timedOut bool
	limit := time.After(40 * time.Second)
	for {
		select {
		case <-limit:
			t.Fatalf("did not recover from missing response: %d media requests, %d drive samples", p.mediaReads, drives)
		case <-delivery:
			deliverFixture(heldFrame, held)
			delivery = nil
		case frame := <-writes:
			payload, kind := p.encryptReply(t, frame)
			RDWritten(frame.id, frame.seq, 1)
			if kind == "optional" && !issued.IsZero() && time.Since(issued) < 600*time.Millisecond {
				t.Fatal("second optional request started while media was outstanding")
			}
			if kind != "media" {
				deliverFixture(frame, payload)
				continue
			}
			if p.mediaReads == 3 {
				if !timedOut || time.Since(issued) < 15*time.Second {
					t.Fatal("missing reply did not back off independently")
				}
				// The original encrypted reply also arrives during a newer request
				// for the same category. Only its original receiver may consume it.
				deliverFixture(frame, expired)
			}
			held, heldFrame, issued, drivesAtIssue = payload, frame, time.Now(), drives
			if p.mediaReads == 2 {
				expired = payload
				delivery = time.After(2800 * time.Millisecond)
			} else {
				delivery = time.After(650 * time.Millisecond)
			}
		case data := <-events:
			var e struct {
				Kind, Title string
				Time, MPH   float64
				Done        bool
			}
			if err := json.Unmarshal(data, &e); err != nil {
				t.Fatal(err)
			}
			switch e.Kind {
			case "status":
				if e.Done {
					t.Fatal("session terminated")
				}
			case "drive":
				if e.MPH != 17 {
					t.Fatal("drive data was lost or received the wrong response")
				}
				drives++
			case "media":
				switch e.Title {
				case "first":
					if drives <= drivesAtIssue {
						t.Fatal("drive paused for 650 ms media read")
					}
					acceptedFirst = true
				case "":
					if !acceptedFirst || e.Time != 0 || drives-drivesAtIssue < 2 {
						t.Fatal("failed to sustain drive during missing response")
					}
					timedOut = true
				case "expired":
					t.Fatal("expired / out-of-order response surfaced")
				case "current":
					if !timedOut || drives <= drivesAtIssue {
						t.Fatal("new media failed to recover alongside drive")
					}
					t.Logf("delayed media accepted, timeout cleared, late replies rejected, new request recovered; %d valid drive samples", drives)
					return
				default:
					t.Fatal("unrecognized sample")
				}
			}
		}
	}
}

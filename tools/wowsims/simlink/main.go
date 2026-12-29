// Sim links (Jay, Dec 27): runs WoWSims Forever share links exactly as they were built (gear, talents, rotation,
// buffs, encounter), e.g. the ones on a guide page, and reports DPS plus each player's and pet's casts and damage.
// Copied into a wowsims/forever checkout as cmd/simlink and run with --tags=with_db. Input on stdin:
// {"iterations": 10000, "links": [{"name": "...", "hash": "<the part after # in the link>"}]}. Output JSON on stdout.
package main

import (
	"bytes"
	"compress/zlib"
	"encoding/base64"
	"encoding/json"
	"fmt"
	"io"
	"os"
	"strings"

	"google.golang.org/protobuf/encoding/protojson"
	googleProto "google.golang.org/protobuf/proto"

	"github.com/wowsims/forever/sim"
	"github.com/wowsims/forever/sim/core"
	"github.com/wowsims/forever/sim/core/proto"
)

type Link struct {
	Name string `json:"name"`
	Hash string `json:"hash"`
}

// Override runs a second copy of every link with these changes (e.g. an Alliance version of a Horde setup).
type Override struct {
	Name         string          `json:"name"`
	Race         string          `json:"race"`         // e.g. RaceNightElf
	RaidBuffsOff []string        `json:"raidBuffsOff"` // RaidBuffs fields to switch off, e.g. windfury_totem
	Gear         map[string]Item `json:"gear"`         // slot name (head ... ranged) -> item, replacing that slot
	Only         string          `json:"only"`         // apply to this link name only (empty = every link)
	PetUptime    *float64        `json:"petUptime"`    // hunters: share of the fight the pet lives (WoWSims' Pet Uptime; 0 = no pet)
	Duration     float64         `json:"duration"`     // fight length in seconds (no variation)
}

type Item struct {
	ID      int32 `json:"id"`
	Enchant int32 `json:"enchant"`
}

var slotIndex = map[string]int{"head": 0, "neck": 1, "shoulder": 2, "back": 3, "chest": 4, "wrist": 5, "hands": 6, "waist": 7,
	"legs": 8, "feet": 9, "finger1": 10, "finger2": 11, "trinket1": 12, "trinket2": 13, "main_hand": 14, "off_hand": 15, "ranged": 16}

type Input struct {
	Iterations int32      `json:"iterations"`
	Links      []Link     `json:"links"`
	Overrides  []Override `json:"overrides"`
	SkipBase   bool       `json:"skipBase"` // run only the override copies
}

func decode(hash string) (*proto.IndividualSimSettings, error) {
	h := strings.TrimSpace(hash)
	raw, err := base64.StdEncoding.DecodeString(h)
	if err != nil {
		if raw, err = base64.URLEncoding.DecodeString(h); err != nil {
			if raw, err = base64.RawURLEncoding.DecodeString(h); err != nil {
				return nil, err
			}
		}
	}
	zr, err := zlib.NewReader(bytes.NewReader(raw))
	if err != nil {
		return nil, err
	}
	data, err := io.ReadAll(zr)
	if err != nil {
		return nil, err
	}
	s := &proto.IndividualSimSettings{}
	if err := googleProto.Unmarshal(data, s); err != nil {
		return nil, err
	}
	return s, nil
}

func actions(acts []*proto.ActionMetrics, n float64) []map[string]any {
	out := []map[string]any{}
	for _, a := range acts {
		casts, hits, crits, misses, dmg := 0.0, 0.0, 0.0, 0.0, 0.0
		for _, t := range a.Targets {
			casts += float64(t.Casts)
			hits += float64(t.Hits)
			crits += float64(t.Crits)
			misses += float64(t.Misses)
			dmg += t.Damage
		}
		out = append(out, map[string]any{"spell": a.Id.GetSpellId(), "item": a.Id.GetItemId(), "other": a.Id.GetOtherId().String(),
			"tag": a.Id.Tag, "melee": a.IsMelee, "casts": casts / n, "hits": hits / n, "crits": crits / n, "misses": misses / n, "damage": dmg / n})
	}
	return out
}

func main() {
	sim.RegisterAll()
	b, err := io.ReadAll(os.Stdin)
	if err != nil {
		panic(err)
	}
	var in Input
	if err := json.Unmarshal(b, &in); err != nil {
		panic(err)
	}
	if in.Iterations <= 0 {
		in.Iterations = 10000
	}
	pj := protojson.MarshalOptions{UseProtoNames: true}
	results := []map[string]any{}
	type job struct {
		l  Link
		ov *Override
	}
	jobs := []job{}
	if !in.SkipBase {
		for _, l := range in.Links {
			jobs = append(jobs, job{l, nil})
		}
	}
	for i := range in.Overrides {
		for _, l := range in.Links {
			if in.Overrides[i].Only != "" && !strings.Contains(l.Name, in.Overrides[i].Only) {
				continue
			}
			jobs = append(jobs, job{l, &in.Overrides[i]})
		}
	}
	for _, j := range jobs {
		l := j.l
		r := map[string]any{"name": l.Name}
		if j.ov != nil {
			r["name"] = l.Name + " [" + j.ov.Name + "]"
			r["variant"] = j.ov.Name
		}
		s, err := decode(l.Hash)
		if err == nil && j.ov != nil {
			if j.ov.Race != "" {
				s.Player.Race = proto.Race(proto.Race_value[j.ov.Race])
			}
			if len(j.ov.Gear) > 0 && s.Player.Equipment != nil {
				for len(s.Player.Equipment.Items) < 17 {
					s.Player.Equipment.Items = append(s.Player.Equipment.Items, &proto.ItemSpec{})
				}
				for slot, it := range j.ov.Gear {
					if k, ok := slotIndex[slot]; ok {
						s.Player.Equipment.Items[k] = &proto.ItemSpec{Id: it.ID, Enchant: it.Enchant}
					}
				}
			}
			if j.ov.PetUptime != nil {
				if h := s.Player.GetHunter(); h != nil && h.Options != nil && h.Options.ClassOptions != nil {
					h.Options.ClassOptions.PetUptime = *j.ov.PetUptime
				}
			}
			if j.ov.Duration > 0 && s.Encounter != nil {
				s.Encounter.Duration = j.ov.Duration
				s.Encounter.DurationVariation = 0
			}
			if len(j.ov.RaidBuffsOff) > 0 && s.RaidBuffs != nil {
				jb, _ := protojson.MarshalOptions{UseProtoNames: true}.Marshal(s.RaidBuffs)
				m := map[string]any{}
				_ = json.Unmarshal(jb, &m)
				for _, k := range j.ov.RaidBuffsOff {
					delete(m, k)
				}
				jb, _ = json.Marshal(m)
				rb := &proto.RaidBuffs{}
				if e2 := protojson.Unmarshal(jb, rb); e2 == nil {
					s.RaidBuffs = rb
				}
			}
		}
		if err != nil {
			r["error"] = "decode: " + err.Error()
			results = append(results, r)
			continue
		}
		p := s.Player
		setup := map[string]any{}
		for k, m := range map[string]googleProto.Message{"player": p, "raidBuffs": s.RaidBuffs, "partyBuffs": s.PartyBuffs,
			"debuffs": s.Debuffs, "encounter": s.Encounter} {
			if m == nil {
				continue
			}
			var v any
			jb, _ := pj.Marshal(m)
			_ = json.Unmarshal(jb, &v)
			setup[k] = v
		}
		r["setup"] = setup
		res := core.RunRaidSimConcurrent(&proto.RaidSimRequest{
			Raid:       core.SinglePlayerRaidProto(p, s.PartyBuffs, s.RaidBuffs, s.Debuffs),
			Encounter:  s.Encounter,
			SimOptions: &proto.SimOptions{Iterations: in.Iterations, RandomSeed: 1234},
		})
		if res.Error != nil {
			r["error"] = res.Error.Message
			results = append(results, r)
			continue
		}
		n := float64(in.Iterations)
		pm := res.RaidMetrics.Parties[0].Players[0]
		r["dps"] = res.RaidMetrics.Dps.Avg
		r["stdev"] = res.RaidMetrics.Dps.Stdev
		r["playerDps"] = pm.Dps.Avg
		r["avgDuration"] = res.AvgIterationDuration
		r["actions"] = actions(pm.Actions, n)
		auras := []map[string]any{}
		for _, au := range pm.Auras {
			auras = append(auras, map[string]any{"spell": au.Id.GetSpellId(), "item": au.Id.GetItemId(), "uptime": au.UptimeSecondsAvg, "procs": au.ProcsAvg})
		}
		r["auras"] = auras
		pets := []map[string]any{}
		for _, pt := range pm.Pets {
			pets = append(pets, map[string]any{"name": pt.Name, "dps": pt.Dps.Avg, "actions": actions(pt.Actions, n)})
		}
		r["pets"] = pets
		fmt.Fprintf(os.Stderr, "%-50s %8.1f DPS (+-%.1f)\n", r["name"], res.RaidMetrics.Dps.Avg, res.RaidMetrics.Dps.Stdev)
		results = append(results, r)
	}
	out, _ := json.MarshalIndent(map[string]any{"iterations": in.Iterations, "results": results}, "", " ")
	fmt.Println(string(out))
}

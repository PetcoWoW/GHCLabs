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

type Input struct {
	Iterations int32  `json:"iterations"`
	Links      []Link `json:"links"`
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
	for _, l := range in.Links {
		r := map[string]any{"name": l.Name}
		s, err := decode(l.Hash)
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
		fmt.Fprintf(os.Stderr, "%-34s %8.1f DPS (+-%.1f)\n", l.Name, res.RaidMetrics.Dps.Avg, res.RaidMetrics.Dps.Stdev)
		results = append(results, r)
	}
	out, _ := json.MarshalIndent(map[string]any{"iterations": in.Iterations, "results": results}, "", " ")
	fmt.Println(string(out))
}

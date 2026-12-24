// Levers (Jay, Dec 23): one character's sim on WoWSims Forever's own rogue rotation, then the same sim with one
// thing changed at a time (an item, an enchant, a consumable, a rotation switch), and stat weights. Copied into a
// wowsims/forever checkout as cmd/levers and run with --tags=with_db. The character comes in as JSON on stdin
// (never stored in GHCLabs: it's a guild member's gear); the results go to stdout as JSON.
package main

import (
	"encoding/json"
	"fmt"
	"io"
	"os"
	"sort"

	"google.golang.org/protobuf/encoding/protojson"
	googleProto "google.golang.org/protobuf/proto"

	"github.com/wowsims/forever/sim"
	"github.com/wowsims/forever/sim/core"
	"github.com/wowsims/forever/sim/core/proto"
)

type Item struct {
	ID      int32 `json:"id"`
	Enchant int32 `json:"enchant,omitempty"`
}

type Variant struct {
	Name     string            `json:"name"`
	Slots    map[string]Item   `json:"slots"`    // slot number (0 head ... 16 ranged) -> item
	Consumes json.RawMessage   `json:"consumes"` // a whole ConsumesSpec in protojson, replacing the base one
	AplVars  map[string]string `json:"aplVars"`  // rotation variable -> constant
	Talents  string            `json:"talents"`
}

type Config struct {
	Race        string          `json:"race"`
	Talents     string          `json:"talents"`
	Professions []string        `json:"professions"`
	Iterations  int32           `json:"iterations"`
	Duration    float64         `json:"duration"`
	Gear        []Item          `json:"gear"`
	Consumes    json.RawMessage `json:"consumes"`
	Variants    []Variant       `json:"variants"`
	Weights     bool            `json:"weights"`
	Metrics     bool            `json:"metrics"` // the base sim's casts and damage per spell, and aura uptimes
	AplPath     string          `json:"aplPath"`
	Windfury    bool            `json:"windfury"` // add Windfury Totem to the raid buffs (Horde raids)
}

type Result struct {
	Name  string  `json:"name"`
	Dps   float64 `json:"dps"`
	Stdev float64 `json:"stdev"`
	Delta float64 `json:"delta"`
	Error string  `json:"error,omitempty"`
}

func must(err error) {
	if err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
}

func main() {
	sim.RegisterAll()
	raw, err := io.ReadAll(os.Stdin)
	must(err)
	var cfg Config
	must(json.Unmarshal(raw, &cfg))
	if cfg.AplPath == "" {
		cfg.AplPath = "ui/specs/rogue/dps/apls/default.apl.json"
	}
	aplJSON, err := os.ReadFile(cfg.AplPath)
	must(err)
	baseRotation := core.APLRotationFromJsonString(string(aplJSON))

	var baseConsumes proto.ConsumesSpec
	must(protojson.Unmarshal(cfg.Consumes, &baseConsumes))

	raidBuffs := &proto.RaidBuffs{MarkOfTheWild: true, PowerWordFortitude: true, ArcaneIntellect: true, BattleShout: 1,
		TrueshotAura: true, LeaderOfThePack: true, StrengthOfEarthTotem: 1, GraceOfAirTotem: 1, WindfuryTotem: cfg.Windfury}
	partyBuffs := &proto.PartyBuffs{}
	debuffs := &proto.Debuffs{SunderArmor: true, FaerieFire: true, CurseOfRecklessness: true, HuntersMark: true}
	indiv := &proto.IndividualBuffs{GreaterBlessingOfKings: true, GreaterBlessingOfMight: 1}

	build := func(v *Variant) (*proto.Player, *proto.Encounter) {
		eq := &proto.EquipmentSpec{}
		for _, it := range cfg.Gear {
			eq.Items = append(eq.Items, &proto.ItemSpec{Id: it.ID, Enchant: it.Enchant})
		}
		consumes := googleProto.Clone(&baseConsumes).(*proto.ConsumesSpec)
		rotation := googleProto.Clone(baseRotation).(*proto.APLRotation)
		talents := cfg.Talents
		if v != nil {
			for k, it := range v.Slots {
				var slot int
				fmt.Sscanf(k, "%d", &slot)
				eq.Items[slot] = &proto.ItemSpec{Id: it.ID, Enchant: it.Enchant}
			}
			if len(v.Consumes) > 0 {
				consumes = &proto.ConsumesSpec{}
				must(protojson.Unmarshal(v.Consumes, consumes))
			}
			for name, val := range v.AplVars {
				for _, vv := range rotation.ValueVariables {
					if vv.Name == name {
						vv.Value = &proto.APLValue{Value: &proto.APLValue_Const{Const: &proto.APLValueConst{Val: val}}}
					}
				}
			}
			if v.Talents != "" {
				talents = v.Talents
			}
		}
		player := &proto.Player{
			Name:          "Rogue",
			Race:          proto.Race(proto.Race_value[cfg.Race]),
			Class:         proto.Class_ClassRogue,
			Equipment:     eq,
			Consumables:   consumes,
			TalentsString: talents,
			Buffs:         indiv,
			Rotation:      rotation,
			Spec:          &proto.Player_Rogue{Rogue: &proto.Rogue{Options: &proto.Rogue_Options{ClassOptions: &proto.RogueOptions{}}}},
		}
		if len(cfg.Professions) > 0 {
			player.Profession1 = proto.Profession(proto.Profession_value[cfg.Professions[0]])
		}
		if len(cfg.Professions) > 1 {
			player.Profession2 = proto.Profession(proto.Profession_value[cfg.Professions[1]])
		}
		enc := core.MakeSingleTargetEncounter(10)
		enc.Duration = cfg.Duration
		return player, enc
	}

	run := func(name string, v *Variant) Result {
		player, enc := build(v)
		res := core.RunRaidSimConcurrent(&proto.RaidSimRequest{
			Raid:       core.SinglePlayerRaidProto(player, partyBuffs, raidBuffs, debuffs),
			Encounter:  enc,
			SimOptions: &proto.SimOptions{Iterations: cfg.Iterations, RandomSeed: 1234},
		})
		if res.Error != nil {
			return Result{Name: name, Error: res.Error.Message}
		}
		return Result{Name: name, Dps: res.RaidMetrics.Dps.Avg, Stdev: res.RaidMetrics.Dps.Stdev}
	}

	out := map[string]any{}
	base := run("Your gear now", nil)
	results := []Result{base}
	for i := range cfg.Variants {
		r := run(cfg.Variants[i].Name, &cfg.Variants[i])
		r.Delta = r.Dps - base.Dps
		results = append(results, r)
		fmt.Fprintf(os.Stderr, "%-45s %8.1f  %+7.1f %s\n", r.Name, r.Dps, r.Delta, r.Error)
	}
	sort.SliceStable(results[1:], func(i, j int) bool { return results[1+i].Delta > results[1+j].Delta })
	out["results"] = results

	if cfg.Metrics {
		player, enc := build(nil)
		res := core.RunRaidSimConcurrent(&proto.RaidSimRequest{
			Raid:       core.SinglePlayerRaidProto(player, partyBuffs, raidBuffs, debuffs),
			Encounter:  enc,
			SimOptions: &proto.SimOptions{Iterations: cfg.Iterations, RandomSeed: 1234},
		})
		if res.Error == nil {
			n := float64(cfg.Iterations)
			pm := res.RaidMetrics.Parties[0].Players[0]
			acts := []map[string]any{}
			for _, a := range pm.Actions {
				casts, hits, crits, misses, dmg := 0.0, 0.0, 0.0, 0.0, 0.0
				for _, t := range a.Targets {
					casts += float64(t.Casts)
					hits += float64(t.Hits)
					crits += float64(t.Crits)
					misses += float64(t.Misses)
					dmg += t.Damage
				}
				acts = append(acts, map[string]any{"spell": a.Id.GetSpellId(), "item": a.Id.GetItemId(), "other": a.Id.GetOtherId().String(),
					"tag": a.Id.Tag, "rank": a.Id.Rank, "melee": a.IsMelee, "casts": casts / n, "hits": hits / n, "crits": crits / n,
					"misses": misses / n, "damage": dmg / n})
			}
			auras := []map[string]any{}
			for _, au := range pm.Auras {
				auras = append(auras, map[string]any{"spell": au.Id.GetSpellId(), "item": au.Id.GetItemId(), "uptime": au.UptimeSecondsAvg, "procs": au.ProcsAvg})
			}
			tauras := []map[string]any{}
			for _, au := range res.EncounterMetrics.Targets[0].Auras {
				tauras = append(tauras, map[string]any{"spell": au.Id.GetSpellId(), "uptime": au.UptimeSecondsAvg, "procs": au.ProcsAvg})
			}
			out["metrics"] = map[string]any{"actions": acts, "auras": auras, "targetAuras": tauras, "avgDuration": res.AvgIterationDuration}
		} else {
			out["metricsError"] = res.Error.Message
		}
	}

	if cfg.Weights {
		player, enc := build(nil)
		sw := core.StatWeights(&proto.StatWeightsRequest{
			Player: player, RaidBuffs: raidBuffs, PartyBuffs: partyBuffs, Debuffs: debuffs, Encounter: enc,
			SimOptions:      &proto.SimOptions{Iterations: cfg.Iterations, RandomSeed: 1234},
			StatsToWeigh:    []proto.Stat{proto.Stat_StatAgility, proto.Stat_StatStrength, proto.Stat_StatAttackPower, proto.Stat_StatHitRating, proto.Stat_StatCritRating, proto.Stat_StatHasteRating},
			EpReferenceStat: proto.Stat_StatAttackPower,
		})
		if sw.Error != nil {
			out["weightsError"] = sw.Error.Message
		} else {
			w := map[string]float64{}
			ep := map[string]float64{}
			for _, s := range []proto.Stat{proto.Stat_StatAgility, proto.Stat_StatStrength, proto.Stat_StatAttackPower, proto.Stat_StatHitRating, proto.Stat_StatCritRating, proto.Stat_StatHasteRating} {
				w[s.String()] = sw.Dps.Weights.Stats[int(s)]
				ep[s.String()] = sw.Dps.EpValues.Stats[int(s)]
			}
			out["dpsPerPoint"] = w
			out["epVsAttackPower"] = ep
		}
	}
	b, _ := json.MarshalIndent(out, "", " ")
	fmt.Println(string(b))
}

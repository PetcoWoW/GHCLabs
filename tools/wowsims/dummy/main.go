// Virtual target dummy (Jay, Dec 28): a WoWSims Forever boss (level 63 armor, hit table, the sim's damage maths)
// where the Rogue Next Button WeakAura calls every press. The aura's own Lua (brain.lua) runs inside the sim through
// gopher-lua and sees only what the game shows it in combat (energy, combo points, stealth, bag counts); the driver
// presses whatever it shows, like a player would, and the sim does the rest. Runs side by side with WoWSims' own
// rotation on the same character, so the gap is the rotation alone.
//
// Copied into a wowsims/forever checkout as cmd/dummy (with zz_dummy.go as sim/rogue/zz_dummy.go) and run with
// --tags=with_db. The character comes in as JSON on stdin (never stored in GHCLabs); results go to stdout as JSON.
package main

import (
	"encoding/json"
	"fmt"
	"io"
	"os"
	"sort"
	"strings"
	"time"

	lua "github.com/yuin/gopher-lua"
	"google.golang.org/protobuf/encoding/protojson"

	"github.com/wowsims/forever/sim"
	"github.com/wowsims/forever/sim/core"
	"github.com/wowsims/forever/sim/core/proto"
	"github.com/wowsims/forever/sim/rogue"
)

type Item struct {
	ID      int32 `json:"id"`
	Enchant int32 `json:"enchant,omitempty"`
}

// A stretch of the fight away from the boss: "move" = nothing can be hit (no presses, no swings),
// "add" = the rogue swaps to a second target (combo points and bleed notes start over there).
type Break struct {
	At   float64 `json:"at"`
	Len  float64 `json:"len"`
	Kind string  `json:"kind"`
}

type Run struct {
	Name       string  `json:"name"`
	Driver     string  `json:"driver"` // "apl" (WoWSims' own rotation) or "wa" (the WeakAura)
	Breaks     []Break `json:"breaks"`
	Jitter     float64 `json:"jitter"`     // each break moves by up to this many seconds per pull
	ReactionMs float64 `json:"reactionMs"` // average delay from "the global cooldown is up" to the press
	Iterations int32   `json:"iterations"`
	Adds       bool    `json:"adds"` // put a second target in the encounter (needed for "add" breaks)
}

type Config struct {
	Race        string          `json:"race"`
	Talents     string          `json:"talents"`
	Professions []string        `json:"professions"`
	Duration    float64         `json:"duration"`
	Gear        []Item          `json:"gear"`
	Consumes    json.RawMessage `json:"consumes"`
	Windfury    bool            `json:"windfury"`
	Bags        map[string]int  `json:"bags"` // label -> count: frenzy, tea, sapper
	Runs        []Run           `json:"runs"`
	Timeline    int             `json:"timeline"` // log this many seconds of the first pull of each WA run
}

func must(err error) {
	if err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
}

// burst labels the button shows -> item ids (0 = a spell) and the name the game's cast event carries
var burstItem = map[string]int32{"FRENZY": 250943, "TEA": 7676, "SAPPER": 10646}
var castName = map[string]string{"FRENZY": "Major Frenzy Potion", "TEA": "Restore Energy", "SAPPER": "Goblin Sapper Charge",
	"EUREKA!": "Eureka!", "VANISH": "Vanish", "PREP": "Preparation"}
var bagName = map[string]string{"FRENZY": "Major Frenzy Potion", "TEA": "Thistle Tea", "SAPPER": "Goblin Sapper Charge"}

type driver struct {
	run   *Run
	cfg   *Config
	L     *lua.LState
	simv  *lua.LTable
	bags  map[string]int
	iter  int
	last  time.Duration
	begun bool

	breaks   []Break
	kind     string
	pressAt  time.Duration
	stuckFor map[string]time.Duration
	reg      bool
	started  time.Time

	// totals over all pulls
	fightTime                                 float64
	casts                                     map[string]float64
	waitEnergy, waitCD, waitOther, idleNoPick float64
	usedNext                                  float64
	unknown                                   map[string]float64
	timeline                                  []string
	dmCp                                      [6]float64
	finCp                                     map[string][6]float64
}

var drv *driver

func (d *driver) lua(fn string, args ...lua.LValue) string {
	must(d.L.CallByParam(lua.P{Fn: d.L.GetGlobal(fn), NRet: 1, Protect: true}, args...))
	r := d.L.Get(-1)
	d.L.Pop(1)
	if s, ok := r.(lua.LString); ok {
		return string(s)
	}
	return ""
}

func (d *driver) setBags() {
	t := d.L.NewTable()
	for label, n := range d.bags {
		t.RawSetString(bagName[label], lua.LNumber(n))
		t.RawSetInt(int(burstItem[label]), lua.LNumber(n))
	}
	d.simv.RawSetString("bags", t)
}

func (d *driver) newPull(sim *core.Simulation, r *rogue.Rogue) {
	if d.begun {
		d.fightTime += d.last.Seconds()
	}
	d.begun = true
	d.iter++
	if d.iter%10 == 1 {
		fmt.Fprintf(os.Stderr, "  %s: pull %d, %.0fs so far\n", d.run.Name, d.iter, time.Since(d.started).Seconds())
	}
	d.lua("SIM_RESET")
	d.bags = map[string]int{}
	for k, v := range d.cfg.Bags {
		d.bags[k] = v
	}
	d.breaks = nil
	for _, b := range d.run.Breaks {
		nb := b
		if d.run.Jitter > 0 {
			nb.At += (sim.RandomFloat("Dummy Break")*2 - 1) * d.run.Jitter
		}
		d.breaks = append(d.breaks, nb)
	}
	d.kind = ""
	d.reg = false
	d.pressAt = 0
	d.stuckFor = map[string]time.Duration{}
	d.simv.RawSetString("onBoss", lua.LTrue)
	d.simv.RawSetString("combat", lua.LTrue)
}

func (d *driver) spellFor(r *rogue.Rogue, name string) *core.Spell {
	switch name {
	case "Hemorrhage":
		return r.Hemorrhage
	case "Shank":
		return r.Shank
	case "Death Mark":
		return r.DeathMark
	case "Rupture":
		return r.Rupture
	case "Garrote":
		return r.Garrote
	case "Ghostly Strike":
		return r.GhostlyStrike
	case "Premeditation":
		return r.Premeditation
	case "Preparation":
		return r.Preparation
	case "Vanish":
		return r.Vanish
	case "Eviscerate":
		return r.DummyEviscerate()
	case "Slice and Dice":
		return r.SliceAndDice
	case "Expose Armor":
		return r.ExposeArmor
	case "Eureka!":
		return r.GetSpell(core.ActionID{SpellID: 1259812})
	}
	return nil
}

func (d *driver) itemSpell(r *rogue.Rogue, id int32) *core.Spell {
	for _, s := range r.Spellbook {
		if s.ActionID.ItemID == id {
			return s
		}
	}
	return nil
}

// "DEATH MARK" -> "Death Mark", "EUREKA!" -> "Eureka!"
func pretty(label string) string {
	words := strings.Fields(strings.ToLower(label))
	for i, w := range words {
		if w == "and" {
			continue
		}
		words[i] = strings.ToUpper(w[:1]) + w[1:]
	}
	return strings.Join(words, " ")
}

func (d *driver) note(t float64, format string, a ...any) {
	if d.iter == 1 && t <= float64(d.cfg.Timeline) {
		d.timeline = append(d.timeline, fmt.Sprintf("%6.2f ", t)+fmt.Sprintf(format, a...))
	}
}

func (d *driver) cast(sim *core.Simulation, r *rogue.Rogue, spell *core.Spell, target *core.Unit, name string, t float64) bool {
	cpBefore := r.ComboPoints(target)
	eBefore := r.CurrentEnergy()
	if !spell.Cast(sim, target) {
		return false
	}
	d.casts[name]++
	if name == "Death Mark" || name == "Rupture" || name == "Eviscerate" {
		c := d.finCp[name]
		c[min(5, cpBefore)]++
		d.finCp[name] = c
	}
	d.note(t, "%-20s cp %d->%d  energy %3.0f->%3.0f", name, cpBefore, r.ComboPoints(target), eBefore, r.CurrentEnergy())
	d.lua("SIM_CAST", lua.LString(name))
	return true
}

func (d *driver) breakNow(t float64) string {
	for _, b := range d.breaks {
		if t >= b.At && t < b.At+b.Len {
			return b.Kind
		}
	}
	return ""
}

func drive(sim *core.Simulation, r *rogue.Rogue) {
	d := drv
	now := sim.CurrentTime
	if !d.begun || now < d.last {
		d.newPull(sim, r)
	}
	d.last = now
	t := now.Seconds()
	targets := r.Env.Encounter.AllTargetUnits
	boss := targets[0]

	// breaks: walking out, or swapping to the add
	kind := d.breakNow(t)
	if kind != d.kind {
		prev := d.kind
		d.kind = kind
		if kind == "move" {
			r.AutoAttacks.CancelAutoSwing(sim)
		}
		if prev == "move" && !r.IsStealthed() {
			r.AutoAttacks.EnableAutoSwing(sim)
		}
		want := boss
		if kind == "add" && len(targets) > 1 {
			want = targets[1]
		}
		if r.CurrentTarget != want {
			r.CurrentTarget = want
			d.simv.RawSetString("onBoss", lua.LBool(want == boss))
			d.lua("SIM_EVENT", lua.LString("PLAYER_TARGET_CHANGED"))
		}
		d.note(t, "--- %s", map[string]string{"": "back on the boss", "move": "moving (no attacks)", "add": "on the add"}[kind])
	}
	target := r.CurrentTarget

	// what the game shows the aura
	d.simv.RawSetString("now", lua.LNumber(100+t))
	d.simv.RawSetString("energy", lua.LNumber(float64(int(r.CurrentEnergy()))))
	d.simv.RawSetString("cp", lua.LNumber(r.ComboPoints(target)))
	d.simv.RawSetString("stealth", lua.LBool(r.IsStealthed()))
	d.setBags()
	if !d.reg {
		d.reg = true
		d.lua("SIM_EVENT", lua.LString("PLAYER_REGEN_DISABLED"))
	}
	d.lua("SIM_EVENT", lua.LString("FRAME_UPDATE"))
	screen := strings.SplitN(d.lua("SIM_READ"), "|", 3)
	for len(screen) < 3 {
		screen = append(screen, "")
	}
	main, next, bursts := screen[0], screen[1], screen[2]

	defer func() { r.WaitUntil(sim, now+50*time.Millisecond) }()
	if kind == "move" || now < d.pressAt {
		return
	}

	// burst row first (as you'd hit them between globals)
	if bursts != "" {
		for _, b := range strings.Split(bursts, ",") {
			var spell *core.Spell
			if id, ok := burstItem[b]; ok {
				if d.bags[b] <= 0 {
					continue
				}
				spell = d.itemSpell(r, id)
			} else {
				spell = d.spellFor(r, castName[b])
			}
			if spell == nil {
				d.unknown["burst "+b]++
				continue
			}
			if spell.CanCast(sim, target) {
				if d.cast(sim, r, spell, target, castName[b], t) {
					if _, ok := burstItem[b]; ok {
						d.bags[b]--
						d.setBags()
					}
					d.lua("SIM_EVENT", lua.LString("FRAME_UPDATE"))
				}
			}
		}
	}

	if main == "" {
		if r.GCD.IsReady(sim) {
			d.idleNoPick += 0.05
		}
		return
	}
	name := pretty(main)
	spell := d.spellFor(r, name)
	if spell == nil {
		d.unknown[name]++
		return
	}
	if !r.GCD.IsReady(sim) && spell.DefaultCast.GCD > 0 {
		return
	}
	if spell.CanCast(sim, target) {
		if d.cast(sim, r, spell, target, name, t) {
			d.stuckFor = map[string]time.Duration{}
			if spell.DefaultCast.GCD > 0 {
				react := time.Duration(d.run.ReactionMs*(0.5+sim.RandomFloat("Dummy Reaction"))) * time.Millisecond
				d.pressAt = r.GCD.ReadyAt() + react
			}
		}
		return
	}
	// can't press what it shows: why?
	if !spell.IsReady(sim) {
		d.waitCD += 0.05
	} else if r.CurrentEnergy() < spell.DefaultCast.Cost {
		d.waitEnergy += 0.05
		return
	} else {
		d.waitOther += 0.05
	}
	if _, ok := d.stuckFor[name]; !ok {
		d.stuckFor[name] = now
		d.note(t, "button says %s but it can't be pressed (ready %v)", name, spell.IsReady(sim))
	}
	// stuck for half a second: do what Jay does, press the next icon
	if now-d.stuckFor[name] >= 500*time.Millisecond && next != "" {
		if ns := d.spellFor(r, next); ns != nil && ns.CanCast(sim, target) {
			if d.cast(sim, r, ns, target, next, t) {
				d.usedNext++
			}
		}
	}
}

func main() {
	sim.RegisterAll()
	rogue.DummyDriver = drive
	raw, err := io.ReadAll(os.Stdin)
	must(err)
	var cfg Config
	must(json.Unmarshal(raw, &cfg))
	brain, err := os.ReadFile("cmd/dummy/brain.lua")
	must(err)
	prelude, err := os.ReadFile("cmd/dummy/prelude.lua")
	must(err)
	aplJSON, err := os.ReadFile("ui/specs/rogue/dps/apls/default.apl.json")
	must(err)
	waAPL := `{"type":"TypeAPL","prepullActions":[{"action":{"castSpell":{"spellId":{"spellId":1787,"rank":4}}},"doAtValue":{"const":{"val":"-1s"}}}],"priorityList":[{"action":{"customRotation":{}}}]}`

	var consumes proto.ConsumesSpec
	must(protojson.Unmarshal(cfg.Consumes, &consumes))
	raidBuffs := &proto.RaidBuffs{MarkOfTheWild: true, PowerWordFortitude: true, ArcaneIntellect: true, BattleShout: 1,
		TrueshotAura: true, LeaderOfThePack: true, StrengthOfEarthTotem: 1, GraceOfAirTotem: 1, WindfuryTotem: cfg.Windfury}
	debuffs := &proto.Debuffs{SunderArmor: true, FaerieFire: true, CurseOfRecklessness: true, HuntersMark: true}
	indiv := &proto.IndividualBuffs{GreaterBlessingOfKings: true, GreaterBlessingOfMight: 1}

	out := map[string]any{}
	results := []map[string]any{}
	for i := range cfg.Runs {
		run := &cfg.Runs[i]
		eq := &proto.EquipmentSpec{}
		for _, it := range cfg.Gear {
			eq.Items = append(eq.Items, &proto.ItemSpec{Id: it.ID, Enchant: it.Enchant})
		}
		rot := string(aplJSON)
		if run.Driver == "wa" {
			rot = waAPL
		}
		player := &proto.Player{
			Name: "Rogue", Race: proto.Race(proto.Race_value[cfg.Race]), Class: proto.Class_ClassRogue,
			Equipment: eq, Consumables: &consumes, TalentsString: cfg.Talents, Buffs: indiv,
			Rotation: core.APLRotationFromJsonString(rot),
			Spec:     &proto.Player_Rogue{Rogue: &proto.Rogue{Options: &proto.Rogue_Options{ClassOptions: &proto.RogueOptions{}}}},
		}
		if len(cfg.Professions) > 0 {
			player.Profession1 = proto.Profession(proto.Profession_value[cfg.Professions[0]])
		}
		if len(cfg.Professions) > 1 {
			player.Profession2 = proto.Profession(proto.Profession_value[cfg.Professions[1]])
		}
		enc := core.MakeSingleTargetEncounter(10)
		enc.Duration = cfg.Duration
		if run.Adds {
			enc.Targets = append(enc.Targets, core.FreshDefaultTargetConfig())
		}
		req := &proto.RaidSimRequest{
			Raid:       core.SinglePlayerRaidProto(player, &proto.PartyBuffs{}, raidBuffs, debuffs),
			Encounter:  enc,
			SimOptions: &proto.SimOptions{Iterations: run.Iterations, RandomSeed: 1234},
		}
		var res *proto.RaidSimResult
		start := time.Now()
		if run.Driver == "wa" {
			L := lua.NewState()
			must(L.DoString(string(prelude)))
			must(L.DoString("BRAIN = " + string(brain)))
			drv = &driver{run: run, cfg: &cfg, L: L, simv: L.GetGlobal("SIMV").(*lua.LTable), casts: map[string]float64{},
				unknown: map[string]float64{}, finCp: map[string][6]float64{}, started: time.Now()}
			res = core.RunRaidSim(req)
			drv.fightTime += drv.last.Seconds()
			L.Close()
		} else {
			res = core.RunRaidSimConcurrent(req)
		}
		r := map[string]any{"name": run.Name, "driver": run.Driver, "seconds": time.Since(start).Seconds()}
		if res.Error != nil {
			r["error"] = res.Error.Message
			results = append(results, r)
			fmt.Fprintln(os.Stderr, run.Name, "error:", res.Error.Message)
			continue
		}
		r["dps"] = res.RaidMetrics.Dps.Avg
		r["stdev"] = res.RaidMetrics.Dps.Stdev
		r["avgDuration"] = res.AvgIterationDuration
		n := float64(run.Iterations)
		pm := res.RaidMetrics.Parties[0].Players[0]
		acts := []map[string]any{}
		for _, a := range pm.Actions {
			casts, dmg, misses, crits, hits := 0.0, 0.0, 0.0, 0.0, 0.0
			for _, tg := range a.Targets {
				casts += float64(tg.Casts)
				dmg += tg.Damage
				misses += float64(tg.Misses)
				crits += float64(tg.Crits)
				hits += float64(tg.Hits)
			}
			if casts == 0 && dmg == 0 {
				continue
			}
			acts = append(acts, map[string]any{"spell": a.Id.GetSpellId(), "item": a.Id.GetItemId(), "other": a.Id.GetOtherId().String(),
				"tag": a.Id.Tag, "casts": casts / n, "damage": dmg / n, "misses": misses / n, "crits": crits / n, "hits": hits / n})
		}
		sort.Slice(acts, func(i, j int) bool { return acts[i]["damage"].(float64) > acts[j]["damage"].(float64) })
		r["actions"] = acts
		tauras := []map[string]any{}
		for _, au := range res.EncounterMetrics.Targets[0].Auras {
			tauras = append(tauras, map[string]any{"spell": au.Id.GetSpellId(), "uptime": au.UptimeSecondsAvg})
		}
		r["bossAuras"] = tauras
		if run.Driver == "wa" {
			d := drv
			m := d.fightTime / 60
			cpm := map[string]float64{}
			for k, v := range d.casts {
				cpm[k] = v / m
			}
			r["castsPerMin"] = cpm
			r["fightMinutes"] = m
			r["secondsPerPull"] = map[string]float64{"waitingEnergy": d.waitEnergy / n, "buttonOnCooldownSpell": d.waitCD / n,
				"buttonUnpressableOther": d.waitOther / n, "noPickShown": d.idleNoPick / n}
			r["pressedNextIcon"] = d.usedNext / n
			r["unknownPicks"] = d.unknown
			r["finisherPoints"] = d.finCp
			r["timeline"] = d.timeline
		}
		fmt.Fprintf(os.Stderr, "%-40s %8.1f dps (%.0fs)\n", run.Name, res.RaidMetrics.Dps.Avg, time.Since(start).Seconds())
		results = append(results, r)
	}
	out["runs"] = results
	b, _ := json.MarshalIndent(out, "", " ")
	fmt.Println(string(b))
}

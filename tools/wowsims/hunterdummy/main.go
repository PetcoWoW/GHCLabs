// Virtual target dummy, hunter (Jay, Dec 28): a WoWSims Forever boss where the Hunter Next Button WeakAura calls
// every press. The aura's own Lua runs inside the sim through gopher-lua and sees only what the game shows it in
// combat (mana, its own casts, the cast bar, bag counts, the shot timer); the driver presses whatever it shows, like a
// player would, and the sim does the rest. The character is a WoWSims share link (e.g. a guide's), run next to that
// link's own rotation, so the gap is the rotation alone.
//
// Copied into a wowsims/forever checkout as cmd/hunterdummy (with zz_dummy.go as sim/hunter/zz_dummy.go) and run with
// --tags=with_db. Input JSON on stdin (never stored in GHCLabs); results JSON on stdout.
package main

import (
	"bytes"
	"compress/zlib"
	"encoding/base64"
	"encoding/json"
	"fmt"
	"io"
	"os"
	"sort"
	"strings"
	"sync"
	"time"

	lua "github.com/yuin/gopher-lua"
	"google.golang.org/protobuf/encoding/protojson"
	googleProto "google.golang.org/protobuf/proto"

	"github.com/wowsims/forever/sim"
	"github.com/wowsims/forever/sim/core"
	"github.com/wowsims/forever/sim/core/proto"
	"github.com/wowsims/forever/sim/hunter"
)

// A stretch of the fight: "move" = walking (only instants, Auto Shot waits), "add" = on a second target.
type Break struct {
	At   float64 `json:"at"`
	Len  float64 `json:"len"`
	Kind string  `json:"kind"`
	Name string  `json:"name"`
}

type Run struct {
	Name       string             `json:"name"`
	Driver     string             `json:"driver"` // "apl" (the link's own rotation) or "wa" (the WeakAura)
	Brain      string             `json:"brain"`
	Breaks     []Break            `json:"breaks"`
	Jitter     float64            `json:"jitter"`
	ReactionMs float64            `json:"reactionMs"`
	Iterations int32              `json:"iterations"`
	Workers    int                `json:"workers"`
	Adds       bool               `json:"adds"`
	Duration   float64            `json:"duration"`
	Encounter  string             `json:"encounter"`
	Config     map[string]float64 `json:"config"`
	Prepull    bool               `json:"prepull"` // keep the link's pre-pull Hunter's Mark and Sniper Shot (and tell the button)
	Log        float64            `json:"log"`     // apl runs: the first pull's casts up to this many seconds
}

type Input struct {
	Hash         string         `json:"hash"`         // the part after # in a WoWSims share link
	Race         string         `json:"race"`         // e.g. RaceNightElf
	RaidBuffsOff []string       `json:"raidBuffsOff"` // e.g. windfury_totem
	Bags         map[string]int `json:"bags"`         // button label -> count: FRENZY, MANA POT, DEMONIC RUNE, SAPPER
	Timeline     int            `json:"timeline"`
	Runs         []Run          `json:"runs"`
}

func must(err error) {
	if err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
}

func decode(hash string) *proto.IndividualSimSettings {
	h := strings.TrimSpace(hash)
	raw, err := base64.StdEncoding.DecodeString(h)
	if err != nil {
		if raw, err = base64.URLEncoding.DecodeString(h); err != nil {
			raw, err = base64.RawURLEncoding.DecodeString(h)
			must(err)
		}
	}
	zr, err := zlib.NewReader(bytes.NewReader(raw))
	must(err)
	data, err := io.ReadAll(zr)
	must(err)
	s := &proto.IndividualSimSettings{}
	must(googleProto.Unmarshal(data, s))
	return s
}

var spellLabels = map[string]string{}

func init() {
	for _, n := range []string{"Hunter's Mark", "Serpent Sting", "Arcane Shot", "Aimed Shot", "Sniper Shot", "Multi-Shot", "Rapid Fire", "Volley"} {
		spellLabels[strings.ToUpper(n)] = n
	}
}

// burst labels the button shows -> item ids, the name the game's cast event carries, and the bag name
var burstItem = map[string]int32{"FRENZY": 250943, "MANA POT": 13444, "DEMONIC RUNE": 12662, "DARK RUNE": 20520, "SAPPER": 10646}
var castName = map[string]string{"FRENZY": "Major Frenzy Potion", "MANA POT": "Restore Mana", "DEMONIC RUNE": "Demonic Rune",
	"DARK RUNE": "Dark Rune", "SAPPER": "Goblin Sapper Charge", "RAPID FIRE": "Rapid Fire"}
var bagName = map[string]string{"FRENZY": "Major Frenzy Potion", "MANA POT": "Major Mana Potion", "DEMONIC RUNE": "Demonic Rune",
	"DARK RUNE": "Dark Rune", "SAPPER": "Goblin Sapper Charge"}

type pending struct {
	name  string
	spell *core.Spell
	at    time.Duration
}

type driver struct {
	run   *Run
	in    *Input
	L     *lua.LState
	simv  *lua.LTable
	bags  map[string]int
	iter  int
	last  time.Duration
	begun bool

	breaks  []Break
	kind    string
	pressAt time.Duration
	stuck   map[string]time.Duration
	reg     bool
	lookAt  time.Duration
	screen  []string
	cast    *pending
	shotAt  time.Duration
	started time.Time

	fightTime                                     float64
	casts                                         map[string]float64
	waitMana, waitCD, waitMove, waitOther, idleNo float64
	usedNext                                      float64
	unknown                                       map[string]float64
	timeline                                      []string
	burstAt                                       map[string][]float64
}

var (
	drvMu                sync.Mutex
	drivers              = map[*hunter.Hunter]*driver{}
	curRun               *Run
	curIn                *Input
	brainSrc, preludeSrc string
)

func newDriver() *driver {
	L := lua.NewState()
	must(L.DoString(preludeSrc))
	must(L.DoString("BRAIN = " + brainSrc))
	for k, v := range curRun.Config {
		must(L.CallByParam(lua.P{Fn: L.GetGlobal("SIM_CONFIG"), NRet: 0, Protect: true}, lua.LString(k), lua.LNumber(v)))
	}
	return &driver{run: curRun, in: curIn, L: L, simv: L.GetGlobal("SIMV").(*lua.LTable), casts: map[string]float64{},
		unknown: map[string]float64{}, burstAt: map[string][]float64{}, started: time.Now()}
}

func (d *driver) lua(fn string, args ...lua.LValue) string {
	must(d.L.CallByParam(lua.P{Fn: d.L.GetGlobal(fn), NRet: 1, Protect: true}, args...))
	r := d.L.Get(-1)
	d.L.Pop(1)
	if s, ok := r.(lua.LString); ok {
		return string(s)
	}
	return ""
}

func (d *driver) look() {
	d.screen = strings.SplitN(d.lua("SIM_READ"), "|", 3)
	for len(d.screen) < 3 {
		d.screen = append(d.screen, "")
	}
}

func (d *driver) setBags() {
	t := d.L.NewTable()
	for label, n := range d.bags {
		t.RawSetString(bagName[label], lua.LNumber(n))
		t.RawSetInt(int(burstItem[label]), lua.LNumber(n))
	}
	d.simv.RawSetString("bags", t)
}

func (d *driver) note(t float64, format string, a ...any) {
	if d.iter == 1 && t <= float64(d.in.Timeline) {
		d.timeline = append(d.timeline, fmt.Sprintf("%6.2f ", t)+fmt.Sprintf(format, a...))
	}
}

func (d *driver) newPull(sim *core.Simulation) {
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
	for k, v := range d.in.Bags {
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
	d.kind, d.reg, d.lookAt, d.pressAt, d.cast, d.shotAt = "", false, -time.Hour, 0, nil, -1
	d.stuck = map[string]time.Duration{}
	name := d.run.Encounter
	if name == "" {
		name = "Training Boss"
	}
	d.simv.RawSetString("onBoss", lua.LTrue)
	d.simv.RawSetString("unit", lua.LString("boss1"))
	d.simv.RawSetString("tname", lua.LString(name))
	d.simv.RawSetString("bossName", lua.LString(name))
	d.simv.RawSetString("casting", lua.LNil)
}

func (d *driver) itemSpell(h *hunter.Hunter, id int32) *core.Spell {
	var any *core.Spell
	for _, s := range h.Spellbook {
		if s.ActionID.ItemID == id {
			if s.ActionID.Tag == 0 {
				return s
			}
			if any == nil {
				any = s
			}
		}
	}
	return any
}

func (d *driver) breakNow(t float64) (string, string) {
	for _, b := range d.breaks {
		if t >= b.At && t < b.At+b.Len {
			return b.Kind, b.Name
		}
	}
	return "", ""
}

// Press a spell. Instants tell the button at once; casts tell it when the cast lands (UNIT_SPELLCAST_SUCCEEDED).
func (d *driver) press(sim *core.Simulation, h *hunter.Hunter, spell *core.Spell, target *core.Unit, name string, t float64) bool {
	m0 := h.CurrentMana()
	if !spell.Cast(sim, target) {
		return false
	}
	d.casts[name]++
	switch name {
	case "Rapid Fire", "Major Frenzy Potion", "Restore Mana", "Demonic Rune", "Dark Rune", "Goblin Sapper Charge", "Elune's Light":
		d.burstAt[name] = append(d.burstAt[name], t)
	}
	if strings.HasPrefix(name, "Trinket") {
		d.burstAt[name] = append(d.burstAt[name], t)
	}
	if h.Hardcast.Expires > sim.CurrentTime {
		d.cast = &pending{name: name, spell: spell, at: h.Hardcast.Expires}
		d.simv.RawSetString("casting", lua.LString(name))
		d.note(t, "%-20s cast starts (%.1fs)  mana %4.0f", name, (h.Hardcast.Expires - sim.CurrentTime).Seconds(), m0)
	} else {
		d.note(t, "%-20s mana %4.0f->%4.0f", name, m0, h.CurrentMana())
		d.lua("SIM_CAST", lua.LString(name))
	}
	return true
}

func drive(sim *core.Simulation, h *hunter.Hunter) {
	drvMu.Lock()
	d := drivers[h]
	if d == nil {
		d = newDriver()
		drivers[h] = d
	}
	drvMu.Unlock()
	now := sim.CurrentTime
	if !d.begun || now < d.last {
		d.newPull(sim)
	}
	d.last = now
	t := now.Seconds()
	targets := h.Env.Encounter.AllTargetUnits
	boss := targets[0]
	d.simv.RawSetString("now", lua.LNumber(100+t))
	d.simv.RawSetString("mana", lua.LNumber(float64(int(h.CurrentMana()))))
	d.simv.RawSetString("manaMax", lua.LNumber(float64(int(h.MaxMana()))))
	d.simv.RawSetString("moving", lua.LBool(h.Moving))

	if !d.reg {
		d.reg = true
		d.simv.RawSetString("ias", lua.LNumber(h.DummyImprovedArcaneShot()))
		tr := d.L.NewTable()
		for k, slot := range []int{12, 13} {
			if id := h.Equipment[slot].ID; id != 0 && d.itemSpell(h, id) != nil {
				tr.RawSetInt(13+k, lua.LNumber(id))
			}
		}
		d.simv.RawSetString("trinkets", tr)
		d.setBags()
		// what was pressed before the pull (the link's pre-pull): the button saw those casts out of combat
		if d.run.Prepull {
			d.simv.RawSetString("combat", lua.LFalse)
			d.simv.RawSetString("now", lua.LNumber(100+t-22))
			d.lua("SIM_CAST", lua.LString("Hunter's Mark"))
			if sn := h.DummySpell("Sniper Shot"); sn != nil && !sn.CD.IsReady(sim) {
				d.simv.RawSetString("now", lua.LNumber(100+t))
				d.lua("SIM_CAST", lua.LString("Sniper Shot"))
			}
			d.simv.RawSetString("now", lua.LNumber(100+t))
		}
		d.simv.RawSetString("combat", lua.LTrue)
		d.lua("SIM_EVENT", lua.LString("PLAYER_REGEN_DISABLED"))
		if d.run.Encounter != "" {
			d.lua("SIM_EVENT", lua.LString("ENCOUNTER_START"), lua.LNumber(1), lua.LString(d.run.Encounter))
		}
	}

	// a cast that finished (or was stopped) since the last look
	if d.cast != nil && now >= d.cast.at {
		landed := d.cast.spell.CD.Timer == nil || !d.cast.spell.CD.IsReady(sim)
		if landed && h.Hardcast.Expires <= now {
			d.lua("SIM_CAST", lua.LString(d.cast.name))
			d.note(t, "%-20s lands", d.cast.name)
		}
		if h.Hardcast.Expires <= now {
			d.cast = nil
			d.simv.RawSetString("casting", lua.LNil)
		} else {
			d.cast.at = h.Hardcast.Expires // pushed back
		}
	}
	// Auto Shot: the game's PLAYER_SWING as each shot leaves the bow, with the time until the next one
	if prev := h.AutoAttacks.PreviousRangedAttack(); prev > 0 && prev != d.shotAt {
		d.shotAt = prev
		spd := (h.AutoAttacks.NextRangedAttackAt() - prev).Seconds()
		if spd > 0.5 && spd < 6 {
			d.simv.RawSetString("rspeed", lua.LNumber(spd))
			d.lua("SIM_EVENT", lua.LString("PLAYER_SWING"), lua.LNumber(spd), lua.LNumber(1))
		}
	}

	// breaks: walking, or swapping to the add
	kind, bname := d.breakNow(t)
	if kind != d.kind {
		prev := d.kind
		d.kind = kind
		if kind == "move" {
			for _, b := range d.breaks {
				if t >= b.At && t < b.At+b.Len {
					h.MoveDurationByHand(time.Duration((b.At+b.Len-t)*float64(time.Second)), sim)
				}
			}
		}
		want := boss
		if kind == "add" && len(targets) > 1 {
			want = targets[1]
		}
		if h.CurrentTarget != want {
			h.CurrentTarget = want
			unit, tn := "boss1", d.run.Encounter
			if tn == "" {
				tn = "Training Boss"
			}
			if want != boss {
				unit, tn = "add", bname
				if tn == "" {
					tn = "Add"
				}
			}
			d.simv.RawSetString("onBoss", lua.LBool(want == boss))
			d.simv.RawSetString("unit", lua.LString(unit))
			d.simv.RawSetString("tname", lua.LString(tn))
			d.lua("SIM_EVENT", lua.LString("PLAYER_TARGET_CHANGED"))
		}
		d.note(t, "--- %s (was %q)", map[string]string{"": "back on the boss", "move": "moving", "add": "on the add"}[kind], prev)
	}
	target := h.CurrentTarget

	if now-d.lookAt >= 100*time.Millisecond || d.screen == nil {
		d.lookAt = now
		d.lua("SIM_EVENT", lua.LString("FRAME_UPDATE"))
		d.look()
	}
	main, next, bursts := d.screen[0], d.screen[1], d.screen[2]

	defer func() { h.WaitUntil(sim, now+50*time.Millisecond) }()
	if now < d.pressAt || h.Hardcast.Expires > now {
		return
	}

	// burst row first (off the global cooldown, between shots)
	if bursts != "" {
		for _, b := range strings.Split(bursts, ",") {
			var spell *core.Spell
			cn := castName[b]
			if id, ok := burstItem[b]; ok {
				if d.bags[b] <= 0 {
					continue
				}
				spell = d.itemSpell(h, id)
			} else if b == "TRINKET 1" || b == "TRINKET 2" {
				id := h.Equipment[11+int(b[len(b)-1]-'0')].ID
				spell, cn = d.itemSpell(h, id), fmt.Sprintf("Trinket %d", id)
			} else if b == "ELUNE'S LIGHT" || b == "BLOOD FURY" || b == "BERSERKING" {
				ids := map[string]int32{"ELUNE'S LIGHT": 1259799, "BLOOD FURY": 20572, "BERSERKING": 26296}
				for _, sp := range h.Spellbook {
					if sp.ActionID.SpellID == ids[b] && sp.ActionID.Tag == 0 {
						spell = sp
					}
				}
				cn = map[string]string{"ELUNE'S LIGHT": "Elune's Light", "BLOOD FURY": "Blood Fury", "BERSERKING": "Berserking"}[b]
			} else if n, ok := castName[b]; ok {
				spell = h.DummySpell(n)
			}
			if spell == nil {
				d.unknown["burst "+b]++
				continue
			}
			if spell.CanCast(sim, target) && d.press(sim, h, spell, target, cn, t) {
				if _, ok := burstItem[b]; ok {
					d.bags[b]--
					d.setBags()
				}
				d.look()
				return
			}
		}
	}

	if main == "" {
		if h.GCD.IsReady(sim) {
			d.idleNo += 0.05
		}
		return
	}
	name, ok := spellLabels[main]
	if !ok {
		d.unknown[main]++
		return
	}
	spell := h.DummySpell(name)
	if spell == nil {
		d.unknown[name]++
		return
	}
	if !h.GCD.IsReady(sim) && spell.DefaultCast.GCD > 0 {
		return
	}
	react := func() {
		r := time.Duration(d.run.ReactionMs*(0.5+sim.RandomFloat("Dummy Reaction"))) * time.Millisecond
		at := h.GCD.ReadyAt()
		if h.Hardcast.Expires > at {
			at = h.Hardcast.Expires
		}
		d.pressAt = at + r
	}
	if spell.CanCast(sim, target) {
		if d.press(sim, h, spell, target, name, t) {
			d.look()
			d.stuck = map[string]time.Duration{}
			react()
		}
		return
	}
	// can't press what it shows: why?
	switch {
	case !spell.IsReady(sim):
		d.waitCD += 0.05
	case h.Moving && spell.DefaultCast.CastTime > 0:
		d.waitMove += 0.05
	case h.CurrentMana() < spell.DefaultCast.Cost:
		d.waitMana += 0.05
	default:
		d.waitOther += 0.05
	}
	if _, ok := d.stuck[name]; !ok {
		d.stuck[name] = now
		d.note(t, "button says %s but it can't be pressed (ready %v, moving %v)", name, spell.IsReady(sim), h.Moving)
	}
	// stuck for half a second: press the next icon, as Jay does
	if now-d.stuck[name] >= 500*time.Millisecond && next != "" {
		if nn, ok := spellLabels[strings.ToUpper(next)]; ok {
			next = nn
		}
		if ns := h.DummySpell(next); ns != nil && ns.CanCast(sim, target) {
			if d.press(sim, h, ns, target, next, t) {
				d.usedNext++
				d.look()
				react()
			}
		}
	}
}

func main() {
	sim.RegisterAll()
	hunter.DummyDriver = drive
	raw, err := io.ReadAll(os.Stdin)
	must(err)
	var in Input
	must(json.Unmarshal(raw, &in))
	prelude, err := os.ReadFile("cmd/hunterdummy/prelude.lua")
	must(err)
	preludeSrc = string(prelude)

	base := decode(in.Hash)
	if in.Race != "" {
		base.Player.Race = proto.Race(proto.Race_value[in.Race])
	}
	if len(in.RaidBuffsOff) > 0 && base.RaidBuffs != nil {
		jb, _ := protojson.MarshalOptions{UseProtoNames: true}.Marshal(base.RaidBuffs)
		m := map[string]any{}
		_ = json.Unmarshal(jb, &m)
		for _, k := range in.RaidBuffsOff {
			delete(m, k)
		}
		jb, _ = json.Marshal(m)
		rb := &proto.RaidBuffs{}
		must(protojson.Unmarshal(jb, rb))
		base.RaidBuffs = rb
	}

	results := []map[string]any{}
	for i := range in.Runs {
		run := &in.Runs[i]
		s := googleProto.Clone(base).(*proto.IndividualSimSettings)
		p := s.Player
		if run.Driver == "wa" {
			// the link's rotation with the priority list handed to the button; pre-pull kept only if asked
			rot := googleProto.Clone(p.Rotation).(*proto.APLRotation)
			rot.PriorityList = []*proto.APLListItem{{Action: &proto.APLAction{Action: &proto.APLAction_CustomRotation{CustomRotation: &proto.APLActionCustomRotation{}}}}}
			if !run.Prepull {
				kept := []*proto.APLPrepullAction{}
				for _, a := range rot.PrepullActions {
					jb, _ := protojson.Marshal(a)
					js := string(jb)
					if strings.Contains(js, "14325") || strings.Contains(js, "1310786") || strings.Contains(js, "Sniper") || strings.Contains(js, "Mark") {
						continue
					}
					kept = append(kept, a)
				}
				rot.PrepullActions = kept
			}
			p.Rotation = rot
		}
		enc := s.Encounter
		if run.Duration > 0 {
			enc.Duration = run.Duration
			enc.DurationVariation = 0
		}
		if run.Adds && len(enc.Targets) < 2 {
			enc.Targets = append(enc.Targets, core.FreshDefaultTargetConfig())
		}
		iters := run.Iterations
		if iters <= 0 {
			iters = 1000
		}
		req := &proto.RaidSimRequest{
			Raid:       core.SinglePlayerRaidProto(p, s.PartyBuffs, s.RaidBuffs, s.Debuffs),
			Encounter:  enc,
			SimOptions: &proto.SimOptions{Iterations: iters, RandomSeed: 1234},
		}
		start := time.Now()
		var parts []*proto.RaidSimResult
		if run.Driver == "wa" {
			bn := run.Brain
			if bn == "" {
				bn = "H1"
			}
			b, err := os.ReadFile("cmd/hunterdummy/brains/" + bn + ".lua")
			must(err)
			brainSrc = string(b)
			curRun, curIn = run, &in
			drivers = map[*hunter.Hunter]*driver{}
			w := max(1, run.Workers)
			per := iters / int32(w)
			iters = per * int32(w)
			parts = make([]*proto.RaidSimResult, w)
			var wg sync.WaitGroup
			for k := 0; k < w; k++ {
				wg.Add(1)
				go func(k int) {
					defer wg.Done()
					rq := googleProto.Clone(req).(*proto.RaidSimRequest)
					rq.SimOptions.Iterations = per
					rq.SimOptions.RandomSeed = int64(1234 + 7919*k)
					parts[k] = core.RunRaidSim(rq)
				}(k)
			}
			wg.Wait()
		} else {
			parts = []*proto.RaidSimResult{core.RunRaidSimConcurrent(req)}
		}
		r := map[string]any{"name": run.Name, "driver": run.Driver, "brain": run.Brain, "seconds": time.Since(start).Seconds()}
		if run.Log > 0 && run.Driver != "wa" {
			rq := googleProto.Clone(req).(*proto.RaidSimRequest)
			rq.SimOptions.Iterations = 1
			rq.SimOptions.Debug = true
			lr := core.RunRaidSim(rq)
			lines := []string{}
			for _, ln := range strings.Split(lr.Logs, "\n") {
				if !(strings.Contains(ln, "Casting ") || strings.Contains(ln, "Completed cast")) || strings.Contains(ln, "Target") {
					continue
				}
				var ts float64
				if _, err := fmt.Sscanf(strings.TrimLeft(ln, "[ "), "%f", &ts); err == nil && ts > run.Log {
					break
				}
				lines = append(lines, ln)
			}
			r["castLog"] = lines
		}
		failed := false
		for _, pr := range parts {
			if pr.Error != nil {
				r["error"] = pr.Error.Message
				failed = true
			}
		}
		if failed {
			fmt.Fprintln(os.Stderr, run.Name, "error:", r["error"])
			results = append(results, r)
			continue
		}
		dps, dur := 0.0, 0.0
		for _, pr := range parts {
			dps += pr.RaidMetrics.Dps.Avg / float64(len(parts))
			dur += pr.AvgIterationDuration / float64(len(parts))
		}
		r["dps"], r["avgDuration"], r["stdev"] = dps, dur, parts[0].RaidMetrics.Dps.Stdev
		n := float64(iters)
		type acc struct{ casts, dmg float64 }
		by := map[string]*acc{}
		info := map[string]map[string]any{}
		for _, pr := range parts {
			for _, a := range pr.RaidMetrics.Parties[0].Players[0].Actions {
				key := fmt.Sprintf("%d/%d/%s/%d", a.Id.GetSpellId(), a.Id.GetItemId(), a.Id.GetOtherId().String(), a.Id.Tag)
				if by[key] == nil {
					by[key] = &acc{}
					info[key] = map[string]any{"spell": a.Id.GetSpellId(), "item": a.Id.GetItemId(), "other": a.Id.GetOtherId().String(), "tag": a.Id.Tag}
				}
				for _, tg := range a.Targets {
					by[key].casts += float64(tg.Casts)
					by[key].dmg += tg.Damage
				}
			}
		}
		acts := []map[string]any{}
		for k, a := range by {
			if a.casts == 0 && a.dmg == 0 {
				continue
			}
			m := info[k]
			m["casts"], m["damage"], m["perMin"] = a.casts/n, a.dmg/n, a.casts/n/(dur/60)
			acts = append(acts, m)
		}
		sort.Slice(acts, func(i, j int) bool { return acts[i]["damage"].(float64) > acts[j]["damage"].(float64) })
		r["actions"] = acts
		if run.Driver == "wa" {
			tot := &driver{casts: map[string]float64{}, unknown: map[string]float64{}, burstAt: map[string][]float64{}}
			for _, x := range drivers {
				x.fightTime += x.last.Seconds()
				tot.fightTime += x.fightTime
				for k, v := range x.casts {
					tot.casts[k] += v
				}
				for k, v := range x.unknown {
					tot.unknown[k] += v
				}
				for k, v := range x.burstAt {
					tot.burstAt[k] = append(tot.burstAt[k], v...)
				}
				tot.waitMana += x.waitMana
				tot.waitCD += x.waitCD
				tot.waitMove += x.waitMove
				tot.waitOther += x.waitOther
				tot.idleNo += x.idleNo
				tot.usedNext += x.usedNext
				if len(x.timeline) > len(tot.timeline) {
					tot.timeline = x.timeline
				}
				x.L.Close()
			}
			m := tot.fightTime / 60
			cpm := map[string]float64{}
			for k, v := range tot.casts {
				cpm[k] = v / m
			}
			r["castsPerMin"] = cpm
			r["secondsPerPull"] = map[string]float64{"buttonShowsCooldownSpell": tot.waitCD / n, "castTimeWhileMoving": tot.waitMove / n,
				"noMana": tot.waitMana / n, "unpressableOther": tot.waitOther / n, "nothingShownGcdReady": tot.idleNo / n}
			r["pressedNextIcon"] = tot.usedNext / n
			r["unknownPicks"] = tot.unknown
			r["timeline"] = tot.timeline
			hist := map[string]map[int]float64{}
			for k, v := range tot.burstAt {
				hist[k] = map[int]float64{}
				for _, x := range v {
					hist[k][int(x/15)*15] += 1 / n
				}
			}
			r["burstBy15s"] = hist
		}
		fmt.Fprintf(os.Stderr, "%-44s %8.1f dps (%.0fs)\n", run.Name, dps, time.Since(start).Seconds())
		results = append(results, r)
	}
	b, _ := json.MarshalIndent(map[string]any{"runs": results}, "", " ")
	fmt.Println(string(b))
}

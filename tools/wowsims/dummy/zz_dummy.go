// Virtual target dummy (Jay, Dec 28): copied into a wowsims/forever checkout as sim/rogue/zz_dummy.go so a driver
// outside the sim (tools/wowsims/dummy/main.go) can pick the rogue's presses through the rotation's Custom Rotation step.
package rogue

import "github.com/wowsims/forever/sim/core"

var DummyDriver func(sim *core.Simulation, r *Rogue)

func (rogue *Rogue) ExecuteCustomRotation(sim *core.Simulation) {
	if DummyDriver != nil {
		DummyDriver(sim, rogue)
	}
}

// Every Eviscerate rank the character has (trainer and book).
func (rogue *Rogue) DummyEviscerates() []*core.Spell {
	var out []*core.Spell
	for _, s := range rogue.Spellbook {
		if (eviscerateBookRank != nil && s.ActionID.SpellID == eviscerateBookRank.ID) || s.ActionID.SpellID == eviscerateTrainerRank.ID {
			out = append(out, s)
		}
	}
	return out
}

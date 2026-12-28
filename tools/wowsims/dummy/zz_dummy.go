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

// The Eviscerate rank the character has: the book rank if learned, else the trainer's.
func (rogue *Rogue) DummyEviscerate() *core.Spell {
	if eviscerateBookRank != nil {
		if s := rogue.GetSpell(core.ActionID{SpellID: eviscerateBookRank.ID}); s != nil {
			return s
		}
	}
	return rogue.GetSpell(core.ActionID{SpellID: eviscerateTrainerRank.ID})
}

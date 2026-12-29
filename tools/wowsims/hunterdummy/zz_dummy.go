// Virtual target dummy, hunter (Jay, Dec 28): copied into a wowsims/forever checkout as sim/hunter/zz_dummy.go so a
// driver outside the sim (tools/wowsims/hunterdummy/main.go) can pick the hunter's presses through the rotation's
// Custom Rotation step.
package hunter

import (
	"github.com/wowsims/forever/sim/core"
	"github.com/wowsims/forever/sim/core/spelldata"
)

var DummyDriver func(sim *core.Simulation, h *Hunter)

func (hunter *Hunter) ExecuteCustomRotation(sim *core.Simulation) {
	if DummyDriver != nil {
		DummyDriver(sim, hunter)
	}
}

// The spell a button label names, at the highest rank the hunter has registered (nil if it has none).
func (hunter *Hunter) DummySpell(name string) *core.Spell {
	ladders := map[string]spelldata.Ladder{
		"Hunter's Mark": spellData.HuntersMark, "Serpent Sting": spellData.SerpentSting, "Arcane Shot": spellData.ArcaneShot,
		"Aimed Shot": spellData.AimedShot, "Sniper Shot": spellData.SniperShot, "Multi-Shot": spellData.MultiShot,
		"Rapid Fire": spellData.RapidFire, "Volley": spellData.Volley,
	}
	l, ok := ladders[name]
	if !ok {
		return nil
	}
	var best *core.Spell
	bestRank := int32(-1)
	l.Each(func(rank int32, s *spelldata.Spell) {
		for _, sp := range hunter.Spellbook {
			if sp.ActionID.SpellID == s.ID && sp.ActionID.Tag == 0 && rank > bestRank {
				best, bestRank = sp, rank
			}
		}
	})
	return best
}

// Improved Arcane Shot's rank (the button reads it from the talent tree to time Arcane Shot's cooldown).
func (hunter *Hunter) DummyImprovedArcaneShot() int32 {
	return hunter.Talents.ImprovedArcaneShot
}

extends RefCounted
## Held-B spark identity. Each fighter's charge is a different shape, so the
## burst is not the shared gold spark. Real `charge_heavy` FX frames replace this
## once that strip is in the fighter pack.

const SHAPES := [
	"meatball", "cleaver", "plate", "bolt", "shard", "wave", "glyph", "mist",
	"coin", "petal", "gear", "ink", "static", "bass", "mask", "tide",
	"void", "iron", "byte", "note", "flame", "slash", "cube", "drip",
]

const PROFILES := {
	"sauce_boss": "meatball",
	"byte_brawler": "byte",
	"iron_bastion": "iron",
	"nocturne": "void",
	"silent_verse": "note",
	"tidal_captain": "tide",
	"commodious_spells": "glyph",
	"mudjaw": "drip",
	"chrome_fang": "slash",
	"ampstorm": "bolt",
	"gold_jackal": "coin",
	"redline": "flame",
	"pink_noir": "petal",
	"candy_crash": "cube",
	"bass_knuckle": "bass",
	"iron_empress": "gear",
	"razor_veil": "shard",
	"bass_riot": "note",
	"algorithm": "static",
	"inkwraith": "ink",
	"ill_mask": "mask",
	"ill_mask_fire": "flame",
	"slipnote": "mist",
	"memo_the_stick": "static",
	"agent_404": "glyph",
}

static func shape_for(fid: String) -> String:
	if PROFILES.has(fid):
		return String(PROFILES[fid])
	if fid == "":
		return "bolt"
	return String(SHAPES[absi(fid.hash()) % SHAPES.size()])

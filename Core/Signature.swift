// What words can do: the 27 powers (`Signature`), which power a word has from its meaning, the named combinations of two
// powers (`Synergy`), curios (`Relic`), and the names and stats of erasure kinds and factions.

import Foundation

/// What a word does because of what it means. Every word's power comes from the word list, where it was worked out
/// from the word's meaning (what kind of thing a noun is, what a verb does, what an adjective describes).
/// A noun with a power is a stone that has it; a verb or adjective with a power lends it to the stone it is dropped on.
enum Signature: String, CaseIterable {
    case burn, poison, slow, toll, pierce, blast, chain, push, haste, far, volley, reap, rage, leech
    case armour, thorns, regen, lure, healer, feed, inspire, light, weaken, tool, wealth, grow, curse

    /// The power's name.
    var short: String {
        switch self {
        case .burn: return "Burn"; case .poison: return "Poison"; case .slow: return "Slow"; case .toll: return "Stun"
        case .pierce: return "Pierce"; case .blast: return "Blast"; case .chain: return "Chain"; case .push: return "Push"
        case .haste: return "Quick"; case .far: return "Far"; case .volley: return "Volley"; case .reap: return "Reap"
        case .rage: return "Rage"; case .leech: return "Leech"; case .armour: return "Armour"; case .thorns: return "Thorns"
        case .regen: return "Regrow"; case .lure: return "Lure"; case .healer: return "Heal"; case .feed: return "Feed"
        case .inspire: return "Inspire"; case .light: return "Light"; case .weaken: return "Dread"; case .tool: return "Gather"
        case .wealth: return "Wealth"; case .grow: return "Grow"; case .curse: return "Curse"
        }
    }
    /// What it does, as the rest of a sentence about the stone.
    var text: String {
        switch self {
        case .burn: return "hits set erasures alight for 3 beats"
        case .poison: return "hits poison: lasting damage for 8 beats"
        case .slow: return "hits slow erasures to half pace"
        case .toll: return "stuns every erasure in range now and then"
        case .pierce: return "each strike hits a second erasure too"
        case .blast: return "hits burst onto erasures beside the target"
        case .chain: return "hits arc on to two more erasures nearby"
        case .push: return "hits knock erasures back a step"
        case .haste: return "strikes twice as often"
        case .far: return "+2 range"
        case .volley: return "strikes up to three at once, each lighter"
        case .reap: return "double damage to erasures under half health"
        case .rage: return "hits harder the more it is hurt, up to double"
        case .leech: return "heals itself by a third of what it deals"
        case .armour: return "takes a third less damage"
        case .thorns: return "hurts whatever strikes it"
        case .regen: return "mends itself through the night"
        case .lure: return "draws attacks away from other landmarks"
        case .healer: return "heals every landmark in its range"
        case .feed: return "landmarks in its range mend much more at dawn"
        case .inspire: return "landmarks beside it hit a quarter harder"
        case .light: return "+1 range to landmarks near it"
        case .weaken: return "erasures in its range strike a third weaker"
        case .tool: return "also gathers timber, ink and shells"
        case .wealth: return "every third erasure it breaks pays a resource"
        case .grow: return "gains power every dawn"
        case .curse: return "a crude word: hits curse erasures to take a quarter more damage, but it is frail, takes one modifier and never mends"
        }
    }
    /// An example the guide shows: a stone word and a modifier with this power.
    var examples: String {
        switch self {
        case .burn: return "FIRE · HOT"; case .poison: return "SNAKE · ROTTEN"; case .slow: return "ICE · FREEZE"; case .toll: return "BELL · LOUD"
        case .pierce: return "SWORD · SHARP"; case .blast: return "BOMB · EXPLODE"; case .chain: return "EEL · CONNECT"; case .push: return "WAVE · THROW"
        case .haste: return "HORSE · QUICK"; case .far: return "GULL · TALL"; case .volley: return "ARMY · MANY"; case .reap: return "WOLF · DEADLY"
        case .rage: return "BULL · ANGRY"; case .leech: return "THIEF · HUNGRY"; case .armour: return "WALL · HARD"; case .thorns: return "ROSE · PRICKLY"
        case .regen: return "OAK · FRESH"; case .lure: return "DOLL · TEMPT"; case .healer: return "DOCTOR · HEAL"; case .feed: return "BREAD · SWEET"
        case .inspire: return "KING · BRAVE"; case .light: return "LAMP · BRIGHT"; case .weaken: return "GHOST · DARK"; case .tool: return "MINER · GATHER"
        case .wealth: return "GOLD · RICH"; case .grow: return "SEED · YOUNG"; case .curse: return "CRAP"
        }
    }
    var colour: UInt32 {
        switch self {
        case .burn: return 0xe8743a; case .poison: return 0x8fbf3f; case .slow: return 0x8fd3e8; case .toll: return 0xc79ae0
        case .pierce: return 0xe9e2c8; case .blast: return 0xf2a23a; case .chain: return 0xf4e06a; case .push: return 0x6fb0d8
        case .haste: return 0xf09ab0; case .far: return 0xb8c8f0; case .volley: return 0xd8b890; case .reap: return 0xd05a5a
        case .rage: return 0xe04a3a; case .leech: return 0xb05a8a; case .armour: return 0xaab4c0; case .thorns: return 0x9a7a4a
        case .regen: return 0x6fbf7a; case .lure: return 0xf0b8d8; case .healer: return 0x7fd08a; case .feed: return 0xe8c878
        case .inspire: return 0xf4d56a; case .light: return 0xfff0a0; case .weaken: return 0x8a7ab0; case .tool: return 0xb98a52
        case .wealth: return 0xf0c040; case .grow: return 0xa8d860; case .curse: return 0x9a4ad0
        }
    }
    /// Powers that ride on a stone's own hits, so a stone with no attack cannot use them.
    var needsAttack: Bool {
        switch self {
        case .burn, .poison, .slow, .pierce, .blast, .chain, .push, .haste, .far, .volley, .reap, .rage, .leech, .wealth: return true
        default: return false
        }
    }
}

/// Word -> power, filled from the word list when it is read.
var lexPowers: [String: Signature] = [:]
func powerOf(_ w: String) -> Signature? { return lexPowers[w] }

/// Two powers on one stone that do more together than apart. Found by trying: a stone's own power and the modifiers
/// dropped on it. Each has a name, a rule of its own and its own trim on the stone.
enum Synergy: String, CaseIterable {
    case blight, inferno, miasma, shockwave, plague, icicle, steam, deepFreeze, conductor, storm, frenzy, executioner
    case bastion, briar, wellspring, hearth, lighthouse, evergreen, bounty, warcry, knell, harvestMoon

    var pair: (Signature, Signature) {
        switch self {
        case .blight: return (.burn, .poison); case .inferno: return (.burn, .blast); case .miasma: return (.poison, .blast)
        case .shockwave: return (.push, .blast); case .plague: return (.poison, .volley); case .icicle: return (.slow, .pierce)
        case .steam: return (.burn, .slow); case .deepFreeze: return (.slow, .toll); case .conductor: return (.chain, .push)
        case .storm: return (.chain, .volley); case .frenzy: return (.haste, .leech); case .executioner: return (.rage, .reap)
        case .bastion: return (.armour, .thorns); case .briar: return (.lure, .thorns); case .wellspring: return (.healer, .regen)
        case .hearth: return (.healer, .feed); case .lighthouse: return (.light, .far); case .evergreen: return (.grow, .regen)
        case .bounty: return (.tool, .wealth); case .warcry: return (.inspire, .rage); case .knell: return (.toll, .weaken)
        case .harvestMoon: return (.light, .tool)
        }
    }
    var name: String {
        switch self {
        case .blight: return "Blight"; case .inferno: return "Inferno"; case .miasma: return "Miasma"; case .shockwave: return "Shockwave"
        case .plague: return "Plague"; case .icicle: return "Icicle"; case .steam: return "Steam"; case .deepFreeze: return "Deep Freeze"
        case .conductor: return "Riptide"; case .storm: return "Storm"; case .frenzy: return "Frenzy"; case .executioner: return "Executioner"
        case .bastion: return "Bastion"; case .briar: return "Briar Trap"; case .wellspring: return "Wellspring"; case .hearth: return "Hearth"
        case .lighthouse: return "Lighthouse"; case .evergreen: return "Evergreen"; case .bounty: return "Bounty"; case .warcry: return "War Cry"
        case .knell: return "Knell"; case .harvestMoon: return "Harvest Moon"
        }
    }
    var text: String {
        switch self {
        case .blight: return "when a burning or poisoned erasure breaks, it passes both on to those beside it"
        case .inferno: return "the burst sets alight everything it touches"
        case .miasma: return "the burst poisons everything it touches"
        case .shockwave: return "the burst knocks back everything it touches"
        case .plague: return "its poison lasts twice as long"
        case .icicle: return "half as much damage again to slowed erasures"
        case .steam: return "each hit also stuns for a beat"
        case .deepFreeze: return "its stuns last twice as long"
        case .conductor: return "hits arc on to four erasures, not two"
        case .storm: return "hits arc on to four erasures, not two"
        case .frenzy: return "heals itself twice as much from its hits"
        case .executioner: return "reaps anything under three quarters health"
        case .bastion: return "its thorns hurt twice as much"
        case .briar: return "its thorns hurt twice as much"
        case .wellspring: return "heals twice as much"
        case .hearth: return "heals twice as much"
        case .lighthouse: return "lends +2 range to landmarks near it, not +1"
        case .evergreen: return "grows twice as fast"
        case .bounty: return "gathers twice as much"
        case .warcry: return "landmarks beside it hit half as hard again, not a quarter"
        case .knell: return "half as much damage again to stunned erasures"
        case .harvestMoon: return "gathers twice as much"
        }
    }
    /// A colour between the two powers', for the stone's trim.
    var colour: UInt32 {
        let a = pair.0.colour, b = pair.1.colour
        let r = (((a >> 16) & 255) + ((b >> 16) & 255)) / 2, g = (((a >> 8) & 255) + ((b >> 8) & 255)) / 2, bl = ((a & 255) + (b & 255)) / 2
        return (r << 16) | (g << 8) | bl
    }
}

/// A curio: something salvaged that changes the whole island for the rest of the stay. Bought with shells, one picked from three.
enum Relic: String, CaseIterable {
    case spyglass, ballast, sheathing, bell, wreckersLuck, whetstone, blotter, lodestone, oilskin, signalFlags, luckyCoin, almanac
    case poetic, skewering, vulgar, obscene, nomadic, replenishing
    var name: String {
        switch self {
        case .spyglass: return "Spyglass"; case .ballast: return "Ballast"; case .sheathing: return "Copper sheathing"; case .bell: return "Ship's bell"
        case .wreckersLuck: return "Wrecker's luck"; case .whetstone: return "Whetstone"; case .blotter: return "Blotting paper"; case .lodestone: return "Lodestone"
        case .oilskin: return "Oilskin"; case .signalFlags: return "Signal flags"; case .luckyCoin: return "Lucky coin"; case .almanac: return "Almanac"
        case .poetic: return "Rhyming dictionary"; case .skewering: return "Marlinspike"; case .vulgar: return "Black spot"; case .obscene: return "Jolly Roger"
        case .nomadic: return "Sea legs"; case .replenishing: return "Ship's biscuit"
        }
    }
    var text: String {
        switch self {
        case .spyglass: return "+1 range to every landmark that has range"
        case .ballast: return "every landmark has half as much health again"
        case .sheathing: return "every landmark takes a fifth less damage"
        case .bell: return "healing works half as well again"
        case .wreckersLuck: return "each hit has a 7% chance to wash up a random resource"
        case .whetstone: return "every landmark hits a quarter harder"
        case .blotter: return "erasures arrive with 15% less health"
        case .lodestone: return "+1 to what every harvester brings in"
        case .oilskin: return "landmarks mend a further fifth each dawn"
        case .signalFlags: return "lines give half as much power again"
        case .luckyCoin: return "harvesters bring in half as much again"
        case .almanac: return "one more letter on the rack"
        case .poetic: return "a kin modifier doubles damage instead of adding half"
        case .skewering: return "each chained hit has a 25% chance to strike twice"
        case .vulgar: return "every landmark hits 15% harder for each cursed word standing"
        case .obscene: return "cursed erasures take half as much damage again, not a quarter"
        case .nomadic: return "harvesters can be moved on any day"
        case .replenishing: return "a harvester is made whole each time it gathers"
        }
    }
}

/// Crude words. They stand as cursed landmarks: useful, and penalised.
let curseWords: Set<String> = {
    let base = "ass arse bastard bitch bollock bugger crap cock damn dick fart fucker fuck piss prick pussy shit shite slut tit turd twat wanker whore asshole bullshit poop snot puke bum butt boob crud slag"
    var out = Set<String>()
    for w in base.split(separator: " ") { out.insert(String(w)); out.insert(String(w) + "s"); out.insert(String(w) + "es") }
    return out
}()

/// The three kinds of erasure an island can be troubled by. Which one is fixed by the island's word.
let factionNames = ["The Damp", "The Blade", "The Dust"]
func factionOf(_ word: String) -> Int { return Int(fnv(word.lowercased()) % 3) }
/// What comes in each faction besides smudges: its heavy kind, its quick kind, and a third from night three.
let factionKinds: [(Int, Int, Int)] = [(1, 4, 0), (6, 2, 5), (1, 2, 7)]
let erasureNames = ["Smudge", "Blot", "Scratch", "Deletion", "Seep", "Tear", "Crease", "Burr"]
let erasureTexts = ["the plain kind", "slow, tough, hits hard", "quick and frail", "comes every fifth night: cannot be pushed, shrugs off stuns after two, untouched by bursts",
                    "mends itself every beat unless it is burning or poisoned", "breaks into two scratches", "folded thick: every hit does a third less", "cannot be slowed or stunned"]
/// Health, attack and pace of each kind against a smudge.
let erasureStats: [(Double, Double, Int)] = [(1, 1, 2), (3.2, 1.6, 3), (0.6, 0.8, 1), (10, 2.0, 3), (1.4, 0.9, 2), (1.6, 1.0, 2), (1.8, 1.2, 3), (1.1, 1.0, 2)]

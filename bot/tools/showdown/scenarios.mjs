// One-move singles scenarios: side 0 (`attacker`) uses `move` on side 1 (`defender`), both already in battle and
// the defender done moving this turn; nothing else acts and the turn does not end.
// Slugs are the bot's (PokéAPI); Showdown ids are the same slugs without hyphens.
// Side keys: species, ability (default none), item, move, hp ('full' | 'half' | 1), substitute ('intact' |
// 'fragile', a doll that breaks on the first hit), seeded (Leech Seed on it), id (the bot's `/pokemon` id, so its
// ability forms come from the bot's table), form_id (the bot's battle form, Terapagos' Stellar form).
// Scenario keys: hazards ([side 0, side 1] maps of hazard slug to layers), terrain, weather, chance (every random
// chance lands when true, none when false; certain events stay certain), residual (the turn then ends).
// Both Pokémon enter first, at full HP, so an entry ability acts before `hp` is set.

const FOE = {species: 'Snorlax'};
const MIMIKYU = {species: 'Mimikyu', ability: 'disguise'};
const EISCUE = {species: 'Eiscue', ability: 'ice-face'};
const DOLL = {...FOE, substitute: 'intact'};
const SHEER_FORCE = {species: 'Snorlax', ability: 'sheer-force'};
const HAZARDS_ON_USER = [{'stealth-rock': 1, spikes: 1}, {}];
const ZEN = {species: 'Darmanitan', id: 555, ability: 'zen-mode', move: 'swords-dance'};
const ZEN_UPLOADED = {...ZEN, species: 'Darmanitan-Zen', id: 10017};
const MINIOR_RED = {species: 'Minior', id: 10136, ability: 'shields-down', move: 'swords-dance'};
const MINIOR_BLUE = {...MINIOR_RED, species: 'Minior-Blue', id: 10140};
const NOICE = {species: 'Eiscue-Noice', id: 10185, ability: 'ice-face'};
const MORPEKO = {species: 'Morpeko', id: 877, ability: 'hunger-switch'};
const HANGRY = {...MORPEKO, species: 'Morpeko-Hangry', id: 10187};
const GROUND = {species: 'Gastrodon'};
const SUNNY_CASTFORM = {species: 'Castform-Sunny', id: 10013, ability: 'forecast'};

export const SCENARIOS = [
  {name: 'tackle', attacker: {species: 'Snorlax', move: 'tackle'}, defender: FOE},
  {name: 'knock-off', attacker: {species: 'Snorlax', move: 'knock-off'}, defender: {...FOE, item: 'leftovers'}},
  {name: 'thief', attacker: {species: 'Snorlax', move: 'thief'}, defender: {...FOE, item: 'leftovers'}},
  {name: 'rocky-helmet', attacker: {species: 'Snorlax', move: 'tackle'}, defender: {...FOE, item: 'rocky-helmet'}},
  {name: 'giga-drain', attacker: {species: 'Snorlax', move: 'giga-drain', hp: 'half'}, defender: FOE},
  {name: 'life-orb-knock-off', attacker: {species: 'Snorlax', item: 'life-orb', move: 'knock-off'},
    defender: {...FOE, item: 'leftovers'}},
  {name: 'rapid-spin', attacker: {species: 'Snorlax', move: 'rapid-spin'}, defender: FOE, hazards: HAZARDS_ON_USER},
  {name: 'magician', attacker: {species: 'Delphox', ability: 'magician', move: 'tackle'},
    defender: {...FOE, item: 'leftovers'}},
  {name: 'double-kick-stamina', attacker: {species: 'Snorlax', move: 'double-kick'},
    defender: {species: 'Mudsdale', ability: 'stamina'}},
  {name: 'twineedle', attacker: {species: 'Snorlax', move: 'twineedle'}, defender: FOE},
  {name: 'air-balloon', attacker: {species: 'Snorlax', move: 'tackle'}, defender: {...FOE, item: 'air-balloon'}},
  {name: 'core-enforcer', attacker: {species: 'Zygarde', move: 'core-enforcer'},
    defender: {...FOE, ability: 'thick-fat'}},
  {name: 'kee-berry', attacker: {species: 'Snorlax', move: 'iron-head'}, defender: {...FOE, item: 'kee-berry'}},
  {name: 'color-change', attacker: {species: 'Snorlax', move: 'flamethrower'},
    defender: {species: 'Kecleon', ability: 'color-change'}},
  {name: 'crunch-sheer-force', attacker: {...SHEER_FORCE, move: 'crunch'}, defender: FOE},
  {name: 'double-kick-static', attacker: {species: 'Snorlax', move: 'double-kick'},
    defender: {species: 'Pikachu', ability: 'static'}},
  {name: 'blunder-policy-miss', chance: false,
    attacker: {species: 'Snorlax', item: 'blunder-policy', move: 'focus-blast'}, defender: FOE},
  {name: 'weakness-policy-disguise', attacker: {species: 'Snorlax', move: 'shadow-claw'},
    defender: {...MIMIKYU, item: 'weakness-policy'}},
  {name: 'throat-spray-snarl', attacker: {species: 'Snorlax', item: 'throat-spray', move: 'snarl'}, defender: FOE},

  {name: 'giga-drain-substitute', attacker: {species: 'Snorlax', move: 'giga-drain', hp: 'half'}, defender: DOLL},
  {name: 'giga-drain-disguise', attacker: {species: 'Snorlax', move: 'giga-drain', hp: 'half'}, defender: MIMIKYU},
  {name: 'drain-punch-ice-face', attacker: {species: 'Snorlax', move: 'drain-punch', hp: 'half'}, defender: EISCUE},
  {name: 'double-edge-substitute', attacker: {species: 'Snorlax', move: 'double-edge'}, defender: DOLL},
  {name: 'wood-hammer-disguise', attacker: {species: 'Snorlax', move: 'wood-hammer'}, defender: MIMIKYU},
  {name: 'life-orb-substitute', attacker: {species: 'Snorlax', item: 'life-orb', move: 'tackle'}, defender: DOLL},
  {name: 'life-orb-disguise', attacker: {species: 'Snorlax', item: 'life-orb', move: 'x-scissor'}, defender: MIMIKYU},
  {name: 'life-orb-ice-face', attacker: {species: 'Snorlax', item: 'life-orb', move: 'tackle'}, defender: EISCUE},
  {name: 'shell-bell-substitute', attacker: {species: 'Snorlax', item: 'shell-bell', move: 'tackle', hp: 'half'},
    defender: DOLL},
  {name: 'shell-bell-disguise', attacker: {species: 'Snorlax', item: 'shell-bell', move: 'x-scissor', hp: 'half'},
    defender: MIMIKYU},
  {name: 'rapid-spin-substitute', attacker: {species: 'Snorlax', move: 'rapid-spin'}, defender: DOLL,
    hazards: HAZARDS_ON_USER},
  {name: 'mortal-spin-substitute', attacker: {species: 'Snorlax', move: 'mortal-spin'}, defender: DOLL,
    hazards: HAZARDS_ON_USER},
  {name: 'steel-roller-substitute', attacker: {species: 'Snorlax', move: 'steel-roller'}, defender: DOLL,
    terrain: 'electric-terrain'},
  {name: 'ice-spinner-substitute', attacker: {species: 'Snorlax', move: 'ice-spinner'}, defender: DOLL,
    terrain: 'electric-terrain'},
  {name: 'stone-axe-substitute', attacker: {species: 'Snorlax', move: 'stone-axe'}, defender: DOLL},
  {name: 'ceaseless-edge-substitute', attacker: {species: 'Snorlax', move: 'ceaseless-edge'}, defender: DOLL},
  {name: 'shell-bell-sheer-force', attacker: {...SHEER_FORCE, item: 'shell-bell', move: 'iron-head', hp: 'half'},
    defender: FOE},
  {name: 'throat-spray-sheer-force', attacker: {...SHEER_FORCE, item: 'throat-spray', move: 'snarl'}, defender: FOE},
  {name: 'stone-axe-sheer-force', attacker: {...SHEER_FORCE, move: 'stone-axe'}, defender: FOE},

  {name: 'knock-off-disguise', attacker: {species: 'Snorlax', move: 'knock-off'},
    defender: {...MIMIKYU, item: 'leftovers'}},
  {name: 'thief-disguise', attacker: {species: 'Snorlax', move: 'thief'}, defender: {...MIMIKYU, item: 'leftovers'}},
  {name: 'rocky-helmet-disguise', attacker: {species: 'Snorlax', move: 'x-scissor'},
    defender: {...MIMIKYU, item: 'rocky-helmet'}},
  {name: 'air-balloon-disguise', attacker: {species: 'Snorlax', move: 'x-scissor'},
    defender: {...MIMIKYU, item: 'air-balloon'}},
  {name: 'kee-berry-disguise', attacker: {species: 'Snorlax', move: 'x-scissor'},
    defender: {...MIMIKYU, item: 'kee-berry'}},
  {name: 'life-orb-knock-off-last-hp', attacker: {species: 'Snorlax', item: 'life-orb', move: 'knock-off', hp: 1},
    defender: {...FOE, item: 'leftovers'}},
  {name: 'rapid-spin-leech-seed', attacker: {species: 'Snorlax', move: 'rapid-spin', seeded: true}, defender: FOE},
  {name: 'magician-substitute', attacker: {species: 'Delphox', ability: 'magician', move: 'tackle'},
    defender: {...DOLL, item: 'leftovers'}},
  {name: 'double-kick-stamina-breaks-doll', attacker: {species: 'Snorlax', move: 'double-kick'},
    defender: {species: 'Mudsdale', ability: 'stamina', substitute: 'fragile'}},
  {name: 'twineedle-breaks-doll', attacker: {species: 'Snorlax', move: 'twineedle'},
    defender: {...FOE, substitute: 'fragile'}},
  {name: 'air-balloon-substitute', attacker: {species: 'Snorlax', move: 'tackle'},
    defender: {...DOLL, item: 'air-balloon'}},
  {name: 'core-enforcer-substitute', attacker: {species: 'Zygarde', move: 'core-enforcer'},
    defender: {...DOLL, ability: 'thick-fat'}},
  {name: 'kee-berry-sheer-force', attacker: {...SHEER_FORCE, move: 'iron-head'}, defender: {...FOE, item: 'kee-berry'}},
  {name: 'color-change-sheer-force', attacker: {...SHEER_FORCE, move: 'flamethrower'},
    defender: {species: 'Kecleon', ability: 'color-change'}},
  {name: 'tri-attack-sheer-force', attacker: {...SHEER_FORCE, move: 'tri-attack'}, defender: FOE},
  {name: 'scale-shot-sheer-force', attacker: {...SHEER_FORCE, move: 'scale-shot'}, defender: FOE},
  {name: 'double-kick-gooey', attacker: {species: 'Snorlax', move: 'double-kick'},
    defender: {species: 'Goodra', ability: 'gooey'}},
  {name: 'crunch', attacker: {species: 'Snorlax', move: 'crunch'}, defender: FOE},
  {name: 'scale-shot', attacker: {species: 'Snorlax', move: 'scale-shot'}, defender: FOE},
  {name: 'parental-bond-stamina', attacker: {species: 'Snorlax', ability: 'parental-bond', move: 'tackle'},
    defender: {species: 'Mudsdale', ability: 'stamina'}},
  {name: 'parental-bond-crunch', attacker: {species: 'Snorlax', ability: 'parental-bond', move: 'crunch'},
    defender: FOE},
  {name: 'blunder-policy-type-immune', chance: false,
    attacker: {species: 'Snorlax', item: 'blunder-policy', move: 'focus-blast'}, defender: {species: 'Gengar'}},

  {name: 'zen-mode-half', residual: true, attacker: {...ZEN, hp: 'half'}, defender: FOE},
  {name: 'zen-mode-full', residual: true, attacker: ZEN, defender: FOE},
  {name: 'zen-mode-uploaded-zen', residual: true, attacker: ZEN_UPLOADED, defender: FOE},
  {name: 'zen-mode-uploaded-zen-half', residual: true, attacker: {...ZEN_UPLOADED, hp: 'half'}, defender: FOE},
  {name: 'shields-down-toxic', attacker: {species: 'Snorlax', move: 'toxic'}, defender: MINIOR_BLUE},
  {name: 'shields-down-toxic-no-ability', attacker: {species: 'Snorlax', move: 'toxic'},
    defender: {...MINIOR_BLUE, ability: undefined}},
  {name: 'shields-down-half', residual: true, attacker: {...MINIOR_BLUE, hp: 'half'}, defender: FOE},
  {name: 'shields-down-full', residual: true, attacker: MINIOR_RED, defender: FOE},
  {name: 'ice-face-uploaded-noice-snow', weather: 'snow', attacker: {species: 'Snorlax', move: 'tackle'},
    defender: NOICE},
  {name: 'ice-face-uploaded-noice', attacker: {species: 'Snorlax', move: 'tackle'}, defender: NOICE},
  {name: 'aura-wheel-uploaded-hangry', residual: true, attacker: {...HANGRY, move: 'aura-wheel'}, defender: GROUND},
  {name: 'aura-wheel-full-belly', residual: true, attacker: {...MORPEKO, move: 'aura-wheel'}, defender: GROUND},
  {name: 'tera-starstorm-stellar', attacker: {species: 'Terapagos-Stellar', form_id: 10277, move: 'tera-starstorm'},
    defender: {species: 'Gengar'}},
  {name: 'forecast-uploaded-sunny', attacker: {species: 'Snorlax', move: 'tackle'}, defender: SUNNY_CASTFORM},
  {name: 'forecast-uploaded-sunny-rain', weather: 'rain', attacker: {species: 'Snorlax', move: 'tackle'},
    defender: SUNNY_CASTFORM},
  {name: 'tera-starstorm-terastal', attacker: {species: 'Terapagos-Terastal', move: 'tera-starstorm'},
    defender: {species: 'Gengar'}},
  {name: 'fling-flame-orb', attacker: {species: 'Snorlax', item: 'flame-orb', move: 'fling'}, defender: FOE},
  {name: 'fling-no-item', attacker: {species: 'Snorlax', move: 'fling'}, defender: FOE},
  {name: 'fling-poke-ball', attacker: {species: 'Snorlax', item: 'poke-ball', move: 'fling'}, defender: FOE},
  {name: 'fling-klutz-iron-ball', attacker: {species: 'Snorlax', ability: 'klutz', item: 'iron-ball', move: 'fling'},
    defender: FOE},
  {name: 'fling-shield-dust', attacker: {species: 'Snorlax', item: 'flame-orb', move: 'fling'},
    defender: {...FOE, ability: 'shield-dust'}},
  {name: 'fling-substitute', attacker: {species: 'Snorlax', item: 'flame-orb', move: 'fling'}, defender: DOLL},
  {name: 'fling-sitrus-berry', attacker: {species: 'Snorlax', item: 'sitrus-berry', move: 'fling'},
    defender: {...FOE, hp: 'half', item: 'leftovers'}},
];

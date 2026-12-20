// Species of Late Cretaceous Hell Creek. Game units: 1 unit = 0.25 m (a map tile is 16 units, 4 m).
// sz: body length in units (metres x 4). speed/run: units per second (m/s x 4).
// sense: how far it notices you by sight, in units. fear: flees when your length > fear x its own.
// meat: food in a whole adult carcass (your stomach holds 100). How each one fights is in rules.js.
// view: how far away (units) a mesh is drawn, for the small ones.
const M = 0.25;
const SPECIES = {
  trex:   { name: 'Tyrannosaurus',     sz: 48,  speed: 6, run: 26, sense: 380, diet: 'meat',   shape: 'rex',    col: '#5a4a3a', pat: '#3e3226', fear: 9,   meat: 800 },
  edmonto:{ name: 'Edmontosaurus',     sz: 44,  speed: 5, run: 28, sense: 260, diet: 'plants', shape: 'hadro',  col: '#7c7258', pat: '#5a5440', fear: .55, meat: 600, group: [5, 9], social: 'herd',   biomes: ['fern', 'flats', 'swamp', 'burned'] },
  trike:  { name: 'Triceratops',       sz: 34,  speed: 4, run: 22, sense: 200, diet: 'plants', shape: 'cera',   col: '#6e5a46', pat: '#a0663e', fear: 99,  meat: 500, group: [1, 2], social: 'defend', biomes: ['fern', 'flats', 'forest'] },
  ankylo: { name: 'Ankylosaurus',      sz: 28,  speed: 3, run: 8,  sense: 140, diet: 'plants', shape: 'ankylo', col: '#6a6248', pat: '#4a4434', fear: 99,  meat: 400, group: [1, 1], social: 'defend', biomes: ['forest', 'fern', 'swamp'] },
  pachy:  { name: 'Pachycephalosaurus',sz: 18,  speed: 6, run: 30, sense: 220, diet: 'plants', shape: 'pachy',  col: '#8a6e4e', pat: '#d2bc8c', fear: .5,  meat: 120, group: [2, 3], social: 'herd',   biomes: ['upland', 'flats', 'fern'] },
  thesc:  { name: 'Thescelosaurus',    sz: 14,  speed: 6, run: 36, sense: 180, diet: 'plants', shape: 'small',  col: '#7c6c4a', pat: '#4a3e2a', fear: .3,  meat: 70,  group: [1, 1], social: 'solo',   biomes: ['fern', 'forest', 'swamp'] },
  didel:  { name: 'Didelphodon',       sz: 2.4, speed: 3, run: 10, sense: 60,  diet: 'meat',   shape: 'mammal', col: '#4a3a30', pat: '#2e241e', fear: .2,  meat: 15,  group: [1, 1], social: 'solo', night: 1, view: 320, biomes: ['forest', 'fern', 'mud'] },
  mesodma:{ name: 'Mesodma',           sz: 1.6, speed: 3, run: 17, sense: 70,  diet: 'plants', shape: 'mammal', col: '#8a6a4e', pat: '#c8ac86', fear: .05, meat: 8,   group: [2, 3], social: 'solo', view: 260, biomes: ['forest', 'fern', 'flats', 'mud', 'upland'] },
  gar:    { name: 'Gar',               sz: 5,   speed: 2, run: 12, sense: 40,  diet: 'meat',   shape: 'fish',   col: '#6a7450', pat: '#2e3626', fear: .01, meat: 12,  group: [3, 4], social: 'water', view: 300, biomes: ['shallow', 'swamp'] },
  bowfin: { name: 'Bowfin',            sz: 2.8, speed: 2, run: 14, sense: 34,  diet: 'meat',   shape: 'fish',   col: '#7c8a5a', pat: '#3c4a2c', fear: .01, meat: 7,   group: [5, 8], social: 'water', view: 260, biomes: ['shallow', 'swamp'] },
  trood:  { name: 'Pectinodon',        sz: 9,   speed: 6, run: 34, sense: 240, diet: 'meat',   shape: 'raptor', col: '#76674a', pat: '#c9a874', fear: 1.3, meat: 25,  group: [1, 1], social: 'solo', night: 1, biomes: ['forest', 'fern'] },
  raptor: { name: 'Acheroraptor',      sz: 11,  speed: 7, run: 36, sense: 280, diet: 'meat',   shape: 'raptor', col: '#5a4a36', pat: '#9a6a40', fear: .9,  meat: 45,  group: [3, 4], social: 'pack', night: 1, biomes: ['forest', 'fern'] },
  croc:   { name: 'Borealosuchus',     sz: 26,  speed: 3, run: 18, sense: 120, diet: 'meat',   shape: 'croc',   col: '#3e4430', pat: '#2c3022', fear: 99,  meat: 250, group: [1, 1], social: 'water', biomes: ['shallow', 'swamp'] }
};
if (typeof module !== 'undefined') module.exports = { SPECIES, M };

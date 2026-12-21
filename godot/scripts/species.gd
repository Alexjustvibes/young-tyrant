class_name Species
extends RefCounted
## Species of Late Cretaceous Hell Creek. Game units: 1 unit = 0.25 m (a map tile is 16 units, 4 m).
## sz: body length in units (metres x 4). speed/run: units per second (m/s x 4).
## sense: how far it notices you by sight, in units. fear: flees when your length > fear x its own.
## meat: food in a whole adult carcass (your stomach holds 100). How each one fights is in rules.gd.
## view: how far away (units) a mesh is drawn, for the small ones.

const ALL := {
	trex =    { name = "Tyrannosaurus",      sz = 48.0, speed = 6.0, run = 26.0, sense = 380.0, diet = "meat",   shape = "rex",    col = "#5a4a3a", pat = "#3e3226", fear = 9.0,  meat = 800.0, group = [1, 1], social = "solo", biomes = [] },
	edmonto = { name = "Edmontosaurus",      sz = 44.0, speed = 5.0, run = 28.0, sense = 260.0, diet = "plants", shape = "hadro",  col = "#7c7258", pat = "#5a5440", fear = 0.55, meat = 600.0, group = [5, 9], social = "herd",   biomes = ["fern", "flats", "swamp", "burned"] },
	trike =   { name = "Triceratops",        sz = 34.0, speed = 4.0, run = 22.0, sense = 200.0, diet = "plants", shape = "cera",   col = "#6e5a46", pat = "#a0663e", fear = 99.0, meat = 500.0, group = [1, 2], social = "defend", biomes = ["fern", "flats", "forest"] },
	ankylo =  { name = "Ankylosaurus",       sz = 28.0, speed = 3.0, run = 8.0,  sense = 140.0, diet = "plants", shape = "ankylo", col = "#6a6248", pat = "#4a4434", fear = 99.0, meat = 400.0, group = [1, 1], social = "defend", biomes = ["forest", "fern", "swamp"] },
	pachy =   { name = "Pachycephalosaurus", sz = 18.0, speed = 6.0, run = 30.0, sense = 220.0, diet = "plants", shape = "pachy",  col = "#8a6e4e", pat = "#d2bc8c", fear = 0.5,  meat = 120.0, group = [2, 3], social = "herd",   biomes = ["upland", "flats", "fern"] },
	thesc =   { name = "Thescelosaurus",     sz = 14.0, speed = 6.0, run = 36.0, sense = 180.0, diet = "plants", shape = "small",  col = "#7c6c4a", pat = "#4a3e2a", fear = 0.3,  meat = 70.0,  group = [1, 1], social = "solo",   biomes = ["fern", "forest", "swamp"] },
	didel =   { name = "Didelphodon",        sz = 2.4,  speed = 3.0, run = 10.0, sense = 60.0,  diet = "meat",   shape = "mammal", col = "#4a3a30", pat = "#2e241e", fear = 0.2,  meat = 15.0,  group = [1, 1], social = "solo", night = true, view = 320.0, biomes = ["forest", "fern", "mud"] },
	mesodma = { name = "Mesodma",            sz = 1.6,  speed = 3.0, run = 17.0, sense = 70.0,  diet = "plants", shape = "mammal", col = "#8a6a4e", pat = "#c8ac86", fear = 0.05, meat = 8.0,   group = [2, 3], social = "solo", view = 260.0, biomes = ["forest", "fern", "flats", "mud", "upland"] },
	gar =     { name = "Gar",                sz = 5.0,  speed = 2.0, run = 12.0, sense = 40.0,  diet = "meat",   shape = "fish",   col = "#6a7450", pat = "#2e3626", fear = 0.01, meat = 12.0,  group = [3, 4], social = "water", view = 300.0, biomes = ["shallow", "swamp"] },
	bowfin =  { name = "Bowfin",             sz = 2.8,  speed = 2.0, run = 14.0, sense = 34.0,  diet = "meat",   shape = "fish",   col = "#7c8a5a", pat = "#3c4a2c", fear = 0.01, meat = 7.0,   group = [5, 8], social = "water", view = 260.0, biomes = ["shallow", "swamp"] },
	trood =   { name = "Pectinodon",         sz = 9.0,  speed = 6.0, run = 34.0, sense = 240.0, diet = "meat",   shape = "raptor", col = "#76674a", pat = "#c9a874", fear = 1.3,  meat = 25.0,  group = [1, 1], social = "solo", night = true, biomes = ["forest", "fern"] },
	raptor =  { name = "Acheroraptor",       sz = 11.0, speed = 7.0, run = 36.0, sense = 280.0, diet = "meat",   shape = "raptor", col = "#5a4a36", pat = "#9a6a40", fear = 0.9,  meat = 45.0,  group = [3, 4], social = "pack", night = true, biomes = ["forest", "fern"] },
	croc =    { name = "Borealosuchus",      sz = 26.0, speed = 3.0, run = 18.0, sense = 120.0, diet = "meat",   shape = "croc",   col = "#3e4430", pat = "#2c3022", fear = 99.0, meat = 250.0, group = [1, 1], social = "water", biomes = ["shallow", "swamp"] },
}

static func of(sp: String) -> Dictionary:
	return ALL[sp]

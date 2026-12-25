"""The recordings the sounds are cut from, each name once: which places of which files make it.

A name is a list of takes, and a take is (recording, second, semitones): cut(IRON, 2, ...) cuts the third blow of
IRON. The semitones bring the recording to the pitch the recipe expects, before the recipe's own.
All recordings are in the public domain (CC0). recordings.tsv says where each comes from, fetch.py downloads them.
"""

# --- Blows on a body -------------------------------------------------------------------------------------------------

AXE = [
    ("WOODImpt_Two people chopping a tree with axes", 16.489, 0),
    ("100-CC0-SFX_0/slam_06", 0.032, 0),
    ("WOODImpt_Two people chopping a tree with axes", 16.489, 0),
    ("100-CC0-SFX_0/slam_03", 0.047, 0),
    ("25-CC0-bang-sfx/bang_06", 0.01, 2)]

BONE = [
    ("80-CC0-creature-SFX_0/eat_03", 0.037, -4),
    ("80-CC0-creature-SFX_0/eat_01", 0.031, 0),
    ("WOODImpt_Cutting or chopping with large knife or machete", 10.615, 2),
    ("80-CC0-creature-SFX_0/eat_04", 0.151, 0),
    ("80-CC0-creature-SFX_0/eat_04", 0.036, 0),
    ("sfx_breaking_and_falling/bfh1_wood_breaking_02", 0.032, 0),
    ("WOODImpt_Cutting or chopping with large knife or machete", 2.684, 6),
    ("80-CC0-creature-SFX_0/eat_04", 0.151, 0)]

SPLAT = [
    ("100-CC0-SFX_0/splash_01", 0.014, 0),
    ("80-CC0-RPG-SFX_0/creature_slime_01", 0.108, 6),
    ("100-CC0-SFX_0/splash_01", 0.014, 0),
    ("sfx_100_v2/sfx100v2_footstep_wet_01", 0.065, 0),
    ("100-CC0-SFX_0/splash_01", 0.014, 0)]

FLESH = [
    ("100-CC0-SFX_0/splash_02", 0.117, 6),
    ("water-splash-slime-sfx/splash_13", 0.482, 2),
    ("water-splash-slime-sfx/splash_13", 0.482, 0),
    ("water-splash-slime-sfx/slime_10", 0.228, 0)]

PUNCH = [
    ("100-CC0-wood-metal-SFX/wood_slam_02", 0.004, 0),
    ("100-CC0-SFX_0/slam_03", 0.047, 0),
    ("WOODImpt_Cutting or chopping with large knife or machete", 23.201, 0)]

SNAP = [
    ("sfx_breaking_and_falling/bfh1_breaking_01", 0.646, 4),
    ("GUNMech_Cocking bolt action rifle; indoors", 2.934, 6),
    ("sfx_breaking_and_falling/bfh1_breaking_02", 0.022, 6),
    ("100-CC0-wood-metal-SFX/wood_hit_02", 0.009, 4)]

RIP = [
    ("80-CC0-RPG-SFX_0/book_02", 0.393, 0),
    ("100-CC0-SFX_0/paper_03", 0.179, 0),
    ("80-CC0-RPG-SFX_0/book_02", 0.184, 2),
    ("100-CC0-SFX_0/paper_02", 0.229, 6),
    ("100-CC0-SFX_0/paper_04", 0.127, 0),
    ("100-CC0-SFX_0/paper_02", 0.229, 6),
    ("80-CC0-RPG-SFX_0/book_04", 0.023, 2)]

PAPER = [
    ("100-CC0-SFX_0/paper_02", 0.08, 0),
    ("100-CC0-SFX_0/paper_03", 0.06, 0),
    ("100-CC0-SFX_0/paper_04", 0.10, 0),
    ("100-CC0-SFX_0/paper_01", 0.05, 0),
    ("80-CC0-RPG-SFX_0/book_03", 0.05, 0),
    ("80-CC0-RPG-SFX_0/book_03", 0.52, 0)]

LEDGER = [
    ("80-CC0-RPG-SFX_0/book_02", 0.393, 0),
    ("80-CC0-RPG-SFX_0/book_01", 0.40, 0)]

# --- Metal -----------------------------------------------------------------------------------------------------------

IRON = [
    ("METLImpt_Shooting gallery or anvil", 19.657, 6),
    ("sfx_100_v2/sfx100v2_metal_05", 0.151, 0),
    ("100-CC0-wood-metal-SFX/metal_hit_04", 0.022, 0),
    ("100-CC0-wood-metal-SFX/metal_hit_05", 0.016, 0),
    ("sfx_100_v2/sfx100v2_metal_05", 0.151, 0),
    ("100-CC0-SFX_0/metal_11", 0.08, -2),
    ("100-CC0-wood-metal-SFX/metal_hit_05", 0.016, 0),
    ("METLImpt_Shooting gallery or anvil", 19.657, 6),
    ("sfx_100_v2/sfx100v2_metal_06", 0.03, -6),
    ("sfx_100_v2/sfx100v2_metal_06", 0.03, -4)]

METAL = [("METLCrsh_Two cars crash foley; good metallic bump", 0.952, 0)]

SHIELD = [
    ("METLImpt_Man falling over car hood; sounds wooden", 32.803, 6),
    ("sfx_100_v2/sfx100v2_metal_hit_01", 0.024, 0),
    ("100-CC0-wood-metal-SFX/metal_sheet_02", 0.014, 4),
    ("100-CC0-wood-metal-SFX/metal_sheet_02", 0.014, 0),
    ("100-CC0-wood-metal-SFX/metal_hit_03", 0.038, 0)]

SCRAP = [
    ("100-CC0-wood-metal-SFX/tools_10", 0.028, -6),
    ("METLCrsh_Two cars crash foley; good metallic bump", 3.008, 2),
    ("100-CC0-wood-metal-SFX/metal_sheet_01", 0.012, 0),
    ("100-CC0-wood-metal-SFX/tools_05", 0.237, -4)]

BARREL = [
    ("100-CC0-SFX_0/pot_02", 0.316, -2),
    ("METLImpt_Man falling over car hood; sounds wooden", 3.992, 0),
    ("METLImpt_Man falling on car hood; foley", 26.321, 0),
    ("sfx_breaking_and_falling/bfh1_metal_hit_05", 0.006, 0),
    ("METLImpt_Man falling on car hood; foley", 20.871, 0),
    ("100-CC0-wood-metal-SFX/metal_slam_01", 0.058, 0)]

COINS = [
    ("80-CC0-RPG-SFX_0/item_coins_01", 0.02, 0),
    ("80-CC0-RPG-SFX_0/item_coins_02", 0.01, 0)]

KEYS = [
    ("80-CC0-RPG-SFX_0/chain_01", 0.02, 6),
    ("80-CC0-RPG-SFX_0/chain_02", 0.01, 6),
    ("80-CC0-RPG-SFX_0/chain_03", 0.03, 6)]

CHAIN_HIT = [("sfx_100_v2/sfx100v2_metal_hit_01", 0.024, 0)]

HEAVY = [("METLImpt_Car Crashes; four versions", 3.16, 0)]

STOVE = [("DOORPrisn_Jail door squeak; could be other large door", 0.21, 0)]

SCREECH = [
    ("DOORWood_Large wooden door opens with extreme creak;", 36.5, 2),
    ("METLFric_Sliding metal scrapes", 11.0, 0),
    ("DOORWood_Large wooden door opens with extreme creak;", 31.0, 6),
    ("DOORPrisn_Jail door squeak; could be other large door", 10.0, 6)]

HAUNTED_METAL = [
    ("WINDDsgn_Tornado wind; canvas wind machine", 22.0, -6),
    ("DOORWood_Large wooden door opens with extreme creak;", 16.5, -4),
    ("DOORWood_Large wooden door opens slowly with extreme", 19.0, -4),
    ("DOORWood_Large wooden door opens slowly with extreme", 18.0, -4)]

GROAN = [
    ("METLMvmt_Metallic crank noise; distant & reverberant;", 17.5, 6),
    ("METLMvmt_Metallic crank noise; distant & reverberant;", 16.5, 6)]

CREAK_A = [("METLMvmt_Metallic crank noise; distant & reverberant;", 16.5, 0)]

BELL = [("100-CC0-SFX_0/bell_02", 0.017, 0)]

# --- Stone and the ground --------------------------------------------------------------------------------------------

STONE = [
    ("ROCKCrsh_Heavy stone falling onto stone", 7.192, 6),
    ("sfx_breaking_and_falling/bfh1_rock_falling_03", 0.397, 0)]

STONE_B = [
    ("ROCKCrsh_Heavy stone falling onto stone", 5.309, 6),
    ("sfx_breaking_and_falling/bfh1_rock_breaking_01", 0.011, 0),
    ("sfx_breaking_and_falling/bfh1_rock_falling_03", 0.397, 0),
    ("sfx_breaking_and_falling/bfh1_rock_falling_05", 0.018, 0)]

STONE_HAMMER = [
    ("WOODImpt_Wooden barrel drop; several", 25.164, 4),
    ("sfx_breaking_and_falling/bfh1_rock_falling_03", 0.397, 0)]

ROCK = [
    ("sfx_breaking_and_falling/bfh1_rock_breaking_01", 0.011, -2),
    ("80-CC0-RPG-SFX_0/stones_02", 0.326, 0)]

COLLAPSE = [
    ("EXPLReal_Violent explosion and debris; 2 takes", 1.5, 0),
    ("EXPLReal_Violent explosion and debris; 2 takes", 1.0, 0),
    ("EXPLReal_Several large buildings exploding", 12.5, 0),
    ("EXPLReal_Violent explosion and debris; 2 takes", 15.5, 0),
    ("EXPLReal_Violent explosion and debris; 2 takes", 1.0, 0),
    ("EXPLReal_Violent explosion and debris; 2 takes", 17.0, 0),
    ("EXPLReal_Violent explosion and debris; 2 takes", 15.0, 0),
    ("EXPLReal_Large explosion with debris", 6.5, 0),
    ("EXPLReal_Several large buildings exploding", 11.5, 0),
    ("EXPLReal_Large explosion with debris", 6.0, -6),
    ("EXPLReal_Large explosion with debris", 1.0, 2),
    ("EXPLReal_Several large buildings exploding", 58.5, -2)]

QUAKE = [
    ("EXPLReal_Oil well explosion; multiple booms and roars", 59.5, 0),
    ("EXPLReal_Oil well explosion; multiple booms and roars", 61.5, 0),
    ("EXPLReal_Oil well explosion; multiple booms and roars", 52.0, 0),
    ("EXPLReal_Explosion; good", 2.5, -2),
    ("WATRTurb_Flood waters big flood", 70.0, 0),
    ("EXPLReal_Oil well explosion; multiple booms and roars", 62.0, 0),
    ("WATRTurb_Flood waters big flood", 57.5, 0),
    ("EXPLReal_Explosion; good", 1.5, 0),
    ("EXPLReal_Explosion; good", 1.5, 0),
    ("EXPLReal_Explosion; good", 1.0, 0),
    ("EXPLReal_Explosion; good", 1.5, 0),
    ("EXPLReal_Explosion; good", 1.5, 0),
    ("EXPLReal_Oil well explosion; multiple booms and roars", 52.0, 2)]

# --- Wood ------------------------------------------------------------------------------------------------------------

BOX = [
    ("100-CC0-SFX_0/slam_04", 0.04, 0),
    ("sfx_100_v2/sfx100v2_wood_hit_02", 0.01, 0),
    ("100-CC0-wood-metal-SFX/wood_hit_09", 0.03, 0)]

BRANCHES = [
    ("100-CC0-wood-metal-SFX/wood_misc_05", 0.037, 4),
    ("sfx_breaking_and_falling/bfh1_wood_breaking_03", 0.083, 6),
    ("100-CC0-wood-metal-SFX/wood_cracking_01", 0.019, 0),
    ("sfx_100_v2/sfx100v2_stones_02", 0.194, 0)]

CRASH = [
    ("sfx_breaking_and_falling/bfh1_falling_05", 0.334, 0),
    ("sfx_breaking_and_falling/bfh1_falling_01", 0.286, 0),
    ("sfx_breaking_and_falling/bfh1_breaking_03", 0.019, 0)]

TREE = [
    ("sfx_breaking_and_falling/bfh1_breaking_03", 0.019, 0),
    ("WOODCrsh_Falling wooden beam; big interior crash;", 9.0, 6),
    ("WOODCrsh_Falling wooden beam; big interior crash;", 17.0, 6),
    ("WOODCrsh_Falling wooden beam; big interior crash;", 13.0, 6),
    ("sfx_breaking_and_falling/bfh1_breaking_01", 0.496, 0),
    ("WOODCrsh_Falling wooden beam; big interior crash;", 7.5, 6),
    ("sfx_breaking_and_falling/bfh1_falling_04", 0.09, 4),
    ("sfx_breaking_and_falling/bfh1_breaking_01", 0.0, -4),
    ("100-CC0-wood-metal-SFX/wood_falling_05", 0.109, 6),
    ("sfx_breaking_and_falling/bfh1_wood_falling_01", 0.08, 4),
    ("sfx_breaking_and_falling/bfh1_breaking_01", 0.646, 0)]

TREE_FALL = [
    ("sfx_breaking_and_falling/bfh1_rock_falling_03", 0.0, -6),
    ("sfx_breaking_and_falling/bfh1_rock_falling_03", 0.0, -4),
    ("WOODCrsh_Falling wooden beam; big interior crash;", 7.5, 6),
    ("EXPLReal_Large explosion with debris", 2.0, 0),
    ("EXPLReal_Large explosion with debris", 6.5, 0)]

WOOD_MOVE = [
    ("DOORWood_Large wooden door opens with extreme creak;", 48.5, 0),
    ("DOORWood_Old shack screen door; opens & closes with", 20.0, 0),
    ("DOORSlid_Sliding wooden door; open close & lock", 10.0, 6),
    ("DOORWood_Large wooden door opens with extreme creak;", 50.5, 0),
    ("DOORSlid_Sliding wooden door; open close & lock", 1.5, 6)]

CREAK = [
    ("DOORPrisn_Jail door squeak; could be other large door", 10.0, 6),
    ("DOORPrisn_Jail door squeak; could be other large door", 10.0, 6),
    ("DOORWood_Large wooden door opens with extreme creak;", 71.5, 0),
    ("DOORPrisn_Jail door squeak; could be other large door", 5.5, 0),
    ("DOORWood_Large wooden door opens slowly with extreme", 37.5, 0),
    ("DOORWood_Large wooden door opens slowly with extreme", 75.0, 2),
    ("DOORPrisn_Jail door squeak; could be other large door", 10.0, 6)]

KNOCK = [
    ("100-CC0-SFX_0/door_close_03", 0.027, -4),
    ("WOODImpt_Battering ram bangs against heavy door", 2.239, 0),
    ("DOORWood_Old shack screen door; opens & closes with", 38.799, -6),
    ("DOORWood_Old shack screen door; opens & closes with", 38.535, -6),
    ("WOODImpt_Battering ram bangs against heavy door", 3.804, 0)]

PERCUSSION = [("WOODImpt_Battering ram bangs against heavy door", 3.804, -2)]

# --- Glass and ice ---------------------------------------------------------------------------------------------------

GLASS = [
    ("sfx_breaking_and_falling/bfh1_glass_breaking_01", 0.013, 6),
    ("GLASBrk_Small & medium glass breaking; many takes", 82.763, 6),
    ("GLASBrk_Small & medium glass breaking; many takes", 90.557, 6)]

SHARDS = [
    ("GLASBrk_Small & medium glass breaking; many takes", 0.369, 2),
    ("sfx_breaking_and_falling/bfh1_glass_falling_02", 0.018, 0),
    ("sfx_breaking_and_falling/bfh1_glass_falling_03", 0.181, -2),
    ("sfx_breaking_and_falling/bfh1_glass_falling_03", 0.181, 0)]

ICE = [
    ("METLCrsh_Small metal and glass objects fall onto hard", 2.005, 2),
    ("FIRESizz-FUSE_Fuse burning", 4.714, 6)]

# --- Shots and blasts ------------------------------------------------------------------------------------------------

REVOLVER = [
    ("25-CC0-bang-sfx/bang_04", 0.01, 0),
    ("25-CC0-bang-sfx/bang_07", 0.024, 0),
    ("GUNPis_Rapid revolver fire", 2.923, 0),
    ("25-CC0-bang-sfx/bang_01", 0.052, 0)]

FLARE = [
    ("GUNMisc-FLARE_Flares gun fires; shells fall to floor", 1.595, 2),
    ("80-CC0-RPG-SFX_0/spell_fire_07", 0.144, 0)]

CANNON = [
    ("25-CC0-bang-sfx/bang_07", 0.024, 0),
    ("EXPLReal_Violent explosion and debris; 2 takes", 10.238, 0)]

BLAST = [("GUNCano_Bombardment with distant explosions; Good", 36.341, 4)]

BOOM = [("EXPLMisc_Black powder explosion; slow; 3 versions", 3.568, 0)]

HAUNTED = [("EXPLReal_Violent explosion and debris; 2 takes", 8.565, 0)]

# --- Fire, steam and smoke -------------------------------------------------------------------------------------------

FIRE = [
    ("FIREBurn_Fire burning in cornfield", 6.0, 6),
    ("FIREBurn_Fire burning in cornfield", 14.5, 6),
    ("FIREBurn_Fire burning with rumble; without crackle", 21.0, 6),
    ("FIREBurn_Fire burning in cornfield", 15.5, 6),
    ("FIREBurn_Fire burning in cornfield", 18.0, 6),
    ("FIREBurn_Fire burning in cornfield", 17.5, 6)]

SMOKE = [
    ("FIRESizz_Fuse burning", 6.0, 6),
    ("sfx_100_v2/sfx100v2_air_01", 0.0, 2)]

STEAM = [
    ("sfx_100_v2/sfx100v2_air_01", 0.0, 2),
    ("sfx_100_v2/sfx100v2_air_01", 0.5, 4),
    ("MACHMech_Steam valves hissing in a broken calliope;", 5.0, 6),
    ("sfx_100_v2/sfx100v2_air_01", 0.0, 4),
    ("sfx_100_v2/sfx100v2_air_01", 1.0, 2),
    ("MACHMech_Steam valves hissing in a broken calliope;", 5.0, 6),
    ("MACHMech_Steam valves hissing in a broken calliope;", 12.5, 6),
    ("WATRStm_Steam or air hissing", 0.0, 6),
    ("MACHMech_Steam valves hissing in a broken calliope;", 55.5, 6),
    ("WATRStm_Steam or air hissing", 0.0, 6),
    ("WATRStm_Large burst of steam", 0.5, 6),
    ("MACHMech_Steam valves hissing in a broken calliope;", 2.0, 6)]

# --- Current and rays ------------------------------------------------------------------------------------------------

PULSE = [("60-sci-fi-sfx_0/sfx_19a", 26.852, 4)]

ZAP = [("60-sci-fi-sfx_0/sfx_19a", 33.363, 6)]

LASER = [
    ("60-sci-fi-sfx_0/sfx_19a", 37.077, 0),
    ("60-sci-fi-sfx_0/sfx_19b", 33.399, 0),
    ("60-sci-fi-sfx_0/sfx_19a", 18.584, 0)]

ARC = [
    ("60-sci-fi-sfx_0/sfx_19a", 11.895, 6),
    ("60-sci-fi-sfx_0/sfx_18a", 0.5, 0),
    ("60-sci-fi-sfx_0/sfx_19b", 13.5, 0)]

SIZZLE = [
    ("FIRESizz-FUSE_Fuse burning", 4.714, 6),
    ("FIRESizz_Fuse burning", 0.5, 6),
    ("60-sci-fi-sfx_0/sfx_01c", 0.052, 0),
    ("60-sci-fi-sfx_0/sfx_01a", 0.0, 0),
    ("FIRESizz-FUSE_Fuse burning", 4.714, 6),
    ("FIRESizz_Fuse burning", 0.5, 6),
    ("FIRESizz-FUSE_Fuse burning", 2.119, 6),
    ("FIRESizz_Dynamic fuse burning", 15.0, 6)]

HUM = [("sfx_100_v2/sfx100v2_loop_machine_01", 6.0, 2)]

# --- Small mechanisms ------------------------------------------------------------------------------------------------

LEVER = [
    ("GUNMech_Loading shotgun; indoors", 16.78, -6),
    ("GUNMech_38 colt; pistol pulling back hammer; open", 53.657, -6)]

LEVER_B = [
    ("GUNMech_38 colt; pistol pulling back hammer; open", 55.854, 0),
    ("GUNMech_38 colt; pistol pulling back hammer; open", 56.879, 0)]

SWITCH = [("100-CC0-wood-metal-SFX/tools_04", 0.412, -6)]

GEAR = [("80-CC0-RPG-SFX_0/lock_02", 0.057, 2)]

GEARS = [("100-CC0-wood-metal-SFX/tools_03", 0.17, 4)]

SPINNING = [("GUNMech_Spinning the cylinder for Russian Roulette", 6.5, 6)]

# --- Voices ----------------------------------------------------------------------------------------------------------

ROAR = [
    ("ANMLWcat_Lion snarls & roars 2", 15.0, 6),
    ("ANMLWcat_Lion snarls & roars 3", 7.5, 4),
    ("ANMLWcat_Lion growls close up", 10.5, 6),
    ("ANMLWcat_Lion roaring with light jungle background", 4.0, -6)]

CREATURE = [
    ("ANMLWcat_Lion eating with a low growl", 23.0, 6),
    ("ANMLWcat_Lion eating with a low growl", 3.0, 6),
    ("ANMLWcat_Lion eating with a low growl", 4.0, 6),
    ("ANMLWcat_Lion growls & elephant trumpets in distance", 24.5, 6),
    ("80-CC0-creature-SFX_0/monster_01", 0.0, 4),
    ("ANMLWcat_Lion eating with a low growl", 4.0, 6),
    ("ANMLWcat_Lion eating with a low growl", 23.5, 6),
    ("ANMLWcat_Lion eating with a low growl", 6.0, 6)]

SNORT = [("ANMLWild_Porcupine puffing grunting & rattling quills", 4.0, -6)]

PIG = [("80-CC0-creature-SFX_0/scream_02", 0.022, 0)]

KITE = [
    ("BIRDTrop_Screaming tropical birds", 21.5, 4),
    ("BIRDTrop_Peacock calls", 10.5, 2),
    ("BIRDPrey_Eagle squawks & calls", 38.0, 6)]

# --- Water -----------------------------------------------------------------------------------------------------------

SLIME = [
    ("water-splash-slime-sfx/loop_bubbles_02", 2.0, 4),
    ("water-splash-slime-sfx/loop_bubbles_02", 2.254, 0),
    ("water-splash-slime-sfx/loop_bubbles_02", 6.0, 6),
    ("water-splash-slime-sfx/loop_bubbles_02", 6.0, 0),
    ("80-CC0-RPG-SFX_0/creature_slime_01", 0.108, -6),
    ("water-splash-slime-sfx/loop_bubbles_02", 5.5, -4)]

SPLASH = [
    ("WATRSurf_Close up surf", 22.0, 0),
    ("WATRSurf_Close up surf", 22.0, 0),
    ("WATRSurf_Surf; medium distance; loopable", 2.511, 0),
    ("WATRSurf_Surf; medium distance; loopable", 1.0, 0),
    ("WATRSurf_Medium surf on a flat beach", 19.0, -4),
    ("WATRSurf_Surf; medium distance; loopable", 24.0, 0),
    ("sfx_100_v2/sfx100v2_loop_water_03", 3.0, -6),
    ("WATRSurf_Surf; medium distance; loopable", 1.0, 0),
    ("WATRSurf_Surf; medium distance; loopable", 1.0, 0),
    ("sfx_100_v2/sfx100v2_loop_water_03", 3.0, -4),
    ("water-splash-slime-sfx/splash_05", 0.0, -6),
    ("sfx_100_v2/sfx100v2_loop_water_02", 1.5, 0),
    ("WATRFlow_large water flowing movement", 0.0, 2),
    ("WATRFlow_Mountain stream gurgling and splashing", 25.5, 0)]

WAVE_HIT = [("EXPLReal_Incoming shells; explosions", 29.152, 0)]

WAVE_RUSH = [
    ("WATRSurf_Medium surf on a flat beach", 74.0, 6),
    ("WATRFlow_large water flowing movement", 6.5, 2),
    ("WATRSurf_Medium surf on a flat beach", 73.0, 6),
    ("WATRFlow_large water flowing movement", 6.0, 0),
    ("WATRFlow_large water flowing movement", 6.0, 0)]

SLOSH = [
    ("water-splash-slime-sfx/loop_bubbles_1", 1.0, -4),
    ("water-splash-slime-sfx/loop_bubbles_1", 1.0, -4)]

TAP = [
    ("water-splash-slime-sfx/loop_water_03", 1.5, 6),
    ("water-splash-slime-sfx/loop_water_03", 0.5, 6),
    ("100-CC0-SFX_0/toilet_02", 0.0, 6),
    ("water-splash-slime-sfx/loop_water_03", 1.0, -4)]

SURF = [
    ("WATRSurf_Medium surf on a flat beach", 18.5, -6),
    ("WATRSurf_Surf; medium distance; loopable", 26.0, -6)]

ROCKS_SURF = [
    ("WATRSurf_Surf; medium distance; loopable", 22.5, 0),
    ("WATRSurf_Surf; medium distance; loopable", 7.5, -2),
    ("WATRTurb_Flood waters big flood", 31.5, 0),
    ("WATRSurf_Medium surf on a flat beach", 58.5, 0),
    ("WATRSurf_Medium surf on a flat beach", 73.5, -6)]

BROOK = [("WATRFlow_Gentle river or stream flowing", 60.0, 3)]

LAPPING = [("WATRFlow_Slow river; small water movement", 1.0, 0)]

BUBBLES = [("WATRSurf_Surf; medium distance; loopable", 14.0, -4)]

# --- Air: the pass-bys (whoosh looks for the loudest place near the time) and the long stretches ---------------------

FAST = [("60-sci-fi-sfx_0/sfx_19a", 40.43, 0)]

FIZZY = [("sfx_100_v2/sfx100v2_misc_22", 2.11, 0)]

GUST = [("FIREBrst_Flame thrower", 54.23, 0)]

FIELD = [("WIND_Jim Cook?s wind; bluster; prairie wind", 4.0, 6)]

ASPEN = [("WATRSurf_Medium surf on a flat beach", 45.0, 4)]

HOWL = [
    ("WINDDsgn_Cold wind with changing tones; very spooky", 2.0, 5),
    ("WINDDsgn_Cold wind with changing tones; very spooky", 24.0, 4)]

GEO_DRONE = [
    ("FIREBurn_Fire burning with rumble; without crackle", 21.5, 0),
    ("EXPLReal_Atomic bomb blast under water", 46.0, -6)]

# --- Weather ---------------------------------------------------------------------------------------------------------

RAIN_LEAVES = [
    ("WATRFoun_Water fountain; decorative; courtyard", 2.0, 6),
    ("WATRFoun_Water fountain; decorative; courtyard", 12.0, 6)]

RAIN_HEAVY = [
    ("WATRFlow_large water flowing movement", 4.0, 2),
    ("RAINWood_Rain on kitchen roof", 3.0, 0)]

THUNDER = [
    ("sfx_100_v2/sfx100v2_thunder_01", 0.0, -5),
    ("GUNCano_Bombardment with distant explosions; Good", 62.5, -6),
    ("EXPLReal_Atomic bomb explosion then rumble", 3.0, 0),
    ("EXPLReal_Atom bomb explosion; brighter", 14.0, 0)]

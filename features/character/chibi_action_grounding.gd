class_name ChibiActionGrounding
extends RefCounted
## Chibi's supported slide and roll acting. The motor remains the contact authority.

const MAX_GRADE := deg_to_rad(22.0)
const MAX_HEIGHT_ADJUST := 0.12
const MAX_ROLL_DROP := 0.36
const CONTACT_MARGIN := 0.012
const SLIDE_CONTACT_MARGIN := 0.038
const ROLL_DROP_RATE := 5.5
const ROLL_LIFT_RATE := 5.0
const ROLL_HEAD_MARGIN := 0.04
const EXTREMITY_MARGIN := 0.006
const SLIDE_LEG_MARGIN := 0.004
const MAX_HERO_ROLL_PITCH := deg_to_rad(45.0)


# Directional extreme vertices of the revised head in head-bone bind space.
const HERO_HEAD_ENVELOPE := [
	Vector3(-0.30955, 0.15239, -0.01353),
	Vector3(-0.30700, 0.14347, -0.01309),
	Vector3(-0.30331, 0.29839, -0.07091),
	Vector3(-0.29891, 0.12272, -0.11074),
	Vector3(-0.29568, 0.19366, 0.03525),
	Vector3(-0.29169, 0.31808, -0.10609),
	Vector3(-0.28870, 0.10786, -0.13381),
	Vector3(-0.28556, 0.07699, -0.10624),
	Vector3(-0.27650, 0.08953, -0.02263),
	Vector3(-0.25378, 0.39146, 0.01517),
	Vector3(-0.25372, 0.40963, -0.00575),
	Vector3(-0.25259, 0.03923, -0.12725),
	Vector3(-0.25031, 0.31348, -0.19439),
	Vector3(-0.24414, 0.42764, -0.02672),
	Vector3(-0.22918, 0.19132, 0.14270),
	Vector3(-0.22603, 0.12028, -0.25201),
	Vector3(-0.21572, 0.07005, -0.23223),
	Vector3(-0.21029, 0.01518, -0.08458),
	Vector3(-0.19175, 0.07960, -0.26645),
	Vector3(-0.17895, 0.48396, 0.00154),
	Vector3(-0.17186, 0.22827, 0.19499),
	Vector3(-0.15970, 0.25150, 0.20471),
	Vector3(-0.14631, 0.44413, -0.22372),
	Vector3(-0.14556, 0.43923, 0.10905),
	Vector3(-0.14553, 0.02248, -0.24979),
	Vector3(-0.13668, 0.26758, 0.21536),
	Vector3(-0.13483, 0.50144, -0.13393),
	Vector3(-0.13384, 0.36784, -0.28778),
	Vector3(-0.12731, 0.06554, 0.14842),
	Vector3(-0.12570, 0.45748, -0.22589),
	Vector3(-0.12368, 0.51765, -0.01497),
	Vector3(-0.12166, 0.30600, 0.20807),
	Vector3(-0.11274, 0.03657, 0.11725),
	Vector3(-0.10783, 0.05830, 0.15437),
	Vector3(-0.10186, 0.07309, 0.16730),
	Vector3(-0.09770, 0.40855, -0.28413),
	Vector3(-0.09161, 0.13043, -0.34081),
	Vector3(-0.07031, 0.48121, 0.11501),
	Vector3(-0.06626, 0.52985, -0.02776),
	Vector3(-0.05406, 0.32199, -0.33301),
	Vector3(-0.05254, 0.02266, -0.30300),
	Vector3(-0.04976, 0.09951, -0.35110),
	Vector3(-0.03143, 0.06264, -0.33893),
	Vector3(-0.03132, 0.00259, 0.08625),
	Vector3(-0.02273, 0.00335, -0.27766),
	Vector3(-0.01742, 0.50642, -0.19878),
	Vector3(-0.01617, 0.01474, 0.12056),
	Vector3(-0.01223, 0.43531, -0.28787),
	Vector3(-0.00293, 0.45002, 0.17444),
	Vector3(0.00098, 0.01604, -0.30127),
	Vector3(0.00293, 0.45002, 0.17444),
	Vector3(0.00754, 0.25650, 0.23007),
	Vector3(0.01336, 0.29746, 0.22724),
	Vector3(0.01764, 0.48559, -0.22843),
	Vector3(0.01825, 0.13644, -0.36271),
	Vector3(0.04858, 0.34662, -0.33325),
	Vector3(0.05206, 0.47223, 0.12596),
	Vector3(0.05970, 0.08909, -0.34278),
	Vector3(0.07106, 0.01070, 0.08621),
	Vector3(0.09158, 0.32578, -0.32301),
	Vector3(0.09336, 0.52200, -0.09581),
	Vector3(0.09869, 0.06316, 0.16195),
	Vector3(0.10046, 0.52114, -0.03347),
	Vector3(0.10387, 0.04811, 0.14413),
	Vector3(0.10991, 0.07249, 0.16446),
	Vector3(0.11343, 0.03610, -0.28827),
	Vector3(0.11398, 0.02039, -0.26576),
	Vector3(0.11809, 0.26789, 0.22009),
	Vector3(0.12731, 0.06554, 0.14842),
	Vector3(0.13390, 0.50720, -0.10246),
	Vector3(0.13441, 0.29485, 0.20865),
	Vector3(0.13934, 0.44193, 0.10802),
	Vector3(0.14035, 0.00168, -0.12328),
	Vector3(0.14830, 0.40986, -0.24225),
	Vector3(0.16016, 0.45703, -0.17737),
	Vector3(0.16993, 0.23650, 0.19661),
	Vector3(0.17817, 0.25239, 0.18886),
	Vector3(0.19129, 0.11675, -0.28225),
	Vector3(0.21170, 0.45594, -0.03824),
	Vector3(0.21499, 0.32324, -0.23850),
	Vector3(0.22315, 0.02443, -0.08004),
	Vector3(0.23588, 0.19410, 0.13039),
	Vector3(0.23750, 0.04484, -0.15501),
	Vector3(0.24541, 0.07379, -0.18438),
	Vector3(0.25051, 0.41717, -0.05785),
	Vector3(0.26419, 0.38457, -0.01113),
	Vector3(0.27206, 0.13931, -0.17717),
	Vector3(0.27601, 0.08959, -0.02229),
	Vector3(0.27632, 0.08063, -0.12146),
	Vector3(0.28329, 0.10161, -0.13806),
	Vector3(0.28562, 0.34160, -0.09775),
	Vector3(0.28621, 0.35267, -0.03543),
	Vector3(0.29579, 0.31667, -0.09291),
	Vector3(0.29998, 0.17820, 0.02406),
	Vector3(0.30511, 0.13739, -0.01384),
	Vector3(0.31005, 0.15570, -0.01175),
]


# Bone-local positions and skin weights for representative contact vertices.
const CONTACT_PROBES := {
	"back": [
		[["spine_02", 0.17195, 0.15416, -0.04442, 1.00000]],
		[["spine_02", -0.17195, 0.15416, -0.04442, 1.00000]],
		[["spine_02", 0.00000, 0.20523, -0.19872, 1.00000]],
		[["pelvis", -0.01194, -0.06442, -0.00358, 0.51014], ["thigh_r", 0.06606, 0.06142, 0.00358, 0.48985]],
		[["spine_02", 0.00000, 0.16608, -0.23956, 1.00000]],
		[["spine_02", 0.01596, 0.12103, 0.00254, 0.68618], ["spine_01", 0.01596, 0.23504, 0.00247, 0.30903], ["pelvis", 0.01596, 0.32706, -0.00000, 0.00476]],
		[["spine_02", 0.15991, 0.17505, -0.00773, 1.00000]],
		[["spine_02", -0.15991, 0.17505, -0.00773, 1.00000]],
		[["pelvis", 0.15044, 0.03562, -0.00477, 0.39063], ["spine_01", 0.15044, -0.05633, -0.00537, 0.38924], ["spine_02", 0.15044, -0.17024, -0.00836, 0.22010]],
		[["pelvis", -0.15044, 0.03562, -0.00477, 0.39063], ["spine_01", -0.15044, -0.05633, -0.00537, 0.38924], ["spine_02", -0.15044, -0.17024, -0.00836, 0.22010]],
		[["spine_02", 0.10258, 0.18760, -0.18854, 1.00000]],
		[["spine_02", -0.10258, 0.18760, -0.18854, 1.00000]],
		[["pelvis", 0.11627, 0.03559, -0.08442, 0.39396], ["spine_01", 0.11627, -0.05552, -0.08501, 0.39243], ["spine_02", 0.11627, -0.16860, -0.08799, 0.21358]],
		[["spine_02", -0.14174, -0.14705, -0.17235, 0.87999], ["scarf_b_01", -0.03003, 0.21427, -0.17483, 0.12000]],
	],
	"belly": [
		[["spine_02", 0.16892, 0.08214, 0.00173, 1.00000]],
		[["spine_02", -0.16666, 0.09413, 0.00198, 1.00000]],
		[["spine_02", -0.13659, 0.18659, 0.00412, 1.00000]],
		[["pelvis", -0.01317, -0.06442, 0.01132, 0.50809], ["thigh_r", 0.06483, 0.06142, -0.01132, 0.49189]],
		[["spine_02", -0.11510, 0.11870, 0.00250, 1.00000]],
		[["spine_02", -0.04553, -0.03343, 0.15476, 0.36350], ["spine_01", -0.04553, 0.08219, 0.15631, 0.36344], ["pelvis", -0.04553, 0.17583, 0.15543, 0.27303]],
		[["spine_02", 0.13507, 0.16552, 0.05327, 1.00000]],
		[["spine_02", -0.13507, 0.16552, 0.05327, 1.00000]],
		[["pelvis", 0.11627, 0.03559, 0.07487, 0.39672], ["spine_01", 0.11627, -0.05720, 0.07427, 0.39506], ["spine_02", 0.11627, -0.17195, 0.07127, 0.20819]],
		[["pelvis", -0.11627, 0.03559, 0.07487, 0.39672], ["spine_01", -0.11627, -0.05720, 0.07427, 0.39506], ["spine_02", -0.11627, -0.17195, 0.07127, 0.20819]],
		[["spine_02", 0.14911, 0.18012, 0.00741, 1.00000]],
		[["spine_02", -0.14911, 0.18012, 0.00741, 1.00000]],
		[["pelvis", 0.14446, 0.03051, 0.00704, 0.39966], ["spine_01", 0.14446, -0.06156, 0.00639, 0.39719], ["spine_02", 0.14446, -0.17560, 0.00335, 0.20311]],
		[["pelvis", -0.14446, 0.03051, 0.00704, 0.39966], ["spine_01", -0.14446, -0.06156, 0.00639, 0.39719], ["spine_02", -0.14446, -0.17560, 0.00335, 0.20311]],
	],
	"forearm": [
		[["lowerarm_l", -0.03567, 0.11448, 0.00135, 0.52038], ["hand_l", -0.04653, 0.02870, 0.02595, 0.46487], ["upperarm_l", -0.01320, 0.22403, -0.00195, 0.01474]],
		[["lowerarm_r", 0.03567, 0.11448, 0.00135, 0.52038], ["hand_r", 0.04653, 0.02870, 0.02595, 0.46487], ["upperarm_r", 0.01320, 0.22403, -0.00195, 0.01474]],
		[["lowerarm_r", -0.02142, -0.02231, 0.03273, 0.41573], ["upperarm_r", -0.03893, 0.08450, 0.02580, 0.41547], ["clavicle_r", -0.04976, 0.17633, -0.01286, 0.16876]],
		[["lowerarm_r", 0.07814, 0.10564, -0.03875, 0.46722], ["hand_r", 0.09068, 0.02140, -0.01263, 0.46575], ["upperarm_r", 0.05783, 0.21749, -0.04011, 0.06702]],
		[["lowerarm_r", 0.10149, 0.05106, -0.02270, 0.49596], ["upperarm_r", 0.08290, 0.16388, -0.02338, 0.49564], ["clavicle_r", 0.07236, 0.21464, -0.09760, 0.00838]],
		[["lowerarm_r", -0.04878, 0.01810, 0.00377, 0.51650], ["upperarm_r", -0.06675, 0.12388, -0.00411, 0.45126], ["clavicle_r", -0.07749, 0.19363, -0.05925, 0.03223]],
		[["lowerarm_l", 0.02061, 0.02363, 0.04207, 0.50021], ["upperarm_l", 0.04065, 0.13034, 0.03549, 0.47752], ["clavicle_l", 0.05090, 0.22013, -0.02955, 0.02226]],
		[["lowerarm_r", -0.02061, 0.02363, 0.04207, 0.50021], ["upperarm_r", -0.04065, 0.13034, 0.03549, 0.47752], ["clavicle_r", -0.05090, 0.22013, -0.02955, 0.02226]],
		[["lowerarm_l", -0.01139, 0.11098, -0.00427, 0.48522], ["hand_l", -0.02261, 0.02435, 0.01947, 0.48450], ["upperarm_l", 0.01060, 0.21948, -0.00871, 0.03024]],
		[["lowerarm_r", 0.01139, 0.11098, -0.00427, 0.48522], ["hand_r", 0.02261, 0.02435, 0.01947, 0.48450], ["upperarm_r", -0.01060, 0.21948, -0.00871, 0.03024]],
		[["lowerarm_l", -0.07721, 0.05038, 0.02710, 0.49674], ["upperarm_l", -0.05642, 0.16165, 0.02524, 0.49633], ["clavicle_l", -0.04638, 0.23948, -0.05545, 0.00691]],
		[["lowerarm_r", 0.07721, 0.05038, 0.02710, 0.49674], ["upperarm_r", 0.05642, 0.16165, 0.02524, 0.49633], ["clavicle_r", 0.04638, 0.23948, -0.05545, 0.00691]],
		[["lowerarm_l", -0.07671, 0.10873, -0.02700, 0.48794], ["hand_l", -0.08872, 0.02443, -0.00094, 0.46644], ["upperarm_l", -0.05572, 0.22041, -0.02842, 0.04561]],
		[["lowerarm_r", 0.07671, 0.10873, -0.02700, 0.48794], ["hand_r", 0.08872, 0.02443, -0.00094, 0.46644], ["upperarm_r", 0.05572, 0.22041, -0.02842, 0.04561]],
	],
	"head": [
		[["head", 0.27834, 0.29325, -0.11992, 1.00000]],
		[["head", -0.27879, 0.29342, -0.12010, 1.00000]],
		[["head", 0.06830, 0.50350, -0.02917, 1.00000]],
		[["neck_01", 0.00000, -0.02419, -0.01083, 0.46317], ["spine_02", 0.00000, 0.08784, -0.00858, 0.41338], ["head", 0.00000, -0.09336, -0.01042, 0.12341]],
		[["head", -0.02333, 0.14322, -0.32745, 1.00000]],
		[["head", 0.00000, 0.41148, 0.19261, 1.00000]],
		[["head", 0.13755, 0.42802, 0.12274, 1.00000]],
		[["head", -0.13755, 0.42802, 0.12274, 1.00000]],
		[["head", 0.10709, 0.04841, 0.13121, 1.00000]],
		[["head", -0.10709, 0.04841, 0.13121, 1.00000]],
		[["head", 0.15125, 0.39997, -0.20603, 1.00000]],
		[["head", -0.15125, 0.39997, -0.20603, 1.00000]],
		[["head", 0.15179, 0.05463, -0.23549, 1.00000]],
		[["head", -0.15203, 0.05447, -0.23557, 1.00000]],
	],
	"shoe": [
		[["foot_l", 0.11205, 0.11151, 0.00071, 1.00000]],
		[["foot_r", -0.11205, 0.11151, 0.00071, 1.00000]],
		[["foot_l", 0.05031, 0.00777, -0.06894, 1.00000]],
		[["foot_r", -0.10360, 0.11056, 0.01416, 1.00000]],
		[["foot_r", 0.00076, -0.00421, 0.11087, 1.00000]],
		[["foot_r", -0.04646, 0.17331, -0.07345, 1.00000]],
		[["foot_l", 0.08451, 0.13341, -0.07889, 1.00000]],
		[["foot_r", -0.08451, 0.13341, -0.07889, 1.00000]],
		[["foot_l", 0.08628, 0.16159, -0.05938, 1.00000]],
		[["foot_r", -0.08628, 0.16159, -0.05938, 1.00000]],
		[["foot_l", 0.03548, -0.05843, 0.01559, 0.50459], ["calf_l", 0.04648, 0.08282, 0.06040, 0.49540]],
		[["foot_r", -0.04548, -0.05088, 0.00654, 0.50439], ["calf_r", -0.05648, 0.08268, 0.04862, 0.49560]],
		[["foot_l", 0.06023, 0.02887, 0.09988, 1.00000]],
		[["foot_r", -0.06023, 0.02887, 0.09988, 1.00000]],
	],
	"shoulder": [
		[["upperarm_l", -0.04330, 0.15408, 0.03476, 0.49468], ["lowerarm_l", -0.06421, 0.04348, 0.03728, 0.49467], ["clavicle_l", -0.03328, 0.23847, -0.04330, 0.01064]],
		[["upperarm_r", 0.04330, 0.15408, 0.03476, 0.49468], ["lowerarm_r", 0.06421, 0.04348, 0.03728, 0.49467], ["clavicle_r", 0.03328, 0.23847, -0.04330, 0.01064]],
		[["upperarm_r", -0.00183, -0.03118, 0.02630, 0.50286], ["clavicle_r", -0.01388, 0.07884, 0.05010, 0.46842], ["spine_02", -0.13088, 0.09535, 0.01589, 0.02133], ["lowerarm_r", 0.01035, -0.13956, 0.03257, 0.00737]],
		[["upperarm_r", 0.06999, 0.14375, -0.06828, 0.47683], ["lowerarm_r", 0.08562, 0.03122, -0.06677, 0.47681], ["clavicle_r", 0.05876, 0.17358, -0.12439, 0.04633]],
		[["upperarm_r", 0.08812, 0.14878, -0.01882, 0.50311], ["lowerarm_r", 0.10622, 0.03576, -0.01825, 0.47826], ["clavicle_r", 0.07747, 0.20433, -0.08561, 0.01862]],
		[["upperarm_r", -0.05087, 0.07023, 0.00195, 0.38447], ["lowerarm_r", -0.03509, -0.03618, 0.00957, 0.38413], ["clavicle_r", -0.06211, 0.15159, -0.02515, 0.23137]],
		[["upperarm_l", 0.02806, 0.04880, 0.03457, 0.39145], ["clavicle_l", 0.03918, 0.15091, 0.01381, 0.32000], ["lowerarm_l", 0.01180, -0.05842, 0.04131, 0.28852]],
		[["upperarm_r", -0.02806, 0.04880, 0.03457, 0.39145], ["clavicle_r", -0.03918, 0.15091, 0.01381, 0.32000], ["lowerarm_r", -0.01180, -0.05842, 0.04131, 0.28852]],
		[["upperarm_l", -0.01338, 0.13967, 0.04439, 0.48969], ["lowerarm_l", -0.03414, 0.03053, 0.04840, 0.48968], ["clavicle_l", -0.00331, 0.23201, -0.02730, 0.02060]],
		[["upperarm_r", 0.01338, 0.13967, 0.04439, 0.48969], ["lowerarm_r", 0.03414, 0.03053, 0.04840, 0.48968], ["clavicle_r", 0.00331, 0.23201, -0.02730, 0.02060]],
		[["upperarm_l", -0.05660, 0.14990, 0.02779, 0.49792], ["lowerarm_l", -0.07697, 0.03865, 0.02975, 0.48968], ["clavicle_l", -0.04646, 0.23099, -0.04694, 0.01239]],
		[["upperarm_r", 0.05660, 0.14990, 0.02779, 0.49792], ["lowerarm_r", 0.07697, 0.03865, 0.02975, 0.48968], ["clavicle_r", 0.04646, 0.23099, -0.04694, 0.01239]],
		[["upperarm_l", -0.08397, 0.16249, -0.02302, 0.49500], ["lowerarm_l", -0.10251, 0.04962, -0.02238, 0.49500], ["clavicle_l", -0.07342, 0.21365, -0.09656, 0.00998]],
		[["upperarm_r", 0.08397, 0.16249, -0.02302, 0.49500], ["lowerarm_r", 0.10251, 0.04962, -0.02238, 0.49500], ["clavicle_r", 0.07342, 0.21365, -0.09656, 0.00998]],
	],
}


# Revision 21 skinned thigh and hand samples in bone-local space.
# Directional extrema were reduced against the lowest vertices in action fixtures.
const EXTREMITY_PROBES := {
	"hand": [
		[["hand_l", -0.01798, 0.02275, 0.01580, 0.48383], ["lowerarm_l", -0.00659, 0.10955, -0.00777, 0.48327], ["upperarm_l", 0.01517, 0.21786, -0.01244, 0.03288]],
		[["hand_l_index_02", -0.00090, 0.01045, -0.00888, 0.84167], ["hand_l_index_03", -0.00063, -0.00827, -0.00736, 0.10112], ["hand_l_index_01", -0.00063, 0.03638, -0.00351, 0.05719]],
		[["hand_l_middle_03", -0.00381, 0.02014, -0.00560, 1.00000]],
		[["hand_l_ring_03", 0.00081, 0.01981, -0.00606, 1.00000]],
		[["hand_l_pinky_03", 0.00512, 0.01714, -0.00152, 1.00000]],
		[["hand_l_index_03", -0.00567, 0.01867, -0.00212, 1.00000]],
		[["hand_l_ring_03", 0.00416, 0.02076, -0.00354, 1.00000]],
	],
	"thigh": [
		[["thigh_r", 0.05854, 0.03994, 0.00160, 0.68302], ["calf_r", 0.06154, -0.05595, 0.00926, 0.31696]],
		[["thigh_r", 0.04258, 0.11703, -0.01629, 0.50002], ["calf_r", 0.04558, 0.02092, -0.00954, 0.49996]],
		[["thigh_r", 0.00472, 0.04352, 0.09447, 0.52819], ["pelvis", -0.07328, -0.04652, -0.09447, 0.47179]],
		[["thigh_r", -0.00158, 0.08201, -0.06445, 0.50016], ["calf_r", 0.00142, -0.01467, -0.05728, 0.49982]],
		[["thigh_r", -0.05431, 0.04352, -0.06067, 0.65090], ["pelvis", -0.13231, -0.04652, 0.06067, 0.34908]],
		[["thigh_r", -0.07735, 0.04352, 0.00002, 0.71159], ["pelvis", -0.15535, -0.04652, -0.00002, 0.28840]],
		[["thigh_r", -0.04738, 0.04352, 0.07495, 0.62344], ["pelvis", -0.12538, -0.04652, -0.07495, 0.37655]],
		[["thigh_r", -0.02941, 0.08201, -0.05495, 0.50010], ["calf_r", -0.02641, -0.01456, -0.04778, 0.49989]],
		[["thigh_r", -0.05198, 0.11703, 0.02278, 0.49999], ["calf_r", -0.04898, 0.02138, 0.02952, 0.49999]],
	],
}

# Revision 21 leg samples, reduced from directional skin extrema on slide fixtures.
const SLIDE_LEG_PROBES := {
	"slide_calf": [
		[["calf_l", -0.00047, -0.00961, -0.05798, 0.50021], ["thigh_l", 0.00253, 0.08708, -0.06509, 0.49978]],
		[["calf_l", 0.00231, 0.00605, -0.06132, 0.50492], ["thigh_l", 0.00531, 0.10278, -0.06825, 0.49506]],
		[["calf_l", -0.03849, 0.00083, -0.03331, 0.50001], ["thigh_l", -0.03549, 0.09723, -0.04029, 0.49998]],
		[["calf_r", -0.00231, 0.00605, -0.06132, 0.50492], ["thigh_r", -0.00531, 0.10278, -0.06825, 0.49506]],
	],
	"slide_thigh": [
		[["thigh_l", 0.00004, 0.04352, -0.08735, 0.53861], ["pelvis", 0.07804, -0.04652, 0.08735, 0.46137]],
		[["thigh_l", 0.00158, 0.08201, -0.06445, 0.50016], ["calf_l", -0.00142, -0.01467, -0.05728, 0.49982]],
		[["thigh_r", -0.00150, 0.04352, -0.08731, 0.54083], ["pelvis", -0.07950, -0.04652, 0.08731, 0.45916]],
		[["thigh_r", -0.00158, 0.08201, -0.06445, 0.50016], ["calf_r", 0.00142, -0.01467, -0.05728, 0.49982]],
	],
}

var _skeleton: Skeleton3D
var _samples: Dictionary = {}
var _hero_head_bone := -1
var _kind: StringName = &""
var _age := 0.0
var _duration := 1.0
var _weight := 0.0
var _floor_normal := Vector3.UP
var _floor_point := Vector3.ZERO
var _height_shift := 0.0
var _delta := 0.0


func bind_skeleton(skeleton: Skeleton3D) -> void:
	_skeleton = skeleton
	_samples.clear()
	_hero_head_bone = -1
	reset()
	if skeleton != null:
		_bind_contact_samples(skeleton)
		var eyes := skeleton.get_node_or_null("ExpressionEyes") as MeshInstance3D
		if eyes != null and eyes.find_blend_shape_by_name(&"LookRight") >= 0:
			_hero_head_bone = skeleton.find_bone("head")


func reset() -> void:
	_kind = &""
	_age = 0.0
	_duration = 1.0
	_weight = 0.0
	_height_shift = 0.0
	_delta = 0.0


func is_active() -> bool:
	return _kind != &"" and _weight > 0.0


func update(state: ShCharacterSnapshot, delta: float, normal: Vector3, point: Vector3,
		slide_duration: float, roll_duration: float) -> void:
	if state == null or state.was_reset or not state.grounded or normal.y < 0.35:
		reset()
		return
	_delta += maxf(delta, 0.0)
	var kind: StringName = &"slide" if state.sliding else (&"roll" if state.rolling else &"")
	if kind != &"" and kind != _kind:
		_kind = kind
		_age = 0.0
		_weight = 0.0
		_height_shift = 0.0
		_duration = maxf(slide_duration if kind == &"slide" else roll_duration, 0.05)
	if kind != &"":
		_age += maxf(delta, 0.0)
		_weight = move_toward(_weight, 1.0, maxf(delta, 0.0) / 0.06)
	else:
		_weight = move_toward(_weight, 0.0, maxf(delta, 0.0) / 0.10)
		if _weight <= 0.0:
			reset()
			return
	_floor_normal = normal.normalized()
	_floor_point = point


func apply_pose(skeleton: Skeleton3D, rotate_joint: Callable) -> float:
	if skeleton == null or skeleton != _skeleton or _kind == &"" or _weight <= 0.0:
		return 0.0
	# The skeleton can be evaluated more than once between motor ticks.
	var step_delta := _delta
	_delta = 0.0
	var inv := skeleton.global_transform.affine_inverse()
	var normal := (inv.basis * _floor_normal).normalized()
	var point := inv * _floor_point
	var phase := clampf(_age / _duration, 0.0, 1.0)
	var pelvis := skeleton.find_bone("pelvis")
	var tilt := ShTwoBoneIK.quaternion_from_to(Vector3.UP, normal)
	var angle := tilt.get_angle()
	if angle > 1e-5:
		var correction := Quaternion(tilt.get_axis().normalized(), minf(angle, MAX_GRADE) * _weight)
		var euler := Basis(correction).get_euler()
		rotate_joint.call(skeleton, pelvis, euler.x, euler.y, euler.z)

	if _kind == &"slide":
		# Settle onto the forearms, with a bent trailing leg and an extended lead.
		var low := _weight * (1.0 - smoothstep(0.72, 1.0, phase))
		rotate_joint.call(skeleton, skeleton.find_bone("spine_01"), deg_to_rad(12.0) * low, 0.0, 0.0)
		for side in [1.0, -1.0]:
			var suffix := "_l" if side > 0.0 else "_r"
			var lead := 1.0 if side > 0.0 else 0.55
			rotate_joint.call(skeleton, skeleton.find_bone("thigh" + suffix), -deg_to_rad(14.0 * lead) * low, 0.0, 0.0)
			rotate_joint.call(skeleton, skeleton.find_bone("calf" + suffix), deg_to_rad(25.0 * lead) * low, 0.0, 0.0)
			rotate_joint.call(skeleton, skeleton.find_bone("foot" + suffix), -deg_to_rad(10.0) * low, 0.0, 0.0)
			rotate_joint.call(skeleton, skeleton.find_bone("upperarm" + suffix), 0.0, 0.0, -deg_to_rad(35.0) * side * low)
			rotate_joint.call(skeleton, skeleton.find_bone("lowerarm" + suffix), deg_to_rad(12.0) * low, 0.0, 0.0)
		rotate_joint.call(skeleton, skeleton.find_bone("head"), -deg_to_rad(8.0) * low, 0.0, 0.0)
	else:
		# The clip supplies the full roll. Add a compact tuck and open for recovery.
		var tuck := smoothstep(0.04, 0.22, phase) * (1.0 - smoothstep(0.56, 0.83, phase)) * _weight
		var recover := smoothstep(0.68, 0.87, phase) * (1.0 - smoothstep(0.90, 1.0, phase)) * _weight
		rotate_joint.call(skeleton, pelvis, 0.0, 0.0, deg_to_rad(58.0) * tuck)
		rotate_joint.call(skeleton, skeleton.find_bone("spine_01"), deg_to_rad(22.0) * tuck, 0.0, 0.0)
		rotate_joint.call(skeleton, skeleton.find_bone("head"), deg_to_rad(30.0) * tuck, 0.0, 0.0)
		for side in [1.0, -1.0]:
			var suffix := "_l" if side > 0.0 else "_r"
			rotate_joint.call(skeleton, skeleton.find_bone("thigh" + suffix), -deg_to_rad(14.0) * tuck - deg_to_rad(8.0) * recover, 0.0, 0.0)
			rotate_joint.call(skeleton, skeleton.find_bone("calf" + suffix), deg_to_rad(20.0) * tuck + deg_to_rad(12.0) * recover, 0.0, 0.0)
			rotate_joint.call(skeleton, skeleton.find_bone("upperarm" + suffix), deg_to_rad(8.0) * tuck, 0.0, -deg_to_rad(8.0) * side * tuck)
			rotate_joint.call(skeleton, skeleton.find_bone("lowerarm" + suffix), -deg_to_rad(10.0) * tuck, 0.0, 0.0)

	var heights := _contact_heights(skeleton, normal, point)
	if _kind == &"roll" and _adjust_hero_roll(skeleton, rotate_joint, normal, point):
		heights = _contact_heights(skeleton, normal, point)
	if heights.is_empty():
		return 0.0
	var support: float
	if _kind == &"slide":
		support = minf(float(heights.get("belly", INF)), float(heights.get("forearm", INF)))
	else:
		support = minf(float(heights.get("back", INF)), float(heights.get("shoulder", INF)))
		# Allow the feet to take the final recovery without pinning them.
		if phase > 0.65:
			support = lerpf(support, minf(support, float(heights.get("shoe", support))), smoothstep(0.65, 0.90, phase))
	if not is_finite(support):
		return 0.0
	var head_margin := ROLL_HEAD_MARGIN if _kind == &"roll" else CONTACT_MARGIN
	var safety := head_margin - float(heights.get("head", INF))
	var margin := SLIDE_CONTACT_MARGIN if _kind == &"slide" else CONTACT_MARGIN
	var shift := maxf(margin - support, safety)
	if _kind == &"roll" and phase > 0.60:
		# Stop drawing the pelvis down as the shoes approach the recovery.
		shift = lerpf(shift, maxf(shift, 0.0), smoothstep(0.60, 0.80, phase))
	# The modifier writes pelvis height once, in skeleton Y.
	var height_shift := clampf(shift / maxf(normal.y, 0.35),
		-MAX_ROLL_DROP if _kind == &"roll" else -MAX_HEIGHT_ADJUST, MAX_HEIGHT_ADJUST) * _weight
	if _kind == &"roll":
		# Follow the changing support gradually as the shoulder passes underneath.
		# Head clearance remains a hard lower bound on the lift.
		height_shift = move_toward(_height_shift, height_shift,
			(ROLL_DROP_RATE if height_shift < _height_shift else ROLL_LIFT_RATE) * step_delta)
		# The crown approaches the floor early in the roll. Lift in advance
		# so the pelvis can follow the shoulder without a one-frame jump.
		var early_floor := lerpf(-0.12, 0.035, smoothstep(0.0, 0.15, phase))
		early_floor = lerpf(early_floor, -MAX_ROLL_DROP, smoothstep(0.15, 0.28, phase))
		height_shift = maxf(height_shift, early_floor * _weight)
		height_shift = maxf(height_shift, minf(MAX_HEIGHT_ADJUST * _weight,
			safety / maxf(normal.y, 0.35) * _weight))
	var shifted_plane := point - Vector3.UP * height_shift
	_protect_feet(skeleton, normal, shifted_plane)
	if _kind == &"roll":
		_protect_hands(skeleton, normal, shifted_plane)
	var corrected := _contact_heights(skeleton, normal, shifted_plane)
	var shoe_clearance := float(corrected.get("shoe", INF))
	if shoe_clearance < -0.01:
		# A straight leg may be unable to lift its sole farther without moving the pelvis.
		var extra := (-0.005 - shoe_clearance) / maxf(normal.y, 0.35)
		height_shift = minf(height_shift + extra, MAX_HEIGHT_ADJUST * _weight)
		shifted_plane = point - Vector3.UP * height_shift
	if _kind == &"slide":
		_slide_forearms(skeleton, normal, shifted_plane)
	# The support samples alone cannot see a thigh or a fingertip below the
	# plane. Lift only when the final posed extremity needs clearance.
	var region := "thigh" if _kind == &"roll" else "hand"
	var clearance := _sample_clearance(skeleton, _samples.get(region, []), normal, shifted_plane)
	if clearance < EXTREMITY_MARGIN:
		height_shift = minf(height_shift + (EXTREMITY_MARGIN - clearance) / maxf(normal.y, 0.35),
			MAX_HEIGHT_ADJUST * _weight)
	if _kind == &"slide":
		shifted_plane = point - Vector3.UP * height_shift
		# Protect the posed leg surface after the foot and forearm corrections.
		var leg_clearance := minf(
			_sample_clearance(skeleton, _samples.get("slide_thigh", []), normal, shifted_plane),
			_sample_clearance(skeleton, _samples.get("slide_calf", []), normal, shifted_plane))
		if leg_clearance < SLIDE_LEG_MARGIN:
			height_shift = minf(height_shift + (SLIDE_LEG_MARGIN - leg_clearance) / maxf(normal.y, 0.35),
				MAX_HEIGHT_ADJUST * _weight)
	_height_shift = height_shift
	return height_shift


func _adjust_hero_roll(skeleton: Skeleton3D, rotate_joint: Callable, normal: Vector3, plane: Vector3) -> bool:
	# Unfold the torso only as far as needed when the crown would exceed the bounded pelvis lift.
	if _hero_head_bone < 0:
		return false
	var spine := skeleton.find_bone("spine_01")
	if spine < 0:
		return false
	var pose := skeleton.get_bone_global_pose(_hero_head_bone)
	# Keep the crown tucked away before it forces a sudden pelvis lift.
	var target := ROLL_HEAD_MARGIN - 0.035 * _weight
	var clearance := _hero_head_clearance(pose, normal, plane)
	if clearance >= target:
		return false
	var pivot := skeleton.get_bone_global_pose(spine).origin
	var limit := MAX_HERO_ROLL_PITCH * _weight
	var maximum := _hero_head_clearance(_pitched_head(pose, pivot, limit), normal, plane)
	if maximum <= clearance:
		return false
	var pitch := limit
	if maximum >= target:
		var low := 0.0
		for _step in 6:
			var middle := (low + pitch) * 0.5
			if _hero_head_clearance(_pitched_head(pose, pivot, middle), normal, plane) >= target:
				pitch = middle
			else:
				low = middle
	rotate_joint.call(skeleton, spine, -pitch, 0.0, 0.0)
	return true


func _hero_head_clearance(pose: Transform3D, normal: Vector3, plane: Vector3) -> float:
	var local_normal := pose.basis.transposed() * normal
	var support := INF
	for vertex: Vector3 in HERO_HEAD_ENVELOPE:
		support = minf(support, vertex.dot(local_normal))
	return support + (pose.origin - plane).dot(normal)


func _pitched_head(pose: Transform3D, pivot: Vector3, pitch: float) -> Transform3D:
	var rotation := Basis(Vector3.RIGHT, -pitch)
	return Transform3D(rotation * pose.basis, pivot + rotation * (pose.origin - pivot))


func _protect_feet(skeleton: Skeleton3D, normal: Vector3, plane: Vector3) -> void:
	# Lift only soles that would cross the plane. Feet remain free in the roll.
	for suffix in ["_l", "_r"]:
		var upper := skeleton.find_bone("thigh" + suffix)
		var lower := skeleton.find_bone("calf" + suffix)
		var tip := skeleton.find_bone("foot" + suffix)
		if upper < 0 or lower < 0 or tip < 0:
			continue
		var rest := skeleton.get_bone_global_rest(tip)
		var pose := skeleton.get_bone_global_pose(tip)
		var posed_rest := pose * rest.affine_inverse()
		var heel := posed_rest * Vector3(rest.origin.x, 0.0, ChibiPosePreset.SOLE_HEEL_Z)
		var toe := posed_rest * Vector3(rest.origin.x, 0.0, ChibiPosePreset.SOLE_TOE_Z)
		var height := minf((heel - plane).dot(normal), (toe - plane).dot(normal))
		if height >= 0.015:
			continue
		var upper_pose := skeleton.get_bone_global_pose(upper)
		var lower_pose := skeleton.get_bone_global_pose(lower)
		var solved := ShTwoBoneIK.solve_chain(upper_pose, lower_pose, pose,
			pose.origin + normal * (0.015 - height), Vector3.BACK, 0.0)
		ShTwoBoneIK.apply_chain_to_skeleton(skeleton, upper, lower, tip, solved, pose.basis, true)


func _slide_forearms(skeleton: Skeleton3D, normal: Vector3, plane: Vector3) -> void:
	# Reach one forearm toward the support while keeping the opposite arm loose.
	var upper := skeleton.find_bone("upperarm_l")
	var lower := skeleton.find_bone("lowerarm_l")
	var tip := skeleton.find_bone("hand_l")
	if upper < 0 or lower < 0 or tip < 0:
		return
	var a := skeleton.get_bone_global_pose(upper)
	var b := skeleton.get_bone_global_pose(lower)
	var c := skeleton.get_bone_global_pose(tip)
	var height := (c.origin - plane).dot(normal)
	var target := c.origin - normal * maxf(0.0, height + 0.010) * _weight
	var solved := ShTwoBoneIK.solve_chain(a, b, c, target, -normal, 0.0)
	ShTwoBoneIK.apply_chain_to_skeleton(skeleton, upper, lower, tip, solved, c.basis, true)


func _protect_hands(skeleton: Skeleton3D, normal: Vector3, plane: Vector3) -> void:
	# Fold a hand up when the rolling shoulder would otherwise drive it through the floor.
	for suffix in ["_l", "_r"]:
		var upper := skeleton.find_bone("upperarm" + suffix)
		var lower := skeleton.find_bone("lowerarm" + suffix)
		var tip := skeleton.find_bone("hand" + suffix)
		if upper < 0 or lower < 0 or tip < 0:
			continue
		var a := skeleton.get_bone_global_pose(upper)
		var b := skeleton.get_bone_global_pose(lower)
		var c := skeleton.get_bone_global_pose(tip)
		var hand_height := (c.origin - plane).dot(normal)
		var elbow_height := (b.origin - plane).dot(normal)
		# The wrist origin is inside the hand. Allow room for the fingers and
		# the forearm's skin around the elbow as well.
		var lift := maxf(0.0, maxf(0.16 - hand_height, 0.09 - elbow_height))
		if lift <= 0.0:
			continue
		var solved := ShTwoBoneIK.solve_chain(a, b, c, c.origin + normal * lift, normal, 0.0)
		ShTwoBoneIK.apply_chain_to_skeleton(skeleton, upper, lower, tip, solved, c.basis, true)


func _contact_heights(skeleton: Skeleton3D, normal: Vector3, point: Vector3) -> Dictionary:
	var heights := {}
	var poses := {}
	for region in _samples:
		if region == "thigh" or region == "hand" or region.begins_with("slide_"):
			continue
		var lowest := _sample_clearance(skeleton, _samples[region], normal, point, poses)
		if is_finite(lowest):
			heights[region] = lowest
	if _hero_head_bone >= 0:
		var pose := skeleton.get_bone_global_pose(_hero_head_bone)
		heights["head"] = minf(float(heights.get("head", INF)), _hero_head_clearance(pose, normal, point))
	return heights


func _sample_clearance(skeleton: Skeleton3D, samples: Array, normal: Vector3,
		point: Vector3, poses: Dictionary = {}) -> float:
	var lowest := INF
	for sample: Array in samples:
		var posed := Vector3.ZERO
		var total := 0.0
		for influence: Dictionary in sample:
			var bone: int = influence.bone
			if not poses.has(bone):
				poses[bone] = skeleton.get_bone_global_pose(bone)
			var w: float = influence.weight
			posed += ((poses[bone] as Transform3D) * (influence.point as Vector3)) * w
			total += w
		if total > 0.0:
			lowest = minf(lowest, (posed / total - point).dot(normal))
	return lowest


func _bind_contact_samples(skeleton: Skeleton3D) -> void:
	# Rig-local samples from the Revision 21 skinned mesh. Resolve names once.
	var probes := CONTACT_PROBES.duplicate()
	probes.merge(EXTREMITY_PROBES)
	probes.merge(SLIDE_LEG_PROBES)
	for region in probes:
		var samples: Array = []
		for sample: Array in probes[region]:
			var influences: Array = []
			for entry: Array in sample:
				var bone := skeleton.find_bone(String(entry[0]))
				if bone >= 0:
					influences.append({"bone": bone, "point": Vector3(entry[1], entry[2], entry[3]), "weight": entry[4]})
			if not influences.is_empty():
				samples.append(influences)
		if not samples.is_empty():
			_samples[region] = samples

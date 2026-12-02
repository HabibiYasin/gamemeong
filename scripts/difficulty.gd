extends RefCounted

enum Mode { EASY, MEDIUM, HARD }

const NAMES := ["Easy", "Medium", "Hard"]
const ENEMY_SPEEDS := [1.0, 2.0, 2.0]


static func current(tree: SceneTree) -> int:
	var previous := Mode.MEDIUM if tree.get_meta(&"medium_mode", false) else Mode.EASY
	return clampi(tree.get_meta(&"difficulty_mode", previous), Mode.EASY, Mode.HARD)

class_name QuaterniusScale
extends RefCounted
## Shared scale for Quaternius Ultimate Nature Pack assets.
## Used by TerrainDetails (in-game) and nature_pack_test_scene (dev tools).
## Ensures identical display in both.
## Common world-space reduction, also applied to the billboard dimensions.
const SIZE_FACTOR: float = 2.0 / 3.0
const ASSET_SCALE: float = 6.0 * SIZE_FACTOR

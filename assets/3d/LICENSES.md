# 3D Asset & Theme Provenance & Licenses — Chess Conquest 3v3

**Last Updated:** 2026-12-22

All 3D assets used in Chess Conquest 3v3 are 100% royalty-free (Original project-generated or CC0 Public Domain). No paid, commercial-restricted, Non-Commercial (NC), or Share-Alike (SA) third-party models or textures are used.

---

## 1. Original Project-Generated 3D Theme Boards (`assets/3d/themes/`)

Generated from scratch inside this repository via Blender Python (`tools/blender/build_theme_variants.py`) with 100% procedural Cycles PBR shaders baked into self-contained `.glb` files:

| Asset File | Theme ID | License | Generator Script |
| :--- | :--- | :--- | :--- |
| `assets/3d/themes/royal_gold_board.glb` | `royal_gold` | Original (Project-Owned, Royalty-Free) | `tools/blender/build_theme_variants.py` |
| `assets/3d/themes/veined_marble_board.glb` | `veined_marble` | Original (Project-Owned, Royalty-Free) | `tools/blender/build_theme_variants.py` |
| `assets/3d/themes/classic_walnut_board.glb` | `classic_walnut` | Original (Project-Owned, Royalty-Free) | `tools/blender/build_theme_variants.py` |
| `assets/3d/themes/crystal_glass_board.glb` | `crystal_glass` | Original (Project-Owned, Royalty-Free) | `tools/blender/build_theme_variants.py` |
| `assets/3d/themes/sculpted_baroque/sculpted_baroque_board.glb` | `sculpted_baroque` | Original (Project-Owned, Royalty-Free) | `tools/blender/build_baroque_theme.py` |
| `assets/3d/themes/sculpted_baroque/{pawn,rook,knight,bishop,queen,king}.glb` | `sculpted_baroque` (6 Pieces) | Original (Project-Owned, Royalty-Free) | `tools/blender/build_baroque_theme.py` |

## 2. Original Project-Generated Base Arena & Metrics (`assets/3d/arena/`)

| Asset File | License | Generator Script |
| :--- | :--- | :--- |
| `assets/3d/arena/royal_arena_board.glb` | Original (Project-Owned, Royalty-Free) | `tools/blender/build_royal_arena.py` |
| `assets/3d/arena/arena_metrics.json` | Original (Project-Owned, Royalty-Free) | `tools/blender/build_royal_arena.py` |

## 3. CC0 Public Domain Base Assets (`assets/3d/pieces/`, `assets/3d/env/`, `assets/3d/textures/`)

- **Staunton Chess Pieces (`pawn.glb`, `rook.glb`, `knight.glb`, `bishop.glb`, `queen.glb`, `king.glb`):** Poly Haven — CC0 1.0 Universal (Public Domain).
- **Studio Environment HDRI (`studio_small_09_1k.hdr`):** Poly Haven — CC0 1.0 Universal (Public Domain).
- **Base Surface Textures (`marble_dark_*`, `marble_light_*`, `walnut_*`):** Poly Haven — CC0 1.0 Universal (Public Domain).

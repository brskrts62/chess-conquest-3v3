# LoreConquest — Asset & Third-Party Licenses (`v3.1.0`)

All assets bundled in LoreConquest are 100% royalty-free and safe for commercial & open distribution: either **SIL Open Font License 1.1**, **CC0 1.0 Universal (Public Domain)**, or **original project-authored code/vectors/procedural audio**. No paid, NC (Non-Commercial), or SA (Share-Alike) third-party assets are included.

---

## 1. Typography — SIL Open Font License 1.1 (`assets/fonts/`)

| File | Family | Weight | Author / Project | Version | License |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `assets/fonts/STIXTwoText-Bold.otf` | STIX Two Text | Bold | The STIX Fonts Project Authors (`https://github.com/stipub/stixfonts`) | 2.13b171 | SIL OFL 1.1 |
| `assets/fonts/STIXTwoText-SemiBold.otf` | STIX Two Text | SemiBold | The STIX Fonts Project Authors (`https://github.com/stipub/stixfonts`) | 2.13b171 | SIL OFL 1.1 |
| `assets/fonts/Inter-Regular.ttf` | Inter | Regular | The Inter Project Authors / Rasmus Andersson (`https://github.com/rsms/inter`) | 4.1 | SIL OFL 1.1 |
| `assets/fonts/Inter-SemiBold.ttf` | Inter | SemiBold | The Inter Project Authors / Rasmus Andersson (`https://github.com/rsms/inter`) | 4.1 | SIL OFL 1.1 |
| `assets/fonts/Inter-Bold.ttf` | Inter | Bold | The Inter Project Authors / Rasmus Andersson (`https://github.com/rsms/inter`) | 4.1 | SIL OFL 1.1 |

All five font files have verified 100% glyph coverage for Turkish (`ğ, ş, ı, İ, ö, ü, ç, Ğ, Ş, Ö, Ü, Ç`) and Russian Cyrillic (`А–Я, а–я, Ё, ё`).

### SIL Open Font License 1.1 Summary Notice
Permission is hereby granted, free of charge, to any person obtaining a copy of the Font Software, to use, study, copy, merge, embed, modify, redistribute, and sell modified and unmodified copies of the Font Software, subject to the conditions of the SIL Open Font License, Version 1.1 (`https://openfontlicense.org`). The fonts are provided "AS IS", without warranty of any kind.

---

## 2. Original Heraldic SVG Icons (`assets/icons/`)

All 14 minimalist monochrome antique-gold vector icons (`24×24 viewBox`) were authored from scratch inside this repository specifically for LoreConquest:

- **Chess Piece Crests (5):** `piece_knight.svg`, `piece_rook.svg`, `piece_bishop.svg`, `piece_queen.svg`, `piece_pawn.svg`
- **Knowledge Category Emblems (6):** `cat_history.svg`, `cat_geography.svg`, `cat_science.svg`, `cat_culture.svg`, `cat_sports.svg`, `cat_chess.svg`
- **Tactical Tool Slot Symbols (3):** `tool_strike.svg`, `tool_shield.svg`, `tool_insight.svg`
- **Brand Emblem & Minimal UI Controls (10, `v3.0.4`):** `loreconquest_emblem.svg`, `settings.svg`, `flip_board.svg`, `volume_on.svg`, `volume_off.svg`, `fullscreen.svg`, `close.svg`, `bot.svg`, `globe.svg`, `key.svg`
- **Editorial HTML/CSS/JS Web Portal (`web_portal/`, `v3.1.0`):** `index.html`, `portal.css`, `portal.js` — 100% original project-authored markup, styles, scripts, and geometric SVG chess pieces. Reuses local SIL OFL 1.1 fonts (`assets/fonts/`) and original SVG crests (`assets/icons/`).
- **Procedural Atmospheric Shader (`assets/shaders/`):** `cinematic_overlay.gdshader` (WebGL-safe subtle grain & radial vignette)

**License:** Original Project Assets (All Rights Reserved / Internal).

---

## 5. Original Trivia Question Bank & Supabase Schema (`data/questions_sample.json`, `supabase/`)

All 1,257 live-duel General Knowledge questions (Turkish, English, Russian) authored via `tools/question_data/*.py` and exported to `supabase/seed_questions.sql` consist exclusively of **original, public-domain encyclopedic factual knowledge** (history, geography, science & technology, culture/art/literature, sports, and numeric estimation). No copyrighted trivia packs or third-party question texts are copied or redistributed.

**License:** Original compilation of public-domain facts (Project-Owned, Royalty-Free).

---

## 3. Original Procedural UI Ornaments & Controls (`scripts/ui/`)

All panel surfaces, antique brass corner filigree, diamond dividers (`── ◆ ──`), faceted Sapphire/Ruby King Armor diamonds (`DiamondHpControl`), vertical Lichess-style dominance bar (`MomentumBar`), tile-corner engraved category marks, and vector piece silhouettes (`ChessPieceIcons`) are procedurally drawn at runtime via Godot `CanvasItem._draw()` with zero external image dependencies.

**License:** Original (Project-Owned, Royalty-Free).

---

## 5. Original Trivia Question Bank & Supabase Schema (`data/questions_sample.json`, `supabase/`)

All 1,257 live-duel General Knowledge questions (Turkish, English, Russian) authored via `tools/question_data/*.py` and exported to `supabase/seed_questions.sql` consist exclusively of **original, public-domain encyclopedic factual knowledge** (history, geography, science & technology, culture/art/literature, sports, and numeric estimation). No copyrighted trivia packs or third-party question texts are copied or redistributed.

**License:** Original compilation of public-domain facts (Project-Owned, Royalty-Free).

---

## 4. 3D Theme Boards, Arena & Base Models (`assets/3d/`)

Detailed per-file provenance is maintained in [`assets/3d/LICENSES.md`](assets/3d/LICENSES.md):

- **5 Original Procedural Blender PBR Themes (`assets/3d/themes/`):**
  `royal_gold`, `veined_marble`, `classic_walnut`, `crystal_glass`, `sculpted_baroque` — Original (Project-Owned, Royalty-Free), generated via `tools/blender/build_theme_variants.py` and `tools/blender/build_baroque_theme.py`.
- **Base Arena (`assets/3d/arena/`):**
  `royal_arena_board.glb`, `arena_metrics.json` — Original (Project-Owned, Royalty-Free), generated via `tools/blender/build_royal_arena.py`.
- **CC0 Public Domain 3D Assets (`assets/3d/pieces/`, `assets/3d/env/`, `assets/3d/textures/`):**
  Staunton chess piece meshes, `studio_small_09_1k.hdr`, and base marble/walnut PBR textures sourced from Poly Haven — **CC0 1.0 Universal (Public Domain)**.

---

## 5. Procedural Material-Aware Audio Engine (`scripts/audio/sfx_manager.gd`)

All sound effects — including theme-reactive material acoustics for wood (`classic_walnut`), marble (`veined_marble`), glass (`crystal_glass`), and obsidian (`royal_gold` / `sculpted_baroque`) — are synthesized in memory as 16-bit mono PCM `AudioStreamWAV` streams. Zero external audio samples are used.

**License:** Original (Project-Owned, Royalty-Free).

---

## 5. Original Trivia Question Bank & Supabase Schema (`data/questions_sample.json`, `supabase/`)

All 1,257 live-duel General Knowledge questions (Turkish, English, Russian) authored via `tools/question_data/*.py` and exported to `supabase/seed_questions.sql` consist exclusively of **original, public-domain encyclopedic factual knowledge** (history, geography, science & technology, culture/art/literature, sports, and numeric estimation). No copyrighted trivia packs or third-party question texts are copied or redistributed.

**License:** Original compilation of public-domain facts (Project-Owned, Royalty-Free).

---

## 6. Trivia & Chess Tactics Bank (`data/questions_sample.json`)

The multilingual (`TR / EN / RU`) question bank comprises original project-authored general knowledge questions (History, Geography, Science, Culture, Sports) and standard chess mate-in-1 / tactical positions in FEN notation (public domain / CC0 tactical motifs).

**License:** Original / CC0 Public Domain (Royalty-Free).

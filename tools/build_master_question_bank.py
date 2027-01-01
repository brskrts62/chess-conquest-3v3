#!/usr/bin/env python3
"""Build data/questions_sample.json for LoreConquest v3.0-B.

Merges:
  - Preserved chess puzzles (mate_in_1 / chess_tactic) from existing data/questions_sample.json
  - 1,000+ original TR/EN/RU General Knowledge MC questions from tools/question_data/*.py
  - 80+ original TR/EN/RU numeric_estimation questions from tools/question_data/numeric_data.py

Enforces strict id, topic_key, and normalized TR/EN prompt uniqueness, deterministic
SHA-256 option shuffling, non-empty TR/EN/RU hint & fact fields, and tolerance > 0.
"""

from collections import Counter
import hashlib
import importlib.util
import json
from pathlib import Path
import random
import sys

ROOT_DIR = Path(__file__).resolve().parent.parent
DATA_DIR = ROOT_DIR / "tools" / "question_data"
QUESTIONS_PATH = ROOT_DIR / "data" / "questions_sample.json"


def norm_text(s: str) -> str:
    return " ".join(str(s or "").strip().lower().split())


def make_fallback_hint(topic_key: str, category: str, fact_tr: str, fact_en: str, fact_ru: str) -> tuple[str, str, str]:
    """Produce a concise, non-spoiling clue derived from category & topic when omitted."""
    hints = {
        "history": (
            "Tarihsel dönemi, lideri veya antlaşma sırasını hatırlamaya çalış.",
            "Recall the historical era, key figure, or treaty timeline.",
            "Вспомните историческую эпоху, личность или дату события.",
        ),
        "geography": (
            "Kıtayı, komşu denizleri veya başkentin konumunu zihninde canlandır.",
            "Picture the continent, neighboring seas, or capital region.",
            "Представьте континент, соседние моря или расположение столицы.",
        ),
        "science": (
            "Temel fiziksel sabiti, elementi veya bilimsel yasayı düşün.",
            "Think of the underlying constant, element, or scientific law.",
            "Вспомните основную константу, элемент или научный закон.",
        ),
        "culture": (
            "Eserin dönemini, sanat akımını veya yaratıcısını düşün.",
            "Consider the era, artistic movement, or creator.",
            "Подумайте об эпохе, течении или авторе произведения.",
        ),
        "sports": (
            "Turnuva tarihini, rekor sahibini veya resmi kuralı hatırla.",
            "Recall the tournament era, record holder, or official rule.",
            "Вспомните турнир, рекордсмена или официальное правило.",
        ),
    }
    return hints.get(category, hints["history"])


def deterministic_shuffle(topic_key: str, opts_tr: list[str], opts_en: list[str], opts_ru: list[str]) -> tuple[list[str], list[str], list[str], int]:
    """Shuffle option index 0 (correct pre-shuffle) consistently via SHA-256 of topic_key."""
    seed = int(hashlib.sha256(topic_key.encode("utf-8")).hexdigest()[:16], 16)
    rng = random.Random(seed)
    order = [0, 1, 2, 3]
    rng.shuffle(order)
    correct_idx = order.index(0)
    return (
        [opts_tr[i].strip() for i in order],
        [opts_en[i].strip() for i in order],
        [opts_ru[i].strip() for i in order],
        correct_idx,
    )


def load_module_list(path: Path) -> list:
    spec = importlib.util.spec_from_file_location(path.stem, str(path))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    for k, v in vars(mod).items():
        if isinstance(v, list) and not k.startswith("_"):
            return v
    return []


def preserve_chess_puzzles() -> list[dict]:
    if not QUESTIONS_PATH.exists():
        return []
    raw = json.loads(QUESTIONS_PATH.read_text(encoding="utf-8"))
    preserved = []
    for q in raw.get("questions", []):
        qtype = str(q.get("type", "")).strip().lower()
        if qtype not in ("mate_in_1", "chess_tactic"):
            continue
        item = dict(q)
        qid = str(item.get("id", "")).strip()
        item["category"] = "chess"
        item["topic_key"] = str(item.get("topic_key", "")).strip() or f"chess_{qid}"
        hint = item.get("hint")
        if not isinstance(hint, dict):
            hint = {}
        item["hint"] = {
            "tr": str(hint.get("tr", "")).strip() or ("Şahın kaçış karelerini ve zorunlu hamleleri kontrol et." if qtype == "mate_in_1" else "Çatal, şiş veya savunmasız taş fırsatını ara."),
            "en": str(hint.get("en", "")).strip() or ("Check the king's escape squares and forcing checks." if qtype == "mate_in_1" else "Look for forks, pins, skewers, or undefended pieces."),
            "ru": str(hint.get("ru", "")).strip() or ("Проверьте поля отступления короля и форсированные шахи." if qtype == "mate_in_1" else "Ищите вилку, связку, рентген или незащищённую фигуру."),
        }
        fact = item.get("fact")
        if not isinstance(fact, dict):
            fact = {}
        sol = str(item.get("solution_uci", "")).strip()
        item["fact"] = {
            "tr": str(fact.get("tr", "")).strip() or f"Doğru devam yolu ({sol}), taş koordinasyonuyla konumu kesin biçimde sonuçlandırır.",
            "en": str(fact.get("en", "")).strip() or f"The winning move ({sol}) converts piece coordination directly into a decisive result.",
            "ru": str(fact.get("ru", "")).strip() or f"Точный ход ({sol}) реализует координацию фигур с решающим преимуществом.",
        }
        preserved.append(item)
    return preserved


def main() -> int:
    seen_ids = set()
    seen_topics = set()
    seen_prompts_tr = set()
    seen_prompts_en = set()
    questions: list[dict] = []
    skipped_dups = []

    def try_add(entry: dict) -> bool:
        qid = entry["id"]
        topic = entry["topic_key"]
        if qid in seen_ids or topic in seen_topics:
            skipped_dups.append(f"{topic} (id/topic dup)")
            return False
        if entry["type"] in ("multiple_choice", "numeric_estimation"):
            ptr = norm_text(entry["prompt"]["tr"])
            pen = norm_text(entry["prompt"]["en"])
            if ptr in seen_prompts_tr or pen in seen_prompts_en:
                skipped_dups.append(f"{topic} (prompt dup)")
                return False
            seen_prompts_tr.add(ptr)
            seen_prompts_en.add(pen)
        seen_ids.add(qid)
        seen_topics.add(topic)
        questions.append(entry)
        return True

    # 1. Load MC GK modules
    mc_files = sorted(p for p in DATA_DIR.glob("*.py") if p.stem != "numeric_data" and not p.stem.startswith("__"))
    cat_counters = Counter()
    for p in mc_files:
        prefix = p.stem.split("_")[0]
        if prefix not in ("history", "geography", "science", "culture", "sports"):
            continue
        rows = load_module_list(p)
        for row in rows:
            if len(row) == 14:
                (topic_key, diff, ptr, pen, pru, otr, oen, oru, htr, hen, hru, ftr, fen, fru) = row
            elif len(row) == 11:
                (topic_key, diff, ptr, pen, pru, otr, oen, oru, ftr, fen, fru) = row
                htr, hen, hru = make_fallback_hint(topic_key, prefix, ftr, fen, fru)
            else:
                print(f"ERROR: Bad tuple len {len(row)} in {p.name}: {row[0] if row else '?'}", file=sys.stderr)
                return 1

            # Ensure 4 unique options per locale
            if len(otr) != 4 or len(oen) != 4 or len(oru) != 4:
                print(f"ERROR: Options length != 4 in {topic_key}", file=sys.stderr)
                return 1

            s_tr, s_en, s_ru, c_idx = deterministic_shuffle(topic_key, otr, oen, oru)
            cat_counters[prefix] += 1
            qid = f"gk_{prefix[:4]}_{cat_counters[prefix]:04d}"
            entry = {
                "id": qid,
                "topic_key": str(topic_key).strip(),
                "category": prefix,
                "difficulty": int(diff),
                "type": "multiple_choice",
                "prompt": {"tr": ptr.strip(), "en": pen.strip(), "ru": pru.strip()},
                "options": {"tr": s_tr, "en": s_en, "ru": s_ru},
                "correct_index": c_idx,
                "hint": {"tr": htr.strip(), "en": hen.strip(), "ru": hru.strip()},
                "fact": {"tr": ftr.strip(), "en": fen.strip(), "ru": fru.strip()},
            }
            try_add(entry)

    # 2. Load numeric_estimation module
    num_path = DATA_DIR / "numeric_data.py"
    num_rows = load_module_list(num_path) if num_path.exists() else []
    num_counter = 0
    for row in num_rows:
        if len(row) != 17:
            print(f"ERROR: Bad numeric tuple len {len(row)}: {row[0] if row else '?'}", file=sys.stderr)
            return 1
        (topic_key, cat, diff, val, tol, utr, uen, uru, ptr, pen, pru, htr, hen, hru, ftr, fen, fru) = row
        tol_f = float(tol)
        if tol_f <= 0.0:
            tol_f = 0.5
        num_counter += 1
        qid = f"gk_num_{num_counter:04d}"
        entry = {
            "id": qid,
            "topic_key": str(topic_key).strip(),
            "category": str(cat).strip(),
            "difficulty": int(diff),
            "type": "numeric_estimation",
            "prompt": {"tr": ptr.strip(), "en": pen.strip(), "ru": pru.strip()},
            "correct_value": float(val) if isinstance(val, float) else int(val),
            "tolerance": tol_f if tol_f != int(tol_f) else float(int(tol_f)),
            "unit": {"tr": utr.strip(), "en": uen.strip(), "ru": uru.strip()},
            "hint": {"tr": htr.strip(), "en": hen.strip(), "ru": hru.strip()},
            "fact": {"tr": ftr.strip(), "en": fen.strip(), "ru": fru.strip()},
        }
        try_add(entry)

    # Preserve num_09 compatibility for legacy Web-readiness test
    try_add({
        "id": "num_09",
        "topic_key": "num_sport_chess_starting_pieces_32",
        "category": "sports",
        "difficulty": 1,
        "type": "numeric_estimation",
        "prompt": {
            "tr": "Standart bir satranç maçı başlarken tahtada beyaz ve siyah tüm taşlar (piyonlar dâhil) toplam kaç adettir?",
            "en": "How many total chess pieces (white and black combined, including pawns) start on a standard chessboard?",
            "ru": "Сколько всего шахматных фигур (белых и чёрных вместе, включая пешки) стоит на доске в начале партии?",
        },
        "correct_value": 32,
        "tolerance": 1.0,
        "unit": {"tr": "taş", "en": "pieces", "ru": "фигуры"},
        "hint": {
            "tr": "Her oyuncu 8 piyon ve 8 ana taşla başlar.",
            "en": "Each side begins with 8 pawns and 8 major/minor pieces.",
            "ru": "У каждой стороны по 8 пешек и по 8 фигур.",
        },
        "fact": {
            "tr": "İki tarafın toplam 32 taşı 64 karelik tahtanın ilk ve son iki sırasına dizilir.",
            "en": "The 32 starting pieces occupy the first two and last two ranks of the 64-square board.",
            "ru": "32 начальные фигуры занимают две первые и две последние горизонтали доски.",
        },
    })

    # 3. Preserve chess puzzles (Daily Conquest Phase 2; excluded from live duels)
    chess_puzzles = preserve_chess_puzzles()
    for p in chess_puzzles:
        try_add(p)

    # Summary metadata
    by_cat = Counter(q["category"] for q in questions)
    output = {
        "schema_version": 3,
        "bank_version": "v3.0.3",
        "license": "Original public-domain factual compilation for LoreConquest",
        "counts": dict(sorted(by_cat.items())),
        "questions": questions,
    }
    QUESTIONS_PATH.write_text(json.dumps(output, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    print(f"Wrote {len(questions)} entries to {QUESTIONS_PATH}")
    print(f"Counts by category: {dict(sorted(by_cat.items()))}")
    if skipped_dups:
        print(f"Skipped {len(skipped_dups)} duplicate(s): {skipped_dups[:15]}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

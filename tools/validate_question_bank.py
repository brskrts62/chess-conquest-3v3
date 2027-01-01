#!/usr/bin/env python3
"""Validate data/questions_sample.json for v3.0-B integrity and topic uniqueness."""

from collections import Counter
import json
from pathlib import Path
import sys

ROOT_DIR = Path(__file__).resolve().parent.parent
QUESTIONS_PATH = ROOT_DIR / "data" / "questions_sample.json"
LOCALES = ("tr", "en", "ru")
GK_CATEGORIES = {"history", "geography", "science", "culture", "sports"}
VALID_CATEGORIES = GK_CATEGORIES | {"chess"}
VALID_TYPES = {"multiple_choice", "numeric_estimation", "mate_in_1", "chess_tactic"}

BOILERPLATE_FACTS = {
    "Satrançta merkez kontrolü ve taş koordinasyonu, taktik fırsatların temelini oluşturur.",
    "Coğrafi konum ve iklim, tarih boyunca ticaret yollarını ve yerleşimleri belirlemiştir.",
    "Bilimsel keşifler, gözlem ve deneylerin birbirinin üzerine inşa edilmesiyle ilerler.",
    "Tarihsel olayların kronolojisi, uygarlıkların birbirini nasıl etkilediğini anlamamızı sağlar.",
    "Sanat ve edebiyat eserleri, üretildikleri dönemin düşünsel dünyasını günümüze taşır.",
    "Uluslararası turnuvalar, strateji ile fiziksel dayanıklılığı aynı sahada buluşturur.",
}


def norm_text(s: str) -> str:
    return " ".join(str(s or "").strip().lower().split())


def main() -> int:
    if not QUESTIONS_PATH.exists():
        print(f"ERROR: Missing {QUESTIONS_PATH}", file=sys.stderr)
        return 1

    data = json.loads(QUESTIONS_PATH.read_text(encoding="utf-8"))
    questions = data.get("questions", [])
    if not isinstance(questions, list) or not questions:
        print("ERROR: questions array is empty or invalid", file=sys.stderr)
        return 1

    errors = []
    seen_ids = set()
    seen_topics = set()
    seen_prompts_tr = set()
    seen_prompts_en = set()

    gk_by_cat = Counter()
    by_type = Counter()
    by_diff = Counter()
    gk_count = 0
    gk_num_count = 0
    mate_count = 0
    tactic_count = 0

    for idx, q in enumerate(questions):
        qid = str(q.get("id", "")).strip()
        topic = str(q.get("topic_key", "")).strip()
        cat = str(q.get("category", "")).strip().lower()
        qtype = str(q.get("type", "")).strip().lower()
        diff = q.get("difficulty")

        if not qid:
            errors.append(f"[{idx}] Missing id")
        elif qid in seen_ids:
            errors.append(f"[{idx}] Duplicate id: {qid}")
        seen_ids.add(qid)

        if not topic:
            errors.append(f"[{qid}] Missing topic_key")
        elif topic in seen_topics:
            errors.append(f"[{qid}] Duplicate topic_key: {topic}")
        seen_topics.add(topic)

        if cat not in VALID_CATEGORIES:
            errors.append(f"[{qid}] Invalid category: {cat}")
        if qtype not in VALID_TYPES:
            errors.append(f"[{qid}] Invalid type: {qtype}")
        if diff not in (1, 2, 3):
            errors.append(f"[{qid}] Invalid difficulty: {diff}")

        by_type[qtype] += 1
        by_diff[diff] += 1

        prompt = q.get("prompt", {})
        hint = q.get("hint", {})
        fact = q.get("fact", {})
        for loc in LOCALES:
            if not isinstance(prompt, dict) or not str(prompt.get(loc, "")).strip():
                errors.append(f"[{qid}] Missing prompt.{loc}")
            if not isinstance(hint, dict) or not str(hint.get(loc, "")).strip():
                errors.append(f"[{qid}] Missing hint.{loc}")
            if not isinstance(fact, dict) or not str(fact.get(loc, "")).strip():
                errors.append(f"[{qid}] Missing fact.{loc}")
            elif str(fact.get(loc, "")).strip() in BOILERPLATE_FACTS:
                errors.append(f"[{qid}] Boilerplate fact.{loc}")

        if qtype in ("multiple_choice", "numeric_estimation") and isinstance(prompt, dict):
            ptr = norm_text(prompt.get("tr", ""))
            pen = norm_text(prompt.get("en", ""))
            if ptr in seen_prompts_tr:
                errors.append(f"[{qid}] Duplicate normalized TR prompt: {ptr[:60]}")
            seen_prompts_tr.add(ptr)
            if pen in seen_prompts_en:
                errors.append(f"[{qid}] Duplicate normalized EN prompt: {pen[:60]}")
            seen_prompts_en.add(pen)

        if qtype == "multiple_choice":
            c_idx = q.get("correct_index")
            if not isinstance(c_idx, int) or c_idx < 0 or c_idx > 3:
                errors.append(f"[{qid}] Invalid correct_index: {c_idx}")
            opts = q.get("options", {})
            for loc in LOCALES:
                arr = opts.get(loc, []) if isinstance(opts, dict) else []
                if not isinstance(arr, list) or len(arr) != 4:
                    errors.append(f"[{qid}] options.{loc} must have 4 entries")
                    continue
                cleaned = [norm_text(x) for x in arr]
                if any(not x for x in cleaned) or len(set(cleaned)) != 4:
                    errors.append(f"[{qid}] options.{loc} contains empty or duplicate options: {arr}")
        elif qtype == "numeric_estimation":
            val = q.get("correct_value")
            tol = q.get("tolerance")
            if not isinstance(val, (int, float)) or isinstance(val, bool):
                errors.append(f"[{qid}] Invalid correct_value: {val}")
            if not isinstance(tol, (int, float)) or isinstance(tol, bool) or tol <= 0:
                errors.append(f"[{qid}] Invalid tolerance: {tol}")
            unit = q.get("unit", {})
            for loc in LOCALES:
                if not isinstance(unit, dict) or not str(unit.get(loc, "")).strip():
                    errors.append(f"[{qid}] Missing unit.{loc}")
            if cat in GK_CATEGORIES:
                gk_num_count += 1
        elif qtype == "mate_in_1":
            mate_count += 1
            if not str(q.get("fen", "")).strip() or not str(q.get("solution_uci", "")).strip():
                errors.append(f"[{qid}] Missing fen/solution_uci")
        elif qtype == "chess_tactic":
            tactic_count += 1
            if not str(q.get("fen", "")).strip() or not str(q.get("solution_uci", "")).strip():
                errors.append(f"[{qid}] Missing fen/solution_uci")

        if cat in GK_CATEGORIES and qtype in ("multiple_choice", "numeric_estimation"):
            gk_count += 1
            gk_by_cat[cat] += 1

    # Minimum count assertions
    if gk_count < 1000:
        errors.append(f"Need >= 1000 GK questions, got {gk_count}")
    if gk_by_cat["history"] < 195:
        errors.append(f"Need >= 195 history GK questions, got {gk_by_cat['history']}")
    if gk_by_cat["geography"] < 195:
        errors.append(f"Need >= 195 geography GK questions, got {gk_by_cat['geography']}")
    if gk_by_cat["science"] < 195:
        errors.append(f"Need >= 195 science GK questions, got {gk_by_cat['science']}")
    if gk_by_cat["culture"] < 195:
        errors.append(f"Need >= 195 culture GK questions, got {gk_by_cat['culture']}")
    if gk_by_cat["sports"] < 135:
        errors.append(f"Need >= 135 sports GK questions, got {gk_by_cat['sports']}")
    if gk_num_count < 80:
        errors.append(f"Need >= 80 GK numeric_estimation questions, got {gk_num_count}")
    if mate_count < 45:
        errors.append(f"Need >= 45 preserved mate_in_1 puzzles, got {mate_count}")
    if tactic_count < 20:
        errors.append(f"Need >= 20 preserved chess_tactic puzzles, got {tactic_count}")

    print("=== Question Bank Validation Report ===")
    print(f"Total entries       : {len(questions)}")
    print(f"GK live duel pool   : {gk_count} (numeric: {gk_num_count})")
    print(f"GK by category      : {dict(sorted(gk_by_cat.items()))}")
    print(f"By type             : {dict(sorted(by_type.items()))}")
    print(f"By difficulty       : {dict(sorted(by_diff.items()))}")
    print(f"Unique IDs          : {len(seen_ids)}")
    print(f"Unique topic_keys   : {len(seen_topics)}")

    if errors:
        print(f"\nFAIL: {len(errors)} validation error(s):", file=sys.stderr)
        for e in errors[:50]:
            print(f"  - {e}", file=sys.stderr)
        if len(errors) > 50:
            print(f"  ... and {len(errors) - 50} more", file=sys.stderr)
        return 1

    print("\nPASS: Question bank satisfies all v3.0-B integrity & uniqueness checks.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

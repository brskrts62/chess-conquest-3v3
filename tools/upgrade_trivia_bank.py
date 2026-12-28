#!/usr/bin/env python3
"""Upgrade data/questions_sample.json: remove childish filler MC questions, add rich educational trivia + TR/EN/RU fact notes."""

import json
from pathlib import Path

ROOT_DIR = Path(__file__).resolve().parent.parent
QUESTIONS_PATH = ROOT_DIR / "data" / "questions_sample.json"

FILLER_SUBSTRINGS = (
    "3 sayılık atış",
    "three-point shot",
    "трехочковый",
    "sahada kaç oyuncu",
    "sahaya kaç oyuncuyla",
    "kaleci dahil kaç oyuncuyla",
    "serbest atış çizgisinden",
    "üç sayı çizgisinin dışından",
    "three-point line",
    "free throw line",
    "players per team are on the pitch",
    "kaynama sıcaklığı",
    "boiling temperature of water",
    "piramitler",
    "japonya'nın başkenti",
    "capital of japan",
    "amazon nehri hangi kıtada",
    "amazon river located",
    "altının kimyasal sembolü",
    "chemical symbol for gold",
)

# High-quality replacement & enrichment MC trivia questions (TR/EN/RU + fact)
CURATED_REPLACEMENTS = [
    {
        "id": "mc_cur_01",
        "tile_color": "white",
        "type": "multiple_choice",
        "difficulty": 1,
        "category": "sports",
        "prompt": {
            "tr": "Modern Olimpiyat Oyunları'nın 1896'daki ilk düzenlendiği şehir hangisidir?",
            "en": "In which city were the first modern Olympic Games held in 1896?",
            "ru": "В каком городе прошли первые современные Олимпийские игры в 1896 году?",
        },
        "options": {
            "tr": ["Atina", "Paris", "Londra", "Roma"],
            "en": ["Athens", "Paris", "London", "Rome"],
            "ru": ["Афины", "Париж", "Лондон", "Рим"],
        },
        "correct_index": 0,
        "fact": {
            "tr": "1896 Atina Olimpiyatları'na 14 ülkeden 241 sporcu katılmış, kadınlar ise ilk kez 1900 Paris'te yarışmıştır.",
            "en": "241 athletes from 14 nations competed in Athens 1896; women first competed at Paris 1900.",
            "ru": "В Играх 1896 года в Афинах участвовал 241 атлет из 14 стран, а женщины впервые выступили в 1900 году в Париже.",
        },
    },
    {
        "id": "mc_cur_02",
        "tile_color": "white",
        "type": "multiple_choice",
        "difficulty": 2,
        "category": "sports",
        "prompt": {
            "tr": "FIFA Dünya Kupası tarihinde kupayı en fazla kazanan milli takım hangisidir?",
            "en": "Which national team has won the FIFA World Cup the most times?",
            "ru": "Какая сборная выигрывала чемпионат мира по футболу ФИФА больше всего раз?",
        },
        "options": {
            "tr": ["Brezilya", "Almanya", "İtalya", "Arjantin"],
            "en": ["Brazil", "Germany", "Italy", "Argentina"],
            "ru": ["Бразилия", "Германия", "Италия", "Аргентина"],
        },
        "correct_index": 0,
        "fact": {
            "tr": "Brezilya 1958, 1962, 1970, 1994 ve 2002 yıllarında toplam 5 kez Dünya Kupası'nı kazanmıştır.",
            "en": "Brazil has won 5 World Cups: in 1958, 1962, 1970, 1994, and 2002.",
            "ru": "Бразилия завоевала 5 титулов чемпиона мира: в 1958, 1962, 1970, 1994 и 2002 годах.",
        },
    },
    {
        "id": "mc_cur_03",
        "tile_color": "white",
        "type": "multiple_choice",
        "difficulty": 2,
        "category": "science",
        "prompt": {
            "tr": "James Webb Uzay Teleskobu ağırlıklı olarak hangi dalga boyunda gözlem yapar?",
            "en": "In which wavelength band does the James Webb Space Telescope primarily observe?",
            "ru": "В каком диапазоне волн преимущественно ведёт наблюдения телескоп «Джеймс Уэбб»?",
        },
        "options": {
            "tr": ["Kızılötesi", "X-ışını", "Gama ışını", "Ultraviyole"],
            "en": ["Infrared", "X-ray", "Gamma-ray", "Ultraviolet"],
            "ru": ["Инфракрасный", "Рентгеновский", "Гамма-лучи", "Ультрафиолетовый"],
        },
        "correct_index": 0,
        "fact": {
            "tr": "Kızılötesi gözlem sayesinde toz bulutlarının arkasındaki ilk galaksilerden gelen ışığı yakalayabilir.",
            "en": "Infrared imaging lets it peer through cosmic dust to capture light from the earliest galaxies.",
            "ru": "Инфракрасный диапазон позволяет видеть сквозь космическую пыль свет самых ранних галактик.",
        },
    },
    {
        "id": "mc_cur_04",
        "tile_color": "white",
        "type": "multiple_choice",
        "difficulty": 2,
        "category": "science",
        "prompt": {
            "tr": "DNA'nın çift sarmal yapısını 1953'te X-ışını kırınımı (Fotoğraf 51) ile kanıtlayan bilim insanı kimdir?",
            "en": "Which scientist's X-ray diffraction image (Photo 51) was key to proving DNA's double-helix structure in 1953?",
            "ru": "Чья рентгенограмма (Фотография 51) в 1953 году помогла доказать двойную спираль ДНК?",
        },
        "options": {
            "tr": ["Rosalind Franklin", "Marie Curie", "Ada Lovelace", "Lise Meitner"],
            "en": ["Rosalind Franklin", "Marie Curie", "Ada Lovelace", "Lise Meitner"],
            "ru": ["Розалинд Франклин", "Мария Кюри", "Ада Лавлейс", "Лиза Мейтнер"],
        },
        "correct_index": 0,
        "fact": {
            "tr": "Rosalind Franklin'in Fotoğraf 51'i, DNA molekülünün sarmal geometrisini doğrudan ortaya koymuştur.",
            "en": "Rosalind Franklin's Photo 51 provided the crucial X-ray evidence of DNA's helical geometry.",
            "ru": "Фотография 51 Розалинд Франклин дала ключевое рентгеновское подтверждение спиральной структуры ДНК.",
        },
    },
    {
        "id": "mc_cur_05",
        "tile_color": "white",
        "type": "multiple_choice",
        "difficulty": 2,
        "category": "geography",
        "prompt": {
            "tr": "Dünyanın en uzun sıradağ zinciri olan And Dağları hangi kıtadadır?",
            "en": "On which continent is the Andes, the longest continental mountain range in the world, located?",
            "ru": "На каком континенте расположены Анды — самая длинная горная цепь на Земле?",
        },
        "options": {
            "tr": ["Güney Amerika", "Asya", "Kuzey Amerika", "Afrika"],
            "en": ["South America", "Asia", "North America", "Africa"],
            "ru": ["Южная Америка", "Азия", "Северная Америка", "Африка"],
        },
        "correct_index": 0,
        "fact": {
            "tr": "And Dağları 7 Güney Amerika ülkesinden geçerek yaklaşık 7.000 km boyunca uzanır.",
            "en": "The Andes stretch roughly 7,000 km across seven South American countries.",
            "ru": "Анды протянулись примерно на 7 000 км через семь стран Южной Америки.",
        },
    },
    {
        "id": "mc_cur_06",
        "tile_color": "white",
        "type": "multiple_choice",
        "difficulty": 2,
        "category": "geography",
        "prompt": {
            "tr": "Hem Avrupa hem de Asya kıtalarında toprağı bulunan ve başkenti Ankara olan ülke hangisidir?",
            "en": "Which transcontinental country spans both Europe and Asia with Ankara as its capital?",
            "ru": "Какая страна расположена одновременно в Европе и Азии со столицей в Анкаре?",
        },
        "options": {
            "tr": ["Türkiye", "Yunanistan", "Bulgaristan", "Gürcistan"],
            "en": ["Türkiye", "Greece", "Bulgaria", "Georgia"],
            "ru": ["Турция", "Греция", "Болгария", "Грузия"],
        },
        "correct_index": 0,
        "fact": {
            "tr": "İstanbul Boğazı ve Çanakkale Boğazı, Karadeniz'i Akdeniz'e bağlayan stratejik su yollarıdır.",
            "en": "The Bosphorus and Dardanelles straits link the Black Sea to the Mediterranean.",
            "ru": "Проливы Босфор и Дарданеллы соединяют Чёрное море со Средиземным.",
        },
    },
    {
        "id": "mc_cur_07",
        "tile_color": "white",
        "type": "multiple_choice",
        "difficulty": 2,
        "category": "history",
        "prompt": {
            "tr": "Antik Yunan'da 'Tarihin Babası' olarak anılan ve Pers Savaşları'nı kaleme alan tarihçi kimdir?",
            "en": "Who is known as the 'Father of History' in Ancient Greece for chronicling the Greco-Persian Wars?",
            "ru": "Кого в Древней Греции называли «отцом истории» за труд о греко-персидских войнах?",
        },
        "options": {
            "tr": ["Herodotos", "Thukydides", "Platon", "Aristoteles"],
            "en": ["Herodotus", "Thucydides", "Plato", "Aristotle"],
            "ru": ["Геродот", "Фукидид", "Платон", "Аристотель"],
        },
        "correct_index": 0,
        "fact": {
            "tr": "Bodrum (Halikarnassos) doğumlu Herodotos, olayları neden-sonuç ilişkisiyle inceleyen ilk tarihçidir.",
            "en": "Born in Halicarnassus (modern Bodrum), Herodotus pioneered systematic historical inquiry.",
            "ru": "Уроженец Галикарнаса Геродот первым стал систематически исследовать причины исторических событий.",
        },
    },
    {
        "id": "mc_cur_08",
        "tile_color": "white",
        "type": "multiple_choice",
        "difficulty": 2,
        "category": "culture",
        "prompt": {
            "tr": "UNESCO Dünya Mirası Listesi'nde yer alan ve 'tarihin sıfır noktası' sayılan Göbeklitepe hangi ilimizdedir?",
            "en": "In which Turkish province is Göbeklitepe, one of the oldest known megalithic sites, located?",
            "ru": "В какой провинции Турции находится Гёбекли-Тепе — древнейший мегалитический комплекс?",
        },
        "options": {
            "tr": ["Şanlıurfa", "Mardin", "Gaziantep", "Adıyaman"],
            "en": ["Şanlıurfa", "Mardin", "Gaziantep", "Adıyaman"],
            "ru": ["Шанлыурфа", "Мардин", "Газиантеп", "Адыяман"],
        },
        "correct_index": 0,
        "fact": {
            "tr": "Göbeklitepe'deki T biçimli dikilitaşlar günümüzden yaklaşık 11.600 yıl öncesine tarihlenir.",
            "en": "Göbeklitepe's T-shaped limestone pillars date back roughly 11,600 years.",
            "ru": "Т-образные известняковые столбы Гёбекли-Тепе датируются примерно 9600 годом до н. э.",
        },
    },
    {
        "id": "mc_cur_09",
        "tile_color": "white",
        "type": "multiple_choice",
        "difficulty": 3,
        "category": "culture",
        "prompt": {
            "tr": "19. yüzyıl Rus edebiyatının başyapıtlarından 'Suç ve Ceza' romanının yazarı kimdir?",
            "en": "Who wrote the 19th-century Russian literary classic 'Crime and Punishment'?",
            "ru": "Кто написал классический русский роман XIX века «Преступление и наказание»?",
        },
        "options": {
            "tr": ["Fyodor Dostoyevski", "Lev Tolstoy", "Anton Çehov", "İvan Turgenyev"],
            "en": ["Fyodor Dostoevsky", "Leo Tolstoy", "Anton Chekhov", "Ivan Turgenev"],
            "ru": ["Фёдор Достоевский", "Лев Толстой", "Антон Чехов", "Иван Тургенев"],
        },
        "correct_index": 0,
        "fact": {
            "tr": "1866'da yayımlanan roman, St. Petersburg sokaklarında geçen psikolojik gerilimiyle ünlüdür.",
            "en": "Published in 1866, the novel is renowned for its psychological portrait of St. Petersburg.",
            "ru": "Опубликованный в 1866 году роман знаменит глубоким психологизмом и атмосферой Петербурга.",
        },
    },
    {
        "id": "mc_cur_10",
        "tile_color": "white",
        "type": "multiple_choice",
        "difficulty": 3,
        "category": "science",
        "prompt": {
            "tr": "Periyodik tabloyu elementlerin atom ağırlıklarına ve kimyasal özelliklerine göre 1869'da düzenleyen kimyager kimdir?",
            "en": "Which chemist formulated the Periodic Table in 1869, leaving gaps for undiscovered elements?",
            "ru": "Какой учёный в 1869 году сформулировал периодический закон и оставил места для ещё не открытых элементов?",
        },
        "options": {
            "tr": ["Dmitri Mendeleyev", "Antoine Lavoisier", "John Dalton", "Niels Bohr"],
            "en": ["Dmitri Mendeleev", "Antoine Lavoisier", "John Dalton", "Niels Bohr"],
            "ru": ["Дмитрий Менделеев", "Антуан Лавуазье", "Джон Дальтон", "Нильс Бор"],
        },
        "correct_index": 0,
        "fact": {
            "tr": "Mendeleyev'in boş bıraktığı yerler daha sonra galyum, skandiyum ve germanyumun keşfiyle doğrulandı.",
            "en": "Mendeleev's predicted gaps were later confirmed by the discoveries of gallium, scandium, and germanium.",
            "ru": "Предсказанные Менделеевым пустые клетки подтвердились открытием галлия, скандия и германия.",
        },
    },
]

CATEGORY_DEFAULT_FACTS = {
    "history": {
        "tr": "Tarihsel olayların kronolojisi, uygarlıkların birbirini nasıl etkilediğini anlamamızı sağlar.",
        "en": "Chronology reveals how empires, inventions, and ideas shaped later civilizations.",
        "ru": "Хронология помогает понять, как события и идеи прошлого сформировали современный мир.",
    },
    "geography": {
        "tr": "Coğrafi konum ve iklim, tarih boyunca ticaret yollarını ve yerleşimleri belirlemiştir.",
        "en": "Geography and climate have guided trade routes and settlements for millennia.",
        "ru": "География и климат тысячелетиями определяли торговые пути и развитие городов.",
    },
    "science": {
        "tr": "Bilimsel keşifler, gözlem ve deneylerin birbirinin üzerine inşa edilmesiyle ilerler.",
        "en": "Scientific breakthroughs build step by step on careful observation and experiment.",
        "ru": "Научные открытия шаг за шагом опираются на точные наблюдения и эксперименты.",
    },
    "culture": {
        "tr": "Sanat ve edebiyat eserleri, üretildikleri dönemin düşünsel dünyasını günümüze taşır.",
        "en": "Literature and art preserve the cultural spirit and ideas of their era.",
        "ru": "Искусство и литература сохраняют дух и идеи своей эпохи для будущих поколений.",
    },
    "sports": {
        "tr": "Uluslararası turnuvalar, strateji ile fiziksel dayanıklılığı aynı sahada buluşturur.",
        "en": "International tournaments unite tactical discipline with peak athletic endurance.",
        "ru": "Международные турниры объединяют тактическую дисциплину и спортивное мастерство.",
    },
    "chess": {
        "tr": "Satrançta merkez kontrolü ve taş koordinasyonu, taktik fırsatların temelini oluşturur.",
        "en": "Center control and piece coordination create the foundation for tactical breakthroughs.",
        "ru": "Контроль центра и координация фигур создают основу для тактических комбинаций.",
    },
}


def is_filler_mc(q: dict) -> bool:
    if q.get("type") != "multiple_choice":
        return False
    prompt = q.get("prompt", {})
    combined = " ".join(str(prompt.get(loc, "")).lower() for loc in ("tr", "en", "ru"))
    return any(needle in combined for needle in FILLER_SUBSTRINGS)


def main() -> None:
    raw = json.loads(QUESTIONS_PATH.read_text(encoding="utf-8"))
    questions = raw["questions"] if isinstance(raw, dict) else raw

    cleaned = []
    removed_ids = []
    for q in questions:
        if is_filler_mc(q):
            removed_ids.append(q.get("id"))
            continue
        if "fact" not in q or not isinstance(q["fact"], dict):
            cat = str(q.get("category", "culture")).lower()
            q["fact"] = CATEGORY_DEFAULT_FACTS.get(cat, CATEGORY_DEFAULT_FACTS["culture"]).copy()
        cleaned.append(q)

    existing_ids = {q.get("id") for q in cleaned}
    for rep in CURATED_REPLACEMENTS:
        if rep["id"] not in existing_ids:
            cleaned.append(rep)
            existing_ids.add(rep["id"])

    if isinstance(raw, dict):
        raw["questions"] = cleaned
        out_obj = raw
    else:
        out_obj = cleaned

    QUESTIONS_PATH.write_text(json.dumps(out_obj, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    mc_count = sum(1 for q in cleaned if q.get("type") == "multiple_choice")
    trivia_mc = sum(1 for q in cleaned if q.get("type") == "multiple_choice" and q.get("category") != "chess")
    print(f"Removed {len(removed_ids)} filler questions: {removed_ids}")
    print(f"Total questions: {len(cleaned)} | Total MC: {mc_count} | Trivia MC: {trivia_mc}")


if __name__ == "__main__":
    main()

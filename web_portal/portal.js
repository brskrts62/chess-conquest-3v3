/* LoreConquest v3.1.3 — Grand Archive & Strategy Museum Portal Logic */
(function () {
  "use strict";

  const STORAGE_KEYS = {
    theme: "lc_museum_theme",
    lang: "lc_portal_lang",
    nick: "lc_portal_nick",
  };

  const THEMES = {
    obsidian: {
      metaBg: "#08090C",
      lineRgb: "198, 161, 91",
      secondaryRgb: "239, 234, 224",
      moteRgb: "223, 192, 128",
      spotRgb: "198, 161, 91",
      alphaBoost: 1.0,
    },
    alexandria: {
      metaBg: "#110D0A",
      lineRgb: "216, 181, 116",
      secondaryRgb: "242, 232, 213",
      moteRgb: "234, 201, 142",
      spotRgb: "216, 181, 116",
      alphaBoost: 1.08,
    },
    alabaster: {
      metaBg: "#F3EEE4",
      lineRgb: "140, 106, 48",
      secondaryRgb: "24, 23, 20",
      moteRgb: "140, 106, 48",
      spotRgb: "140, 106, 48",
      alphaBoost: 1.15,
    },
    verdigris: {
      metaBg: "#091210",
      lineRgb: "194, 162, 104",
      secondaryRgb: "143, 163, 156",
      moteRgb: "194, 162, 104",
      spotRgb: "102, 148, 134",
      alphaBoost: 1.06,
    },
    porphyry: {
      metaBg: "#130B0E",
      lineRgb: "207, 169, 104",
      secondaryRgb: "166, 146, 152",
      moteRgb: "226, 191, 132",
      spotRgb: "152, 76, 98",
      alphaBoost: 1.08,
    },
  };

  const I18N = {
    tr: {
      page_title: "LoreConquest v3.1.3 — Büyük Arşiv & Strateji Müzesi",
      nav_arena: "Arena",
      nav_exhibit: "Canlı Önizleme",
      nav_doctrines: "Doktrinler",
      theme_obsidian: "Obsidyen Müze",
      theme_alexandria: "İskenderiye Arşivi",
      theme_alabaster: "Alabaster Mermer",
      theme_verdigris: "Patina Bronz",
      theme_porphyry: "İmparatorluk Porfiri",
      nick_default: "Oyuncu",
      nick_label: "Takma Ad",
      nick_placeholder: "Oyuncu",
      nick_save: "Kaydet",
      nick_hint: "Lobi ve 3D arena eşleşmelerinde görünür.",
      hero_eyebrow: "FIDE SATRANÇ  ·  BİLGİ DÜELLOSU  ·  ZAMAN AÇIK ARTIRMASI",
      hero_title: "Hamlelerinle Kuşat. Bilginle Fethet.",
      hero_subtitle: "32 taşlı saf FIDE satrançta her taş yeme hamlesi bir genel kültür düellosudur — 1.330+ özgün soru, kurulumsuz.",
      tc_blitz_tier: "BLITZ",
      tc_blitz_note: "Keskin tempo · 12 sn düello",
      tc_rapid_tier: "RAPID",
      tc_rapid_note: "Önerilen · 15 sn düello",
      tc_classic_tier: "KLASİK",
      tc_classic_note: "Derin strateji · 20 sn düello",
      monolith_start: "Başlat",
      mode_local: "Botla Oyna",
      mode_public: "Genel Lobi",
      mode_private: "Özel Oda",
      cta_enter_arena: "3D Arenaya Gir",
      exhibit_kicker: "BÜYÜK ARŞİV SERGİSİ",
      exhibit_title: "Oyun Nasıl İşler?",
      exhibit_lead: "Üç özgün mekaniği arenaya girmeden hemen burada deneyimle.",
      exhibit_1_label: "I · SAF FIDE SATRANÇ",
      exhibit_1_text: "Taş hareketleri %100 klasik FIDE kurallarıdır; sakin hamleler kesintisiz akar, taktik hata bedel öder.",
      exhibit_1_tags: "32 Taş · Rok · En Passant · Terfi",
      exhibit_2_label: "II · CANLI BİLGİ DÜELLOSU",
      exhibit_2_rule: "Saldıran bilirse taşı kesin yutar; savunan rakibi şaşırtırsa +5 sn kazanır.",
      exhibit_3_label: "III · ZAMAN AÇIK ARTIRMASI",
      exhibit_3_text: "Kritik karelerde saatinden gizli saniye teklifi ver; risk ve zaman yönetimi satrancın ayrılmaz parçasıdır.",
      auction_target_label: "Kale · Vezir · Merkez 4 Kare",
      auction_slider_label: "Teklif süresi",
      auction_stakes: "{bid} sn teklif: Savunma Önceliği satın al — yanlış bilirsen teklif rakibin saatine akar.",
      auction_stakes_zero: "0 sn teklif: Saatinden risk almazsın; eşit teklifte öncelik sırası korunur.",
      duel_verdict_correct: "Doğru — Saldıran taşı kesin yutar.",
      duel_verdict_wrong: "Yanlış — Savunan direndi ve +5 sn kazandı.",
      doctrines_kicker: "5 × 3 MÜHÜR KOLEKSİYONU",
      doctrines_title: "Komutan Doktrinleri",
      doctrines_lead: "Her doktrin FIDE kurallarını bozmadan yalnızca Bilgi Düellosu temposunu ve stratejik riskini şekillendirir.",
      doc_launch: "Bu Doktrinle Oyna",
      footer_mid: "1.330+ Özgün Soru · FIDE 32 · 3D WebGL",
      footer_right: "Özgün Varlıklar & SIL OFL Fontlar",
      arena_exit: "← Portal",
      arena_loading: "3D WebGL arenası hazırlanıyor...",
      doc_knight_name: "Taktikçi",
      doc_knight_piece: "At",
      doc_bishop_name: "Analist",
      doc_bishop_piece: "Fil",
      doc_rook_name: "Stratejist",
      doc_rook_piece: "Kale",
      doc_queen_name: "Şampiyon",
      doc_queen_piece: "Vezir",
      doc_pawn_name: "Fırsatçı",
      doc_pawn_piece: "Piyon",
    },
    en: {
      page_title: "LoreConquest v3.1.3 — Grand Archive & Strategy Museum",
      nav_arena: "Arena",
      nav_exhibit: "Live Exhibit",
      nav_doctrines: "Doctrines",
      theme_obsidian: "Obsidian Museum",
      theme_alexandria: "Alexandria Archive",
      theme_alabaster: "Alabaster Marble",
      theme_verdigris: "Verdigris Bronze",
      theme_porphyry: "Imperial Porphyry",
      nick_default: "Player",
      nick_label: "Nickname",
      nick_placeholder: "Player",
      nick_save: "Save",
      nick_hint: "Shown in lobbies and 3D arena matches.",
      hero_eyebrow: "FIDE CHESS  ·  KNOWLEDGE DUEL  ·  TIME AUCTION",
      hero_title: "Command the Board. Conquer with Knowledge.",
      hero_subtitle: "In pure 32-piece FIDE chess, every capture launches a live trivia duel — 1,330+ original questions, no install.",
      tc_blitz_tier: "BLITZ",
      tc_blitz_note: "Sharp tempo · 12s duel",
      tc_rapid_tier: "RAPID",
      tc_rapid_note: "Recommended · 15s duel",
      tc_classic_tier: "CLASSIC",
      tc_classic_note: "Deep strategy · 20s duel",
      monolith_start: "Launch",
      mode_local: "Play vs Bot",
      mode_public: "Public Lobby",
      mode_private: "Private Room",
      cta_enter_arena: "Enter 3D Arena",
      exhibit_kicker: "GRAND ARCHIVE EXHIBIT",
      exhibit_title: "How It Plays",
      exhibit_lead: "Experience three signature mechanics right here before stepping into the arena.",
      exhibit_1_label: "I · PURE FIDE CHESS",
      exhibit_1_text: "Piece movement is 100% classic FIDE; quiet moves flow uninterrupted, and tactical blunders cost dearly.",
      exhibit_1_tags: "32 Pieces · Castling · En Passant · Promotion",
      exhibit_2_label: "II · LIVE KNOWLEDGE DUEL",
      exhibit_2_rule: "If the attacker answers right, the capture is guaranteed; a successful defense awards +5s.",
      exhibit_3_label: "III · TIME AUCTION",
      exhibit_3_text: "Bid secret seconds from your clock on critical squares; risk and time management live at the core.",
      auction_target_label: "Rook · Queen · Center 4 Squares",
      auction_slider_label: "Bid duration",
      auction_stakes: "{bid}s bid: Buy Defense Priority — miss the question and your bid flows to your opponent's clock.",
      auction_stakes_zero: "0s bid: Zero clock risk; tied bids preserve default priority.",
      duel_verdict_correct: "Correct — Attacker captures the piece.",
      duel_verdict_wrong: "Incorrect — Defense held and earned +5s.",
      doctrines_kicker: "5 × 3 SEAL COLLECTION",
      doctrines_title: "Commander Doctrines",
      doctrines_lead: "Each doctrine shapes duel tempo and strategic risk without ever bending FIDE chess rules.",
      doc_launch: "Play This Doctrine",
      footer_mid: "1,330+ Original Questions · FIDE 32 · 3D WebGL",
      footer_right: "Original Assets & SIL OFL Fonts",
      arena_exit: "← Portal",
      arena_loading: "Preparing 3D WebGL arena...",
      doc_knight_name: "Tactician",
      doc_knight_piece: "Knight",
      doc_bishop_name: "Analyst",
      doc_bishop_piece: "Bishop",
      doc_rook_name: "Strategist",
      doc_rook_piece: "Rook",
      doc_queen_name: "Champion",
      doc_queen_piece: "Queen",
      doc_pawn_name: "Opportunist",
      doc_pawn_piece: "Pawn",
    },
    ru: {
      page_title: "LoreConquest v3.1.3 — Великий Архив и Музей Стратегии",
      nav_arena: "Арена",
      nav_exhibit: "Экспонат",
      nav_doctrines: "Доктрины",
      theme_obsidian: "Обсидиановый музей",
      theme_alexandria: "Архив Александрии",
      theme_alabaster: "Алебастровый мрамор",
      theme_verdigris: "Патинированная бронза",
      theme_porphyry: "Императорский порфир",
      nick_default: "Игрок",
      nick_label: "Никнейм",
      nick_placeholder: "Игрок",
      nick_save: "Сохранить",
      nick_hint: "Отображается в лобби и 3D арене.",
      hero_eyebrow: "ШАХМАТЫ ФИДЕ  ·  ДУЭЛЬ ЗНАНИЙ  ·  АУКЦИОН ВРЕМЕНИ",
      hero_title: "Владей доской. Побеждай знанием.",
      hero_subtitle: "В чистых шахматах ФИДЕ (32 фигуры) каждое взятие запускает дуэль эрудиции — 1 330+ вопросов, без установки.",
      tc_blitz_tier: "БЛИЦ",
      tc_blitz_note: "Острый темп · 12 с дуэль",
      tc_rapid_tier: "РАПИД",
      tc_rapid_note: "Рекомендуем · 15 с дуэль",
      tc_classic_tier: "КЛАССИКА",
      tc_classic_note: "Глубокая игра · 20 с дуэль",
      monolith_start: "Начать",
      mode_local: "Игра с ботом",
      mode_public: "Общее лобби",
      mode_private: "Своя комната",
      cta_enter_arena: "Войти в 3D Арену",
      exhibit_kicker: "ЭКСПОЗИЦИЯ ВЕЛИКОГО АРХИВА",
      exhibit_title: "Как устроена игра?",
      exhibit_lead: "Испытайте три ключевые механики прямо здесь перед входом на арену.",
      exhibit_1_label: "I · ЧИСТЫЕ ШАХМАТЫ ФИДЕ",
      exhibit_1_text: "Движение фигур на 100% соответствует правилам ФИДЕ; тихие ходы идут мгновенно, ошибки стоят дорого.",
      exhibit_1_tags: "32 фигуры · Рокировка · На проходе · Превращение",
      exhibit_2_label: "II · ЖИВАЯ ДУЭЛЬ ЗНАНИЙ",
      exhibit_2_rule: "Если атакующий отвечает верно — взятие неизбежно; защита приносит +5 с.",
      exhibit_3_label: "III · АУКЦИОН ВРЕМЕНИ",
      exhibit_3_text: "На ключевых клетках делайте скрытую ставку секундами с часов — риск и темп решают исход.",
      auction_target_label: "Ладья · Ферзь · Центр (4 клетки)",
      auction_slider_label: "Ставка времени",
      auction_stakes: "Ставка {bid} с: приоритет защиты — при ошибке секунды уйдут на часы соперника.",
      auction_stakes_zero: "Ставка 0 с: без риска для часов; при равенстве приоритет сохраняется.",
      duel_verdict_correct: "Верно — атакующий забирает фигуру.",
      duel_verdict_wrong: "Неверно — защита устояла (+5 с).",
      doctrines_kicker: "КОЛЛЕКЦИЯ ПЕЧАТЕЙ 5 × 3",
      doctrines_title: "Доктрины командира",
      doctrines_lead: "Каждая доктрина задаёт темп дуэлей и уровень риска без нарушения правил ФИДЕ.",
      doc_launch: "Играть этой доктриной",
      footer_mid: "1 330+ вопросов · ФИДЕ 32 · 3D WebGL",
      footer_right: "Оригинальные ассеты и шрифты SIL OFL",
      arena_exit: "← Портал",
      arena_loading: "Подготовка 3D WebGL арены...",
      doc_knight_name: "Тактик",
      doc_knight_piece: "Конь",
      doc_bishop_name: "Аналитик",
      doc_bishop_piece: "Слон",
      doc_rook_name: "Стратег",
      doc_rook_piece: "Ладья",
      doc_queen_name: "Чемпион",
      doc_queen_piece: "Ферзь",
      doc_pawn_name: "Оппортунист",
      doc_pawn_piece: "Пешка",
    },
  };

  const DOCTRINES = [
    {
      id: "knight",
      icon: "assets/icons/piece_knight.svg",
      nameKey: "doc_knight_name",
      pieceKey: "doc_knight_piece",
      philosophy: {
        tr: "Hızlı saldırı ve rakip saatine sürekli baskı kurma sanatı.",
        en: "The art of swift strikes and relentless pressure on the opponent's clock.",
        ru: "Искусство быстрых атак и постоянного давления на часы соперника.",
      },
      seals: {
        tr: ["Soru Değiş", "Tempo Baskı (-4s)", "Saat Yağması (+12s)"],
        en: ["Swap Question", "Tempo Cut (-4s)", "Clock Plunder (12s)"],
        ru: ["Смена вопроса", "Прессинг (-4с)", "Кража времени (12с)"],
      },
    },
    {
      id: "bishop",
      icon: "assets/icons/piece_bishop.svg",
      nameKey: "doc_bishop_name",
      pieceKey: "doc_bishop_piece",
      philosophy: {
        tr: "Bilgi alanını okuyup belirsizliği hassas ipuçlarıyla kesme.",
        en: "Reading the domain and slicing uncertainty with surgical insight.",
        ru: "Точный расчёт и отсечение лишнего через контекст и подсказки.",
      },
      seals: {
        tr: ["50:50 Ele", "Bağlam İpucu", "Alan Değiş"],
        en: ["50:50 Split", "Context Hint", "Domain Shift"],
        ru: ["50:50 Отсев", "Подсказка", "Смена темы"],
      },
    },
    {
      id: "rook",
      icon: "assets/icons/piece_rook.svg",
      nameKey: "doc_rook_name",
      pieceKey: "doc_rook_piece",
      philosophy: {
        tr: "Sabırlı zaman kalkanı ve kritik karelerde sarsılmaz savunma.",
        en: "Patient clock fortification and unbreakable defense on key squares.",
        ru: "Терпеливая защита и надёжный щит времени на ключевых полях.",
      },
      seals: {
        tr: ["Ek Süre (+6s)", "Demir Savunma", "Kalkan Mührü"],
        en: ["Extra Time (+6s)", "Iron Defense", "Shield Seal"],
        ru: ["+6 секунд", "Железная защита", "Щит печати"],
      },
    },
    {
      id: "queen",
      icon: "assets/icons/piece_queen.svg",
      nameKey: "doc_queen_name",
      pieceKey: "doc_queen_piece",
      philosophy: {
        tr: "Yüksek risk, yüksek zorluk ve tahtanın tamamında inisiyatif.",
        en: "High risk, escalated difficulty, and initiative across the board.",
        ru: "Высокий риск, усиление сложности и инициатива по всей доске.",
      },
      seals: {
        tr: ["Vezir Gambiti", "Zorluk Artır (T3)", "Alan İradesi"],
        en: ["Queen's Gambit", "Escalate T3", "Domain Will"],
        ru: ["Ферзевый гамбит", "Усиление (Ур. 3)", "Воля темы"],
      },
    },
    {
      id: "pawn",
      icon: "assets/icons/piece_pawn.svg",
      nameKey: "doc_pawn_name",
      pieceKey: "doc_pawn_piece",
      philosophy: {
        tr: "Beklenmedik anlarda karşı darbe ve rakibin mührünü susturma.",
        en: "Timed counter-strikes and silencing the opponent's active crest.",
        ru: "Точечные контрудары и подавление активных печатей соперника.",
      },
      seals: {
        tr: ["Çift Tercih", "Karşı Darbe", "Susturma"],
        en: ["Double Choice", "Counter-Strike", "Silence"],
        ru: ["Двойной выбор", "Контрудар", "Молчание"],
      },
    },
  ];

  // 4 Curated Original Trivia Questions for Museum Exhibit II
  const EXHIBIT_QUESTIONS = [
    {
      category: { tr: "ASTRONOMİ & BİLİM", en: "ASTRONOMY & SCIENCE", ru: "АСТРОНОМИЯ И НАУКА" },
      question: {
        tr: "Antik Yunan'da gök cisimlerinin konumunu hesaplamak için kullanılan pirinç çarklı aygıt hangisidir?",
        en: "Which brass-wheeled ancient Greek instrument was used to calculate celestial positions?",
        ru: "Какой древнегреческий латунный прибор служил для расчёта положения небесных тел?",
      },
      options: {
        tr: ["Usturlap (Astrolab)", "Barometre", "Sismograf", "Higrometre"],
        en: ["Astrolabe", "Barometer", "Seismograph", "Hygrometer"],
        ru: ["Астролябия", "Барометр", "Сейсмограф", "Гигрометр"],
      },
      correct: 0,
      fact: {
        tr: "Usturlap, yüzyıllar boyunca astronomların enlem, saat ve yıldız yüksekliği ölçmesinde başucu aracı oldu.",
        en: "For centuries, the astrolabe guided astronomers in measuring latitude, time, and star altitude.",
        ru: "Веками астролябия помогала астрономам определять широту, время и высоту светил.",
      },
    },
    {
      category: { tr: "TARİH & ARŞİV", en: "HISTORY & ARCHIVE", ru: "ИСТОРИЯ И АРХИВ" },
      question: {
        tr: "Antik dünyanın en ünlü kütüphanesi hangi liman kentinde kurulmuştur?",
        en: "In which ancient port city was the most famous library of antiquity founded?",
        ru: "В каком портовом городе античности была основана знаменитая библиотека?",
      },
      options: {
        tr: ["Kartaca", "İskenderiye", "Babil", "Efes"],
        en: ["Carthage", "Alexandria", "Babylon", "Ephesus"],
        ru: ["Карфаген", "Александрия", "Вавилон", "Эфес"],
      },
      correct: 1,
      fact: {
        tr: "MÖ 3. yüzyılda kurulan İskenderiye Kütüphanesi yüz binlerce papirüs tomarını tek çatı altında toplamayı hedefledi.",
        en: "Founded in the 3rd century BCE, the Library of Alexandria aimed to gather hundreds of thousands of scrolls.",
        ru: "Основанная в III веке до н. э., Александрийская библиотека стремилась собрать сотни тысяч свитков.",
      },
    },
    {
      category: { tr: "COĞRAFYA", en: "GEOGRAPHY", ru: "ГЕОГРАФИЯ" },
      question: {
        tr: "Hem Asya hem de Avrupa kıtalarında toprağı bulunan ve iki boğazı birleştiren deniz hangisidir?",
        en: "Which inland sea separates two straits while bridging the Asian and European shores?",
        ru: "Какое внутреннее море связывает два пролива между Азией и Европой?",
      },
      options: {
        tr: ["Kızıldeniz", "Marmara Denizi", "Baltık Denizi", "Adriyatik Denizi"],
        en: ["Red Sea", "Sea of Marmara", "Baltic Sea", "Adriatic Sea"],
        ru: ["Красное море", "Мраморное море", "Балтийское море", "Адриатическое море"],
      },
      correct: 1,
      fact: {
        tr: "Marmara Denizi, İstanbul ve Çanakkale boğazları üzerinden Karadeniz ile Ege'yi birbirine bağlar.",
        en: "The Sea of Marmara links the Black Sea and the Aegean through the Bosphorus and Dardanelles.",
        ru: "Мраморное море соединяет Чёрное и Эгейское моря через Босфор и Дарданеллы.",
      },
    },
    {
      category: { tr: "SANAT & MİMARİ", en: "ART & ARCHITECTURE", ru: "ИСКУССТВО И АРХИТЕКТУРА" },
      question: {
        tr: "Rönesans resminde derinlik ve drama yaratmak için güçlü ışık-gölge karşıtlığına ne ad verilir?",
        en: "What Italian term describes dramatic light-and-shadow contrast used to sculpt depth in Renaissance art?",
        ru: "Какой термин обозначает резкий контраст света и тени для объёма в живописи Возрождения?",
      },
      options: {
        tr: ["Fresk", "Chiaroscuro", "Mozaik", "Gravür"],
        en: ["Fresco", "Chiaroscuro", "Mosaic", "Engraving"],
        ru: ["Фреска", "Кьяроскуро", "Мозаика", "Гравюра"],
      },
      correct: 1,
      fact: {
        tr: "İtalyanca 'açık-koyu' anlamına gelen chiaroscuro, Caravaggio ve Rembrandt gibi ustaların imzasıdır.",
        en: "Meaning 'light-dark' in Italian, chiaroscuro became the signature of masters like Caravaggio and Rembrandt.",
        ru: "Буквально означая «светотень», кьяроскуро стало визитной карточкой Караваджо и Рембрандта.",
      },
    },
  ];

  const state = {
    theme: "obsidian",
    lang: "tr",
    nick: "",
    tc: "rapid",
    mode: "local",
    doctrine: "knight",
    duelIdx: 0,
    duelPicked: null,
    auctionBid: 10,
    arenaOpen: false,
  };

  function safeGet(key, fallback) {
    try {
      const val = window.localStorage.getItem(key);
      return val !== null && val !== "" ? val : fallback;
    } catch (_e) {
      return fallback;
    }
  }

  function safeSet(key, val) {
    try {
      window.localStorage.setItem(key, val);
    } catch (_e) {
      // ignore storage errors
    }
  }

  function sanitizeNick(raw) {
    return String(raw || "").trim().replace(/[<>"'`]/g, "").slice(0, 24);
  }

  function t(key) {
    const dict = I18N[state.lang] || I18N.tr;
    return dict[key] !== undefined ? dict[key] : (I18N.tr[key] || key);
  }

  /* --- Theme / Museum Atmosphere --- */
  function applyTheme(themeId) {
    const id = THEMES[themeId] ? themeId : "obsidian";
    state.theme = id;
    safeSet(STORAGE_KEYS.theme, id);
    if (document.documentElement) {
      document.documentElement.setAttribute("data-theme", id);
      if (document.documentElement.dataset) {
        document.documentElement.dataset.theme = id;
      }
    }
    if (document.body && document.body.classList) {
      document.body.classList.remove("theme-obsidian", "theme-alexandria", "theme-alabaster");
      document.body.classList.add(`theme-${id}`);
    }

    const metaTheme = document.getElementById("meta-theme-color");
    if (metaTheme) metaTheme.setAttribute("content", THEMES[id].metaBg);

    document.querySelectorAll("[data-theme-btn]").forEach((btn) => {
      const active = btn.getAttribute("data-theme-btn") === id;
      btn.classList.toggle("is-active", active);
      btn.setAttribute("aria-pressed", active ? "true" : "false");
    });

    if (museumCanvasController) {
      try {
        if (typeof museumCanvasController.redrawNow === "function") {
          museumCanvasController.redrawNow();
        } else if (typeof museumCanvasController.redrawIfStatic === "function") {
          museumCanvasController.redrawIfStatic();
        }
      } catch (_e) {
        // ignore canvas redraw errors
      }
    }
  }

  function updateNickDisplay() {
    const el = document.getElementById("nick-display");
    if (!el) return;
    el.textContent = state.nick ? state.nick : t("nick_default");
  }

  function updateDoctrineWhisper() {
    const el = document.getElementById("selected-doctrine-whisper");
    if (!el) return;
    const doc = DOCTRINES.find((d) => d.id === state.doctrine) || DOCTRINES[0];
    const seals = doc.seals[state.lang] || doc.seals.tr;
    el.textContent = `[Q] ${seals[0]} · [W] ${seals[1]} · [E] ${seals[2]}`;
  }

  function formatClock(totalSeconds) {
    const sec = Math.max(0, totalSeconds);
    const m = Math.floor(sec / 60);
    const s = sec % 60;
    return `${String(m).padStart(2, "0")}:${String(s).padStart(2, "0")}`;
  }

  function updateAuctionPreview() {
    const bid = Math.max(0, Math.min(25, Number(state.auctionBid) || 0));
    const bidValEl = document.getElementById("auction-bid-value");
    const clockSimEl = document.getElementById("auction-clock-sim");
    const stakesEl = document.getElementById("auction-stakes-text");
    const unit = state.lang === "tr" ? "sn" : (state.lang === "ru" ? "с" : "s");

    if (bidValEl) bidValEl.textContent = `${bid} ${unit}`;
    if (clockSimEl) clockSimEl.textContent = `10:00 → ${formatClock(600 - bid)}`;
    if (stakesEl) {
      stakesEl.textContent = bid === 0
        ? t("auction_stakes_zero")
        : t("auction_stakes").replace("{bid}", String(bid));
    }
  }

  /* --- Exhibit II: Interactive Live Knowledge Duel --- */
  function renderDuelDemo() {
    const host = document.getElementById("duel-demo-widget");
    if (!host) return;
    const q = EXHIBIT_QUESTIONS[state.duelIdx] || EXHIBIT_QUESTIONS[0];
    const lang = state.lang;
    const cat = q.category[lang] || q.category.tr;
    const qText = q.question[lang] || q.question.tr;
    const opts = q.options[lang] || q.options.tr;
    const fact = q.fact[lang] || q.fact.tr;
    const letters = ["A", "B", "C", "D"];

    document.querySelectorAll("[data-duel-idx]").forEach((btn) => {
      btn.classList.toggle("is-active", Number(btn.getAttribute("data-duel-idx")) === state.duelIdx);
    });

    const picked = state.duelPicked;
    const isAnswered = picked !== null;
    const isCorrect = isAnswered && picked === q.correct;

    host.innerHTML = `
      <div class="duel-category">${cat}</div>
      <p class="duel-question">${qText}</p>
      <div class="duel-options">
        ${opts.map((opt, idx) => {
          let cls = "duel-opt-btn";
          if (isAnswered) {
            if (idx === q.correct) cls += " is-correct";
            else if (idx === picked) cls += " is-wrong";
          }
          return `<button type="button" class="${cls}" data-duel-opt="${idx}"><span class="duel-opt-key">${letters[idx]}</span><span>${opt}</span></button>`;
        }).join("")}
      </div>
      <div class="duel-feedback">
        ${isAnswered
          ? `<div class="duel-verdict ${isCorrect ? "is-correct" : "is-wrong"}">${t(isCorrect ? "duel_verdict_correct" : "duel_verdict_wrong")}</div><p class="duel-fact">${fact}</p>`
          : `<p class="duel-fact">${state.lang === "tr" ? "Bir şıkkı seçerek canlı düello sonucunu gör." : (state.lang === "ru" ? "Выберите ответ, чтобы увидеть исход дуэли." : "Select an option to test the live duel outcome.")}</p>`}
      </div>
    `;

    host.querySelectorAll("[data-duel-opt]").forEach((btn) => {
      btn.addEventListener("click", () => {
        state.duelPicked = Number(btn.getAttribute("data-duel-opt"));
        renderDuelDemo();
      });
    });
  }

  /* --- Section 3: 5 Commander Doctrines Gallery --- */
  function renderDoctrinesGallery() {
    const gallery = document.getElementById("doctrines-gallery");
    if (!gallery) return;
    const lang = state.lang;
    const keys = ["Q", "W", "E"];

    gallery.innerHTML = DOCTRINES.map((doc) => {
      const name = t(doc.nameKey);
      const piece = t(doc.pieceKey);
      const philo = doc.philosophy[lang] || doc.philosophy.tr;
      const seals = doc.seals[lang] || doc.seals.tr;
      return `
        <article class="doctrine-exhibit-card" data-doctrine-card="${doc.id}">
          <div class="doc-gallery-top">
            <div class="doc-gallery-icon-ring">
              <img src="${doc.icon}" alt="" width="20" height="20" class="doc-gallery-icon">
            </div>
            <div>
              <h3 class="doc-gallery-title">${name}</h3>
              <div class="doc-gallery-piece">${piece}</div>
            </div>
          </div>
          <p class="doc-gallery-philo">${philo}</p>
          <ul class="doc-gallery-seals">
            ${seals.map((label, idx) => `<li><span class="doc-seal-key">[${keys[idx]}]</span><span>${label}</span></li>`).join("")}
          </ul>
          <button type="button" class="doc-gallery-launch" data-launch-doctrine="${doc.id}">
            <span>${t("doc_launch")}</span>
            <span aria-hidden="true">→</span>
          </button>
        </article>
      `;
    }).join("");

    gallery.querySelectorAll("[data-launch-doctrine]").forEach((btn) => {
      btn.addEventListener("click", () => {
        const docId = btn.getAttribute("data-launch-doctrine") || "knight";
        selectDoctrine(docId);
        launchArena({ mode: state.mode, tc: state.tc, doctrine: docId });
      });
    });
  }

  function selectTc(tcId) {
    if (!["blitz", "rapid", "classic"].includes(tcId)) return;
    state.tc = tcId;
    document.querySelectorAll(".monolith").forEach((card) => {
      const active = card.getAttribute("data-tc") === tcId;
      card.classList.toggle("is-selected", active);
      card.setAttribute("aria-checked", active ? "true" : "false");
    });
  }

  function selectMode(modeId) {
    if (!["local", "public", "private"].includes(modeId)) return;
    state.mode = modeId;
    document.querySelectorAll(".mode-tab").forEach((tab) => {
      const active = tab.getAttribute("data-mode") === modeId;
      tab.classList.toggle("is-active", active);
      tab.setAttribute("aria-selected", active ? "true" : "false");
    });
  }

  function selectDoctrine(docId) {
    if (!DOCTRINES.some((d) => d.id === docId)) return;
    state.doctrine = docId;
    document.querySelectorAll("[data-doctrine-select]").forEach((btn) => {
      const active = btn.getAttribute("data-doctrine-select") === docId;
      btn.classList.toggle("is-selected", active);
      btn.setAttribute("aria-checked", active ? "true" : "false");
    });
    updateDoctrineWhisper();
  }

  function applyLanguage(langCode) {
    const code = I18N[langCode] ? langCode : "tr";
    state.lang = code;
    safeSet(STORAGE_KEYS.lang, code);
    document.documentElement.setAttribute("lang", code);
    document.title = t("page_title");

    document.querySelectorAll("[data-i18n]").forEach((el) => {
      const key = el.getAttribute("data-i18n");
      if (key) el.textContent = t(key);
    });
    document.querySelectorAll("[data-i18n-placeholder]").forEach((el) => {
      const key = el.getAttribute("data-i18n-placeholder");
      if (key) el.setAttribute("placeholder", t(key));
    });
    document.querySelectorAll("[data-i18n-title]").forEach((el) => {
      const key = el.getAttribute("data-i18n-title");
      if (key) el.setAttribute("title", t(key));
    });

    document.querySelectorAll(".lang-link").forEach((btn) => {
      btn.classList.toggle("is-active", btn.getAttribute("data-lang") === code);
    });

    updateNickDisplay();
    updateDoctrineWhisper();
    renderDuelDemo();
    updateAuctionPreview();
    renderDoctrinesGallery();
  }

  /* --- Godot 3D Arena Bridge --- */
  function buildArenaUrl(opts = {}) {
    const params = new URLSearchParams();
    params.set("launch", "1");
    params.set("mode", opts.mode || state.mode || "local");
    params.set("tc", opts.tc || state.tc || "rapid");
    params.set("doctrine", opts.doctrine || state.doctrine || "knight");
    params.set("lang", state.lang);
    params.set("theme", state.theme);
    params.set("salon", state.theme);
    params.set("embedded", "1");
    if (state.nick) params.set("nick", state.nick);
    if (opts.room) params.set("room", opts.room);
    if (opts.tab) params.set("tab", opts.tab);
    if (opts.ws) params.set("ws", opts.ws);
    return `game.html?${params.toString()}`;
  }

  function launchArena(opts = {}) {
    const overlay = document.getElementById("arena-overlay");
    const frame = document.getElementById("arena-frame");
    const loader = document.getElementById("arena-loader");
    const fill = document.getElementById("arena-progress-fill");
    const pct = document.getElementById("arena-progress-pct");
    if (!overlay || !frame) return;

    state.arenaOpen = true;
    document.body.classList.add("arena-open");
    overlay.hidden = false;
    if (museumCanvasController) museumCanvasController.syncRunning();

    if (loader) loader.classList.remove("is-hidden");
    if (fill) fill.style.width = "8%";
    if (pct) pct.textContent = "8%";

    frame.src = buildArenaUrl(opts);
  }

  function closeArena() {
    const overlay = document.getElementById("arena-overlay");
    const frame = document.getElementById("arena-frame");
    if (!overlay || !frame) return;

    state.arenaOpen = false;
    document.body.classList.remove("arena-open");
    overlay.hidden = true;
    frame.src = "about:blank";
    if (museumCanvasController) museumCanvasController.syncRunning();
  }

  function closeNickPopover() {
    const pop = document.getElementById("nick-popover");
    const trigger = document.getElementById("nick-trigger");
    if (pop) pop.hidden = true;
    if (trigger) trigger.setAttribute("aria-expanded", "false");
  }

  /* --- Living Astrolabe & Strategy Map Canvas --- */
  let museumCanvasController = null;
  let eventsBound = false;
  let initialized = false;

  function initMuseumCanvas() {
    const canvas = document.getElementById("museum-canvas");
    if (!canvas || typeof canvas.getContext !== "function") return null;
    const ctx = canvas.getContext("2d");
    if (!ctx) return null;
    const reduceMotion = Boolean(
      window.matchMedia && window.matchMedia("(prefers-reduced-motion: reduce)").matches
    );
    const nowFn = () => (typeof performance !== "undefined" && typeof performance.now === "function"
      ? performance.now()
      : Date.now());
    const raf = typeof window.requestAnimationFrame === "function"
      ? window.requestAnimationFrame.bind(window)
      : null;
    const caf = typeof window.cancelAnimationFrame === "function"
      ? window.cancelAnimationFrame.bind(window)
      : null;

    let width = 0;
    let height = 0;
    let dpr = 1;
    let rafId = null;
    let startTime = nowFn();
    let pointerX = 0;
    let pointerY = 0;
    let smoothX = 0;
    let smoothY = 0;

    // 40 warm dust / museum light motes
    const motes = Array.from({ length: 40 }, (_, i) => {
      const seed = (i * 9301 + 49297) % 233280;
      const r1 = seed / 233280;
      const r2 = ((i * 7919 + 12347) % 233280) / 233280;
      const r3 = ((i * 4517 + 31337) % 233280) / 233280;
      return {
        x: r1,
        y: r2,
        radius: 0.7 + r3 * 1.5,
        speedX: (r2 - 0.5) * 0.006,
        speedY: -0.003 - r3 * 0.006,
        phase: r1 * Math.PI * 2,
        depth: 0.4 + r3 * 0.9,
      };
    });

    const files = ["a", "b", "c", "d", "e", "f", "g", "h"];
    const ranks = ["1", "2", "3", "4", "5", "6", "7", "8"];

    function setDash(pattern) {
      if (typeof ctx.setLineDash === "function") ctx.setLineDash(pattern);
    }

    function resize() {
      try {
        dpr = Math.min(window.devicePixelRatio || 1, 2);
        width = window.innerWidth || 1280;
        height = window.innerHeight || 720;
        canvas.width = Math.round(width * dpr);
        canvas.height = Math.round(height * dpr);
        if (canvas.style) {
          canvas.style.width = `${width}px`;
          canvas.style.height = `${height}px`;
        }
        if (typeof ctx.setTransform === "function") {
          ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
        }
        draw(reduceMotion ? 0 : (nowFn() - startTime) * 0.001);
      } catch (_e) {
        // ignore canvas resize errors
      }
    }

    function draw(elapsedSec) {
      try {
        const palette = THEMES[state.theme] || THEMES.obsidian;
        const ab = palette.alphaBoost;
        ctx.clearRect(0, 0, width, height);

        // Gentle mouse parallax (disabled on reduced motion)
        if (!reduceMotion) {
          smoothX += (pointerX - smoothX) * 0.04;
          smoothY += (pointerY - smoothY) * 0.04;
        }

        const cx = width * 0.5 + smoothX * 12;
        const cy = height * 0.36 + smoothY * 10;
        const minDim = Math.min(width, height);
        const outerR = Math.max(minDim * 0.52, 340);
        const midR = outerR * 0.72;
        const innerR = outerR * 0.46;
        const coreR = outerR * 0.24;

        // Subtle diagonal chiaroscuro beam
        const beam = ctx.createLinearGradient(0, 0, width * 0.85, height * 0.9);
        beam.addColorStop(0, `rgba(${palette.spotRgb}, ${(0.045 * ab).toFixed(3)})`);
        beam.addColorStop(0.5, "rgba(0,0,0,0)");
        beam.addColorStop(1, `rgba(${palette.spotRgb}, ${(0.025 * ab).toFixed(3)})`);
        ctx.fillStyle = beam;
        ctx.fillRect(0, 0, width, height);

        // Golden-ratio cross axes
        ctx.save();
        ctx.strokeStyle = `rgba(${palette.lineRgb}, ${(0.075 * ab).toFixed(3)})`;
        ctx.lineWidth = 0.8;
        ctx.beginPath();
        ctx.moveTo(cx - outerR * 1.4, cy);
        ctx.lineTo(cx + outerR * 1.4, cy);
        ctx.moveTo(cx, cy - outerR * 1.15);
        ctx.lineTo(cx, cy + outerR * 1.5);
        ctx.stroke();

        // Golden-ratio diagonal meridians
        const diagA = outerR * 1.18;
        ctx.strokeStyle = `rgba(${palette.lineRgb}, ${(0.055 * ab).toFixed(3)})`;
        setDash([4, 10]);
        ctx.beginPath();
        ctx.moveTo(cx - diagA, cy - diagA * 0.618);
        ctx.lineTo(cx + diagA, cy + diagA * 0.618);
        ctx.moveTo(cx + diagA, cy - diagA * 0.618);
        ctx.lineTo(cx - diagA, cy + diagA * 0.618);
        ctx.stroke();
        setDash([]);
        ctx.restore();

        // Outer Astrolabe Ring (ultra-slow clockwise)
        const aOuter = reduceMotion ? 0 : elapsedSec * 0.012;
        ctx.save();
        ctx.translate(cx, cy);
        ctx.rotate(aOuter);

        ctx.strokeStyle = `rgba(${palette.lineRgb}, ${(0.11 * ab).toFixed(3)})`;
        ctx.lineWidth = 1;
        ctx.beginPath();
        ctx.arc(0, 0, outerR, 0, Math.PI * 2);
        ctx.stroke();

        ctx.strokeStyle = `rgba(${palette.lineRgb}, ${(0.065 * ab).toFixed(3)})`;
        ctx.beginPath();
        ctx.arc(0, 0, outerR - 14, 0, Math.PI * 2);
        ctx.stroke();

        // 64 degree ticks + a-h / 1-8 coordinates
        ctx.font = '600 9px "Inter", sans-serif';
        ctx.textAlign = "center";
        ctx.textBaseline = "middle";
        for (let i = 0; i < 64; i++) {
          const ang = (i / 64) * Math.PI * 2;
          const major = i % 8 === 0;
          const mid = i % 4 === 0;
          const r0 = outerR - (major ? 14 : (mid ? 9 : 5));
          const r1 = outerR;
          ctx.strokeStyle = `rgba(${palette.lineRgb}, ${((major ? 0.14 : 0.07) * ab).toFixed(3)})`;
          ctx.lineWidth = major ? 1.1 : 0.7;
          ctx.beginPath();
          ctx.moveTo(Math.cos(ang) * r0, Math.sin(ang) * r0);
          ctx.lineTo(Math.cos(ang) * r1, Math.sin(ang) * r1);
          ctx.stroke();

          if (major) {
            const idx = Math.floor(i / 8);
            const lx = Math.cos(ang) * (outerR + 14);
            const ly = Math.sin(ang) * (outerR + 14);
            ctx.fillStyle = `rgba(${palette.lineRgb}, ${(0.13 * ab).toFixed(3)})`;
            ctx.fillText(files[idx], lx, ly);
          }
        }
        ctx.restore();

        // Middle Compass Ring (ultra-slow counter-clockwise)
        const aMid = reduceMotion ? 0 : -elapsedSec * 0.018;
        ctx.save();
        ctx.translate(cx, cy);
        ctx.rotate(aMid);

        ctx.strokeStyle = `rgba(${palette.lineRgb}, ${(0.095 * ab).toFixed(3)})`;
        ctx.lineWidth = 0.9;
        ctx.beginPath();
        ctx.arc(0, 0, midR, 0, Math.PI * 2);
        ctx.stroke();

        // Compass arcs
        ctx.strokeStyle = `rgba(${palette.lineRgb}, ${(0.13 * ab).toFixed(3)})`;
        ctx.lineWidth = 1.2;
        for (let k = 0; k < 4; k++) {
          const start = k * (Math.PI / 2) + 0.18;
          ctx.beginPath();
          ctx.arc(0, 0, midR + 7, start, start + 0.56);
          ctx.stroke();
        }

        // Rank coordinates 1-8 on middle ring
        ctx.font = '500 8.5px "Inter", sans-serif';
        ctx.textAlign = "center";
        ctx.textBaseline = "middle";
        ctx.fillStyle = `rgba(${palette.secondaryRgb}, ${(0.09 * ab).toFixed(3)})`;
        for (let i = 0; i < 8; i++) {
          const ang = (i / 8) * Math.PI * 2 + Math.PI / 8;
          ctx.fillText(ranks[i], Math.cos(ang) * (midR - 14), Math.sin(ang) * (midR - 14));
        }
        ctx.restore();

        // Inner Eccentric Astrolabe Rete (gentle drift)
        const aInner = reduceMotion ? 0 : elapsedSec * 0.025;
        ctx.save();
        ctx.translate(cx + Math.cos(aInner * 0.7) * 8, cy + Math.sin(aInner * 0.7) * 6);
        ctx.rotate(aInner);
        ctx.strokeStyle = `rgba(${palette.lineRgb}, ${(0.09 * ab).toFixed(3)})`;
        ctx.lineWidth = 0.9;
        ctx.beginPath();
        ctx.arc(0, 0, innerR, 0, Math.PI * 2);
        ctx.stroke();

        ctx.strokeStyle = `rgba(${palette.lineRgb}, ${(0.07 * ab).toFixed(3)})`;
        setDash([2, 6]);
        ctx.beginPath();
        ctx.arc(0, 0, coreR, 0, Math.PI * 2);
        ctx.stroke();
        setDash([]);

        // Subtle diamond reticle inside core
        ctx.strokeStyle = `rgba(${palette.lineRgb}, ${(0.12 * ab).toFixed(3)})`;
        ctx.beginPath();
        ctx.moveTo(0, -coreR * 0.55);
        ctx.lineTo(coreR * 0.55, 0);
        ctx.lineTo(0, coreR * 0.55);
        ctx.lineTo(-coreR * 0.55, 0);
        ctx.closePath();
        ctx.stroke();
        ctx.restore();

        // 40 softly floating warm light / dust motes
        for (let i = 0; i < motes.length; i++) {
          const m = motes[i];
          let mx = (m.x + elapsedSec * m.speedX) % 1;
          let my = (m.y + elapsedSec * m.speedY) % 1;
          if (mx < 0) mx += 1;
          if (my < 0) my += 1;
          const px = mx * width + smoothX * 14 * m.depth;
          const py = my * height + smoothY * 14 * m.depth;
          const twinkle = 0.55 + 0.45 * Math.sin(elapsedSec * 0.9 + m.phase);
          const alpha = (0.08 + 0.14 * twinkle) * ab;
          ctx.fillStyle = `rgba(${palette.moteRgb}, ${Math.min(0.28, alpha).toFixed(3)})`;
          ctx.beginPath();
          ctx.arc(px, py, m.radius, 0, Math.PI * 2);
          ctx.fill();
        }
      } catch (_e) {
        // ignore canvas draw errors
      }
    }

    function tick(now) {
      rafId = null;
      try {
        if (document.hidden || state.arenaOpen || reduceMotion) return;
        draw((now - startTime) * 0.001);
        if (raf) rafId = raf(tick);
      } catch (_e) {
        rafId = null;
      }
    }

    function syncRunning() {
      try {
        if (reduceMotion || !raf) {
          draw(0);
          return;
        }
        if (!document.hidden && !state.arenaOpen) {
          if (rafId === null) {
            rafId = raf(tick);
          }
        } else if (rafId !== null && caf) {
          caf(rafId);
          rafId = null;
        }
      } catch (_e) {
        rafId = null;
      }
    }

    function redrawNow() {
      try {
        draw(reduceMotion ? 0 : (nowFn() - startTime) * 0.001);
      } catch (_e) {
        // ignore canvas redraw errors
      }
    }

    window.addEventListener("resize", resize);
    window.addEventListener("pointermove", (e) => {
      if (reduceMotion || !e) return;
      pointerX = (e.clientX / Math.max(1, width)) - 0.5;
      pointerY = (e.clientY / Math.max(1, height)) - 0.5;
    }, { passive: true });
    document.addEventListener("visibilitychange", syncRunning);

    resize();
    syncRunning();

    return {
      syncRunning,
      redrawNow,
      redrawIfStatic() {
        if (reduceMotion) redrawNow();
      },
    };
  }

  /* --- Events --- */
  function bindEvents() {
    if (eventsBound) return;
    eventsBound = true;
    // Scroll blur for frameless header
    const header = document.getElementById("gallery-header");
    const syncScroll = () => {
      if (!header) return;
      header.classList.toggle("is-scrolled", window.scrollY > 18);
    };
    window.addEventListener("scroll", syncScroll, { passive: true });
    syncScroll();

    // Active nav highlight
    document.querySelectorAll("[data-nav-link]").forEach((link) => {
      link.addEventListener("click", () => {
        const target = link.getAttribute("data-nav-link");
        document.querySelectorAll(".gallery-nav-link").forEach((el) => {
          el.classList.toggle("is-active", el.getAttribute("data-nav-link") === target);
        });
      });
    });

    // 3 Museum Atmosphere buttons
    document.querySelectorAll("[data-theme-btn]").forEach((btn) => {
      btn.addEventListener("click", () => {
        applyTheme(btn.getAttribute("data-theme-btn") || "obsidian");
      });
    });

    // Language switcher
    document.querySelectorAll(".lang-link").forEach((btn) => {
      btn.addEventListener("click", () => {
        applyLanguage(btn.getAttribute("data-lang") || "tr");
      });
    });

    // Nickname popover
    const nickTrigger = document.getElementById("nick-trigger");
    const nickPop = document.getElementById("nick-popover");
    const nickInput = document.getElementById("nick-input");
    const nickSave = document.getElementById("nick-save-btn");
    if (nickTrigger && nickPop && nickInput) {
      nickTrigger.addEventListener("click", (e) => {
        e.stopPropagation();
        const willOpen = nickPop.hidden;
        nickPop.hidden = !willOpen;
        nickTrigger.setAttribute("aria-expanded", willOpen ? "true" : "false");
        if (willOpen) {
          nickInput.value = state.nick;
          nickInput.focus();
        }
      });
      const saveNick = () => {
        state.nick = sanitizeNick(nickInput.value);
        safeSet(STORAGE_KEYS.nick, state.nick);
        updateNickDisplay();
        closeNickPopover();
      };
      if (nickSave) nickSave.addEventListener("click", saveNick);
      nickInput.addEventListener("keydown", (e) => {
        if (e.key === "Enter") saveNick();
        if (e.key === "Escape") closeNickPopover();
      });
    }

    document.addEventListener("click", (e) => {
      if (e && e.target && typeof e.target.closest === "function" && !e.target.closest(".nick-editor-wrap")) {
        closeNickPopover();
      }
    });

    // 3 Monumental Time Monoliths
    document.querySelectorAll(".monolith").forEach((card) => {
      const tcId = card.getAttribute("data-tc") || "rapid";
      card.addEventListener("click", (e) => {
        if (e && e.target && typeof e.target.closest === "function" && e.target.closest("[data-monolith-launch]")) return;
        selectTc(tcId);
      });
      card.addEventListener("dblclick", () => {
        selectTc(tcId);
        launchArena({ mode: state.mode, tc: tcId, doctrine: state.doctrine });
      });
      card.addEventListener("keydown", (e) => {
        if (e.key === "Enter" || e.key === " ") {
          e.preventDefault();
          selectTc(tcId);
        }
      });
    });

    document.querySelectorAll("[data-monolith-launch]").forEach((btn) => {
      btn.addEventListener("click", (e) => {
        e.stopPropagation();
        const tcId = btn.getAttribute("data-monolith-launch") || "rapid";
        selectTc(tcId);
        launchArena({ mode: state.mode, tc: tcId, doctrine: state.doctrine });
      });
    });

    // Mode tabs
    document.querySelectorAll(".mode-tab").forEach((tab) => {
      tab.addEventListener("click", () => {
        selectMode(tab.getAttribute("data-mode") || "local");
      });
    });

    // Doctrine medallions
    document.querySelectorAll("[data-doctrine-select]").forEach((btn) => {
      btn.addEventListener("click", () => {
        selectDoctrine(btn.getAttribute("data-doctrine-select") || "knight");
      });
    });

    // Sculptural primary CTA
    const enterBtn = document.getElementById("btn-enter-arena");
    if (enterBtn) {
      enterBtn.addEventListener("click", () => {
        launchArena({ mode: state.mode, tc: state.tc, doctrine: state.doctrine });
      });
    }

    // Exhibit II question switcher
    document.querySelectorAll("[data-duel-idx]").forEach((btn) => {
      btn.addEventListener("click", () => {
        state.duelIdx = Number(btn.getAttribute("data-duel-idx")) || 0;
        state.duelPicked = null;
        renderDuelDemo();
      });
    });

    // Exhibit III time auction slider
    const slider = document.getElementById("auction-bid-slider");
    if (slider) {
      slider.addEventListener("input", () => {
        state.auctionBid = Number(slider.value) || 0;
        updateAuctionPreview();
      });
    }

    // Arena exit button
    const exitBtn = document.getElementById("btn-exit-arena");
    if (exitBtn) exitBtn.addEventListener("click", closeArena);

    // Messages from Godot iframe
    window.addEventListener("message", (event) => {
      const data = event.data;
      if (!data || typeof data !== "object") return;
      if (data.type === "LC_EXIT_TO_PORTAL") {
        closeArena();
      } else if (data.type === "LC_ARENA_PROGRESS") {
        const fill = document.getElementById("arena-progress-fill");
        const pctEl = document.getElementById("arena-progress-pct");
        const val = Math.max(0, Math.min(100, Number(data.pct) || 0));
        if (fill) fill.style.width = `${val}%`;
        if (pctEl) pctEl.textContent = `${val}%`;
      } else if (data.type === "LC_ARENA_READY") {
        const loader = document.getElementById("arena-loader");
        if (loader) loader.classList.add("is-hidden");
      }
    });
  }

  function handleIncomingInvite() {
    const params = new URLSearchParams(window.location.search);
    const room = params.get("room");
    const tab = params.get("tab");
    const ws = params.get("ws");
    if (room || tab === "private") {
      launchArena({
        mode: tab === "private" ? "private" : "public",
        tc: state.tc,
        doctrine: state.doctrine,
        room: room || "",
        tab: tab || "",
        ws: ws || "",
      });
    }
  }

  function init() {
    if (initialized) return;
    initialized = true;

    state.theme = safeGet(STORAGE_KEYS.theme, "obsidian");
    state.lang = safeGet(STORAGE_KEYS.lang, "tr");
    state.nick = sanitizeNick(safeGet(STORAGE_KEYS.nick, ""));

    applyTheme(state.theme);
    selectTc(state.tc);
    selectMode(state.mode);
    selectDoctrine(state.doctrine);
    applyLanguage(state.lang);
    bindEvents();

    try {
      museumCanvasController = initMuseumCanvas();
      if (museumCanvasController && typeof museumCanvasController.redrawNow === "function") {
        museumCanvasController.redrawNow();
      }
    } catch (_e) {
      museumCanvasController = null;
    }

    try {
      handleIncomingInvite();
    } catch (_e) {
      // ignore invalid query params
    }
  }

  window.LoreConquestPortal = {
    launchArena,
    closeArena,
    applyTheme,
    applyLanguage,
    buildArenaUrl,
    getState: () => ({ ...state }),
  };

  if (document.readyState === "loading") {
    document.addEventListener("DOMContentLoaded", init);
  } else {
    init();
  }
}());

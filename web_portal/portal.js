/* LoreConquest v3.1.0 — Original Editorial Web Portal Logic & Godot 3D Arena Bridge */
(function () {
  "use strict";

  const STORAGE_KEYS = {
    lang: "lc_portal_lang",
    salon: "lc_portal_salon",
    nick: "lc_portal_nick",
  };

  const SALONS = {
    navy: { bg: "#0B1324", accent: "#F59E0B" },
    emerald: { bg: "#081C18", accent: "#D4AF37" },
    burgundy: { bg: "#1D0D14", accent: "#DFA449" },
    walnut: { bg: "#17110D", accent: "#D6A24C" },
  };

  const I18N = {
    tr: {
      page_title: "LoreConquest v3.1.0 — Satranç & Bilgi Arenası",
      nav_home: "Ana Sayfa",
      nav_play: "Oyna",
      nav_doctrines: "Doktrinler",
      nav_howto: "Nasıl Oynanır",
      guest_badge: "Misafir • Ücretsiz",
      nick_label: "Oyuncu Takma Adı",
      nick_placeholder: "Misafir",
      nick_save: "Kaydet",
      nick_hint: "Lobi ve 3D arena eşleşmelerinde görünür.",
      salon_tooltip: "Salon Teması",
      salon_menu_title: "Salon Teması",
      salon_navy: "Kraliyet Laciverti",
      salon_emerald: "Zümrüt Salon",
      salon_burgundy: "Bordo Salon",
      salon_walnut: "Sıcak Ceviz",
      hero_eyebrow: "LORECONQUEST • STRATEJİ & BİLGİ ARENASI",
      hero_title: "Satranç oyna, bilginle fethet — ücretsiz",
      hero_subtitle: "Tarayıcıda çalışan 32 taşlı FIDE satranç, 1.330+ soruluk bilgi düelloları ve zaman açık artırması.",
      hero_cta_play: "Hemen Oyna",
      hero_cta_bot: "Botla Pratik",
      hero_cta_private: "Özel Oda",
      qm_header: "HIZLI MAÇ — KAYIT GEREKMEZ",
      mode_public: "Genel Lobi",
      mode_local: "Botla Pratik",
      mode_private: "Özel Oda",
      qm_tc_label: "Süre",
      qm_doctrine_label: "Doktrin",
      tc_blitz: "Blitz 5+0",
      tc_rapid: "Rapid 10+0",
      tc_classic: "Klasik 15+10",
      qm_start: "Başlat",
      hero_trust: "Saf FIDE satranç, 1.330+ özgün soru ve 5 Komutan Doktrini — kurulum ve kayıt gerekmez.",
      card_live_badge: "CANLI ARENA PORTALI",
      tab_opening: "Açılış Düellosu",
      tab_auction: "Merkez Açık Artırması",
      tab_doctrine: "Komutan Doktrini",
      board_click_hint: "Vurgulu kareye tıkla",
      card_enter_cta: "Bu Modla 3D Arenaya Gir",
      doctrines_eyebrow: "5×3 STRATEJİK MÜHÜR",
      doctrines_title: "Komutan Doktrinleri",
      doctrines_desc: "%100 FIDE uyumlu Bilgi Düellosu taktikleri. Her maçta seçtiğin doktrinin [Q], [W] ve [E] mühürleriyle tempoyu yönet.",
      doc_play_btn: "Bu Doktrinle Oyna",
      howto_eyebrow: "3 ADIMDA ARENA",
      howto_title: "Nasıl Oynanır?",
      howto_desc: "Klasik satranç derinliği, saniyelik bilgi düelloları ve riskli zaman yönetimi tek tahtada buluşuyor.",
      howto_1_title: "Saf FIDE Satranç",
      howto_1_text: "32 taş, rok, geçerken alma (en passant), terfi, şah ve mat kurallarıyla eksiksiz FIDE motoru. Sakin hamleler anında işlenir.",
      howto_2_title: "Taş Yeme = Bilgi Düellosu",
      howto_2_text: "Saldırı hamlesi anında 1.330+ soruluk bankadan canlı düello açar. Saldıran doğru bilirse taşı kesin yutar; kaçırırsa savunma şansı doğar.",
      howto_3_title: "Zaman Açık Artırması & +5 sn Ödül",
      howto_3_text: "Merkez ve yüksek değerli çatışmalarda saatinden gizli teklif verip ek süre avantajı kap. Başarılı savunmada +5 sn saat ödülü kazan.",
      footer_meta: "1.330+ Soru • 3 Dil • 3D WebGL",
      footer_license: "Lisanslar: SIL OFL 1.1 / CC0 / Özgün Varlıklar",
      arena_back_portal: "<- Portala Dön",
      arena_loading: "3D WebGL motoru hazırlanıyor...",
      doc_knight_name: "Taktikçi",
      doc_bishop_name: "Analist",
      doc_rook_name: "Stratejist",
      doc_queen_name: "Şampiyon",
      doc_pawn_name: "Fırsatçı",
      preview_opening_notation: "1. e4 e5 2. Nf3 Nc6 3. Bb5 a6 • Beyaz oynar",
      preview_auction_notation: "1. d4 d5 2. c4 e6 3. Nc3 • Merkez karesi e4",
      preview_doctrine_notation: "3/3 Mühür • At Mührü aktif (Q/W/E)",
      preview_duel_tag: "Örnek Bilgi Düellosu",
      preview_duel_q: "Dünyanın en derin okyanus çukuru hangisidir?",
      preview_duel_opts: ["Tonga Çukuru", "Mariana Çukuru", "Java Çukuru", "Porto Riko Çukuru"],
      preview_duel_correct: "Saldıran bildi — taş kesin yutuldu!",
      preview_duel_wrong: "Savunma direndi — +5 sn savunma ödülü!",
      preview_auction_tag: "Merkez Açık Artırması",
      preview_auction_q: "Düello süresine +3 sn avantaj için saatinden gizli teklif ver:",
      preview_auction_result: "Teklifin: -{bid} sn • Kazanan avantajı: +3 sn düello süresi!",
      preview_doctrine_tag: "Komutan Doktrini [Q/W/E]",
      preview_doctrine_q: "Bir mühür seç ve etkisini gör:",
    },
    en: {
      page_title: "LoreConquest v3.1.0 — Chess & Knowledge Arena",
      nav_home: "Home",
      nav_play: "Play",
      nav_doctrines: "Doctrines",
      nav_howto: "How to Play",
      guest_badge: "Guest • Free",
      nick_label: "Player Nickname",
      nick_placeholder: "Guest",
      nick_save: "Save",
      nick_hint: "Shown in lobbies and 3D arena matches.",
      salon_tooltip: "Salon Theme",
      salon_menu_title: "Salon Theme",
      salon_navy: "Royal Navy",
      salon_emerald: "Emerald Salon",
      salon_burgundy: "Burgundy Salon",
      salon_walnut: "Warm Walnut",
      hero_eyebrow: "LORECONQUEST • STRATEGY & KNOWLEDGE ARENA",
      hero_title: "Play chess, conquer with knowledge — free",
      hero_subtitle: "Browser-native 32-piece FIDE chess, 1,330+ trivia duel questions, and secret time auctions.",
      hero_cta_play: "Play Now",
      hero_cta_bot: "Practice vs Bot",
      hero_cta_private: "Private Room",
      qm_header: "QUICK MATCH — NO SIGNUP REQUIRED",
      mode_public: "Public Lobby",
      mode_local: "Practice vs Bot",
      mode_private: "Private Room",
      qm_tc_label: "Time",
      qm_doctrine_label: "Doctrine",
      tc_blitz: "Blitz 5+0",
      tc_rapid: "Rapid 10+0",
      tc_classic: "Classic 15+10",
      qm_start: "Start",
      hero_trust: "Pure FIDE chess, 1,330+ original questions, and 5 Commander Doctrines — no install or signup.",
      card_live_badge: "LIVE ARENA PORTAL",
      tab_opening: "Opening Duel",
      tab_auction: "Center Auction",
      tab_doctrine: "Commander Doctrine",
      board_click_hint: "Click highlighted square",
      card_enter_cta: "Enter 3D Arena with This Mode",
      doctrines_eyebrow: "5×3 STRATEGIC SEALS",
      doctrines_title: "Commander Doctrines",
      doctrines_desc: "100% FIDE-safe trivia duel tactics. Shape the tempo with your chosen doctrine's [Q], [W], and [E] seals.",
      doc_play_btn: "Play with This Doctrine",
      howto_eyebrow: "ARENA IN 3 STEPS",
      howto_title: "How to Play",
      howto_desc: "Classical chess depth, split-second knowledge duels, and high-stakes time bidding on one board.",
      howto_1_title: "Pure FIDE Chess",
      howto_1_text: "Complete 32-piece engine with castling, en passant, promotion, check, and checkmate. Quiet moves execute instantly.",
      howto_2_title: "Capture = Trivia Duel",
      howto_2_text: "Attacking moves launch a live duel from 1,330+ questions. If the attacker answers right, the capture is guaranteed.",
      howto_3_title: "Time Auction & +5s Reward",
      howto_3_text: "Place secret clock bids on center and high-value clashes for duel time advantage. Successful defense awards +5s.",
      footer_meta: "1,330+ Questions • 3 Languages • 3D WebGL",
      footer_license: "Licenses: SIL OFL 1.1 / CC0 / Original Assets",
      arena_back_portal: "<- Back to Portal",
      arena_loading: "Preparing 3D WebGL engine...",
      doc_knight_name: "Tactician",
      doc_bishop_name: "Analyst",
      doc_rook_name: "Strategist",
      doc_queen_name: "Champion",
      doc_pawn_name: "Opportunist",
      preview_opening_notation: "1. e4 e5 2. Nf3 Nc6 3. Bb5 a6 • White to move",
      preview_auction_notation: "1. d4 d5 2. c4 e6 3. Nc3 • Center square e4",
      preview_doctrine_notation: "3/3 Seals • Knight Crest ready (Q/W/E)",
      preview_duel_tag: "Sample Trivia Duel",
      preview_duel_q: "Which is the deepest oceanic trench on Earth?",
      preview_duel_opts: ["Tonga Trench", "Mariana Trench", "Java Trench", "Puerto Rico Trench"],
      preview_duel_correct: "Attacker answered right — piece captured!",
      preview_duel_wrong: "Defense held — +5s defense bonus!",
      preview_auction_tag: "Center Time Auction",
      preview_auction_q: "Bid secret clock time for a +3s duel advantage:",
      preview_auction_result: "Your bid: -{bid}s • Winner gain: +3s duel time!",
      preview_doctrine_tag: "Commander Doctrine [Q/W/E]",
      preview_doctrine_q: "Pick a seal to preview its effect:",
    },
    ru: {
      page_title: "LoreConquest v3.1.0 — Шахматы и Арена Знаний",
      nav_home: "Главная",
      nav_play: "Играть",
      nav_doctrines: "Доктрины",
      nav_howto: "Как играть",
      guest_badge: "Гость • Бесплатно",
      nick_label: "Имя игрока",
      nick_placeholder: "Гость",
      nick_save: "Сохранить",
      nick_hint: "Отображается в лобби и 3D арене.",
      salon_tooltip: "Тема салона",
      salon_menu_title: "Тема салона",
      salon_navy: "Королевский синий",
      salon_emerald: "Изумрудный салон",
      salon_burgundy: "Бордовый салон",
      salon_walnut: "Тёплый орех",
      hero_eyebrow: "LORECONQUEST • СТРАТЕГИЯ И АРЕНА ЗНАНИЙ",
      hero_title: "Играй в шахматы, побеждай знаниями — бесплатно",
      hero_subtitle: "Браузерные шахматы ФИДЕ (32 фигуры), 1 330+ вопросов дуэлей и аукцион времени.",
      hero_cta_play: "Играть сейчас",
      hero_cta_bot: "Практика с ботом",
      hero_cta_private: "Приватная комната",
      qm_header: "БЫСТРЫЙ МАТЧ — БЕЗ РЕГИСТРАЦИИ",
      mode_public: "Общее лобби",
      mode_local: "Практика с ботом",
      mode_private: "Приватная комната",
      qm_tc_label: "Время",
      qm_doctrine_label: "Доктрина",
      tc_blitz: "Блиц 5+0",
      tc_rapid: "Рапид 10+0",
      tc_classic: "Классика 15+10",
      qm_start: "Начать",
      hero_trust: "Чистые шахматы ФИДЕ, 1 330+ вопросов и 5 доктрин командира — без установки.",
      card_live_badge: "ЖИВОЙ ПОРТАЛ АРЕНЫ",
      tab_opening: "Дебютная дуэль",
      tab_auction: "Аукцион центра",
      tab_doctrine: "Доктрина командира",
      board_click_hint: "Нажмите на клетку",
      card_enter_cta: "Войти в 3D арену с этим режимом",
      doctrines_eyebrow: "5×3 СТРАТЕГИЧЕСКИЕ ПЕЧАТИ",
      doctrines_title: "Доктрины командира",
      doctrines_desc: "Тактика дуэлей без нарушения правил ФИДЕ. Управляйте темпом печатями [Q], [W] и [E].",
      doc_play_btn: "Играть с этой доктриной",
      howto_eyebrow: "АРЕНА ЗА 3 ШАГА",
      howto_title: "Как играть?",
      howto_desc: "Глубина классических шахмат, быстрые дуэли знаний и аукцион времени на одной доске.",
      howto_1_title: "Чистые шахматы ФИДЕ",
      howto_1_text: "Полный движок на 32 фигуры: рокировка, взятие на проходе, превращение, шах и мат.",
      howto_2_title: "Взятие = Дуэль знаний",
      howto_2_text: "Атакующий ход запускает дуэль из 1 330+ вопросов. Верный ответ атакующего гарантирует взятие.",
      howto_3_title: "Аукцион времени и +5 сек",
      howto_3_text: "Скрытые ставки временем за центр дают преимущество +3 с в дуэли. Защита приносит +5 с.",
      footer_meta: "1 330+ вопросов • 3 языка • 3D WebGL",
      footer_license: "Лицензии: SIL OFL 1.1 / CC0 / Оригинальные ресурсы",
      arena_back_portal: "<- Назад на портал",
      arena_loading: "Подготовка 3D WebGL движка...",
      doc_knight_name: "Тактик",
      doc_bishop_name: "Аналитик",
      doc_rook_name: "Стратег",
      doc_queen_name: "Чемпион",
      doc_pawn_name: "Оппортунист",
      preview_opening_notation: "1. e4 e5 2. Nf3 Nc6 3. Bb5 a6 • Ход белых",
      preview_auction_notation: "1. d4 d5 2. c4 e6 3. Nc3 • Центр e4",
      preview_doctrine_notation: "3/3 Печати • Печать Коня (Q/W/E)",
      preview_duel_tag: "Пример дуэли знаний",
      preview_duel_q: "Какой самый глубокий океанический жёлоб на Земле?",
      preview_duel_opts: ["Жёлоб Тонга", "Марианский жёлоб", "Яванский жёлоб", "Пуэрто-Рико"],
      preview_duel_correct: "Атакующий ответил верно — фигура взята!",
      preview_duel_wrong: "Защита устояла — +5 с бонус!",
      preview_auction_tag: "Аукцион времени",
      preview_auction_q: "Сделайте ставку временем за +3 с преимущества:",
      preview_auction_result: "Ставка: -{bid} с • Бонус победителя: +3 с!",
      preview_doctrine_tag: "Доктрина командира [Q/W/E]",
      preview_doctrine_q: "Выберите печать для предпросмотра:",
    },
  };

  const DOCTRINES_DATA = [
    {
      id: "knight",
      icon: "assets/icons/piece_knight.svg",
      name: { tr: "Taktikçi", en: "Tactician", ru: "Тактик" },
      crest: {
        tr: "At Mührü • Tempo & Baskı",
        en: "Knight Crest • Tempo & Pressure",
        ru: "Печать Коня • Темп и давление",
      },
      seals: {
        tr: ["Soru Değiş", "Tempo Baskı (-4s)", "Saat Yağması (+12s)"],
        en: ["Swap Question", "Tempo Cut (-4s)", "Clock Plunder (12s)"],
        ru: ["Смена вопроса", "Прессинг темпа (-4с)", "Кража времени (12с)"],
      },
    },
    {
      id: "bishop",
      icon: "assets/icons/piece_bishop.svg",
      name: { tr: "Analist", en: "Analyst", ru: "Аналитик" },
      crest: {
        tr: "Fil Mührü • Bilgi & İçgörü",
        en: "Bishop Crest • Insight & Precision",
        ru: "Печать Слона • Анализ и точность",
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
      name: { tr: "Stratejist", en: "Strategist", ru: "Стратег" },
      crest: {
        tr: "Kale Mührü • Savunma & Kalkan",
        en: "Rook Crest • Defense & Shield",
        ru: "Печать Ладьи • Защита и щит",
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
      name: { tr: "Şampiyon", en: "Champion", ru: "Чемпион" },
      crest: {
        tr: "Vezir Mührü • Risk & Hakimiyet",
        en: "Queen Crest • Risk & Mastery",
        ru: "Печать Ферзя • Риск и власть",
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
      name: { tr: "Fırsatçı", en: "Opportunist", ru: "Оппортунист" },
      crest: {
        tr: "Piyon Mührü • Karşı Hamle",
        en: "Pawn Crest • Counterplay",
        ru: "Печать Пешки • Контригра",
      },
      seals: {
        tr: ["Çift Tercih", "Karşı Darbe", "Susturma"],
        en: ["Double Choice", "Counter-Strike", "Silence"],
        ru: ["Двойной выбор", "Контрудар", "Молчание"],
      },
    },
  ];

  // 100% Original Geometric SVG Chess Piece Paths (54x54 local square space)
  const PIECE_SHAPES = {
    K: '<path d="M27 7v7M23.5 10.5h7M19 20c0-3.5 3.5-5.5 8-5.5s8 2 8 5.5l-2.5 14h-11L19 20zM16.5 34.5h21v4h-21zM14 39.5h26v4H14z"/>',
    Q: '<circle cx="13" cy="17" r="2.2"/><circle cx="20" cy="12" r="2.2"/><circle cx="27" cy="10" r="2.2"/><circle cx="34" cy="12" r="2.2"/><circle cx="41" cy="17" r="2.2"/><path d="M13 19.5l5 14h18l5-14-7 6-4-11.5-3 10.5-3-10.5-4 11.5-7-6zM15 35.5h24v3.5H15zM13.5 40h27v3.5h-27z"/>',
    R: '<path d="M15 11h5v5h4.5v-5h5v5H34v-5h5v8l-3 3v13l3 3H15l3-3V22l-3-3v-8zM13 39h28v4.5H13z"/>',
    B: '<circle cx="27" cy="10" r="2.5"/><path d="M27 13c5.5 3 8.5 8.2 7.2 14.5-.8 3.6-2.2 6-3.2 7.5H23c-1-1.5-2.4-3.9-3.2-7.5C18.5 21.2 21.5 16 27 13zM23 22l8 4M17 36h20v3.2H17zM14.5 40h25v3.5h-25z"/>',
    N: '<path d="M17.5 38.5l2.5-10.5-5-3.5 2.5-7 7.5-7.5 2 3c4.8.4 9.5 3.6 10.5 10.5.8 5.2-1 11.2-3 15H17.5zM23.5 18.5h2M14 39.5h26v4H14z"/>',
    P: '<circle cx="27" cy="16.5" r="5.5"/><path d="M21.5 24h11l1.8 11.5H19.7L21.5 24zM15.5 37h23v3.5h-23zM14 40.5h26v3H14z"/>',
  };

  // Interactive Tactical Positions for the 3 Preview Tabs
  const PREVIEW_BOARDS = {
    opening: {
      notationKey: "preview_opening_notation",
      from: [6, 4], // b5 -> f1 (actually White Bb5 capturing c6)
      to: [2, 2],   // c6
      pieces: {
        a8: "bR", d8: "bQ", e8: "bK", f8: "bB", g8: "bN", h8: "bR",
        b7: "bP", c7: "bP", d7: "bP", f7: "bP", g7: "bP", h7: "bP",
        a6: "bP", c6: "bN", e5: "bP",
        b5: "wB", e4: "wP", f3: "wN",
        a2: "wP", b2: "wP", c2: "wP", d2: "wP", f2: "wP", g2: "wP", h2: "wP",
        a1: "wR", b1: "wN", c1: "wB", d1: "wQ", e1: "wK", h1: "wR",
      },
      highlightSquares: ["b5", "c6"],
      targetSquare: "c6",
    },
    auction: {
      notationKey: "preview_auction_notation",
      pieces: {
        a8: "bR", c8: "bB", d8: "bQ", e8: "bK", f8: "bB", g8: "bN", h8: "bR",
        a7: "bP", b7: "bP", c7: "bP", f7: "bP", g7: "bP", h7: "bP",
        e6: "bP", d5: "bP",
        c4: "wP", d4: "wP", c3: "wN",
        a2: "wP", b2: "wP", e2: "wP", f2: "wP", g2: "wP", h2: "wP",
        a1: "wR", c1: "wB", d1: "wQ", e1: "wK", f1: "wB", g1: "wN", h1: "wR",
      },
      highlightSquares: ["d4", "d5", "e4", "e5"],
      targetSquare: "e4",
    },
    doctrine: {
      notationKey: "preview_doctrine_notation",
      pieces: {
        a8: "bR", d8: "bQ", f8: "bR", g8: "bK",
        a7: "bP", b7: "bP", c7: "bP", f7: "bP", g7: "bP", h7: "bP",
        c6: "bN", d6: "bP", e5: "bP",
        f5: "wN", c4: "wB", e4: "wP", d3: "wP",
        a2: "wP", b2: "wP", c2: "wP", f2: "wP", g2: "wP", h2: "wP",
        a1: "wR", d1: "wQ", f1: "wR", g1: "wK",
      },
      highlightSquares: ["f5", "d6", "e7"],
      targetSquare: "d6",
    },
  };

  const state = {
    lang: "tr",
    salon: "navy",
    nick: "",
    qmMode: "public",
    qmTc: "rapid",
    qmDoctrine: "knight",
    previewTab: "opening",
    arenaOpen: false,
  };

  function safeGetStorage(key, fallback) {
    try {
      const val = window.localStorage.getItem(key);
      return val !== null && val !== "" ? val : fallback;
    } catch (_e) {
      return fallback;
    }
  }

  function safeSetStorage(key, value) {
    try {
      window.localStorage.setItem(key, value);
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

  function applySalon(salonId) {
    const id = SALONS[salonId] ? salonId : "navy";
    state.salon = id;
    safeSetStorage(STORAGE_KEYS.salon, id);
    document.documentElement.setAttribute("data-salon", id);
    const metaTheme = document.getElementById("meta-theme-color");
    if (metaTheme) metaTheme.setAttribute("content", SALONS[id].bg);

    const mini = document.getElementById("salon-active-mini");
    if (mini) {
      mini.innerHTML = `<i style="background:${SALONS[id].bg}"></i><i style="background:${SALONS[id].accent}"></i>`;
    }

    document.querySelectorAll("[data-salon-option]").forEach((btn) => {
      const active = btn.getAttribute("data-salon-option") === id;
      btn.classList.toggle("is-active", active);
      btn.setAttribute("aria-checked", active ? "true" : "false");
    });
  }

  function updateNickDisplay() {
    const el = document.getElementById("nick-display");
    if (!el) return;
    el.textContent = state.nick ? state.nick : t("guest_badge");
  }

  function applyLanguage(langCode) {
    const code = I18N[langCode] ? langCode : "tr";
    state.lang = code;
    safeSetStorage(STORAGE_KEYS.lang, code);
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

    document.querySelectorAll(".lang-btn").forEach((btn) => {
      btn.classList.toggle("is-active", btn.getAttribute("data-lang") === code);
    });

    updateNickDisplay();
    renderDoctrinesGrid();
    renderPreviewBoard();
  }

  function renderDoctrinesGrid() {
    const grid = document.getElementById("doctrines-grid");
    if (!grid) return;
    const lang = state.lang;
    grid.innerHTML = DOCTRINES_DATA.map((doc) => {
      const seals = doc.seals[lang] || doc.seals.tr;
      const keys = ["Q", "W", "E"];
      return `
        <article class="doctrine-card" data-doctrine-card="${doc.id}">
          <div class="doc-card-head">
            <div class="doc-icon-wrap">
              <img src="${doc.icon}" alt="" width="24" height="24">
            </div>
            <h3 class="doc-name">${doc.name[lang] || doc.name.tr}</h3>
          </div>
          <p class="doc-crest">${doc.crest[lang] || doc.crest.tr}</p>
          <ul class="doc-seals">
            ${seals.map((label, i) => `<li><span class="seal-key">[${keys[i]}]</span><span>${label}</span></li>`).join("")}
          </ul>
          <button type="button" class="btn-doc-play" data-launch-doctrine="${doc.id}">${t("doc_play_btn")}</button>
        </article>
      `;
    }).join("");

    grid.querySelectorAll("[data-launch-doctrine]").forEach((btn) => {
      btn.addEventListener("click", () => {
        const docId = btn.getAttribute("data-launch-doctrine") || "knight";
        state.qmDoctrine = docId;
        const sel = document.getElementById("qm-doctrine");
        if (sel) sel.value = docId;
        launchArena({ mode: state.qmMode, tc: state.qmTc, doctrine: docId });
      });
    });
  }

  function renderPreviewBoard() {
    const svg = document.getElementById("arena-board-svg");
    const notationEl = document.getElementById("arena-notation-text");
    const drawer = document.getElementById("mini-preview-drawer");
    if (!svg) return;

    const spec = PREVIEW_BOARDS[state.previewTab] || PREVIEW_BOARDS.opening;
    if (notationEl) notationEl.textContent = t(spec.notationKey);
    if (drawer) drawer.hidden = true;

    const sqSize = 54;
    const files = ["a", "b", "c", "d", "e", "f", "g", "h"];
    const parts = [];

    for (let rank = 8; rank >= 1; rank--) {
      for (let fIdx = 0; fIdx < 8; fIdx++) {
        const file = files[fIdx];
        const sq = `${file}${rank}`;
        const x = fIdx * sqSize;
        const y = (8 - rank) * sqSize;
        const isLight = (fIdx + rank) % 2 === 1;
        const fill = isLight ? "var(--board-light)" : "var(--board-dark)";
        const isHighlight = spec.highlightSquares.includes(sq);
        const isTarget = sq === spec.targetSquare;

        parts.push(`<rect x="${x}" y="${y}" width="${sqSize}" height="${sqSize}" fill="${fill}"/>`);

        if (isHighlight) {
          parts.push(`<rect x="${x}" y="${y}" width="${sqSize}" height="${sqSize}" fill="rgba(245, 158, 11, ${isTarget ? 0.42 : 0.24})"/>`);
        }

        if (fIdx === 0) {
          const cf = isLight ? "var(--board-coord-light)" : "var(--board-coord-dark)";
          parts.push(`<text x="${x + 4}" y="${y + 13}" font-size="10" font-weight="700" fill="${cf}" opacity="0.88">${rank}</text>`);
        }
        if (rank === 1) {
          const cf = isLight ? "var(--board-coord-light)" : "var(--board-coord-dark)";
          parts.push(`<text x="${x + sqSize - 10}" y="${y + sqSize - 4}" font-size="10" font-weight="700" fill="${cf}" opacity="0.88">${file}</text>`);
        }

        const pCode = spec.pieces[sq];
        if (pCode) {
          const isWhite = pCode[0] === "w";
          const shape = PIECE_SHAPES[pCode[1]] || "";
          const pFill = isWhite ? "#FBF6EC" : "#1E222B";
          const pStroke = isWhite ? "#241E18" : "#D4C6A8";
          parts.push(
            `<g transform="translate(${x}, ${y})" fill="${pFill}" stroke="${pStroke}" stroke-width="1.8" stroke-linejoin="round" stroke-linecap="round">${shape}</g>`
          );
        }

        if (isTarget) {
          parts.push(
            `<g class="board-target-sq" data-target-sq="${sq}" role="button" tabindex="0" aria-label="${t("board_click_hint")} ${sq}">` +
              `<rect class="target-ring" x="${x + 2}" y="${y + 2}" width="${sqSize - 4}" height="${sqSize - 4}" rx="4" fill="transparent" stroke="#F59E0B" stroke-width="2.5"/>` +
              `</g>`
          );
        }
      }
    }

    svg.innerHTML = parts.join("");

    const targetEl = svg.querySelector(".board-target-sq");
    if (targetEl) {
      targetEl.addEventListener("click", openMiniPreview);
      targetEl.addEventListener("keydown", (e) => {
        if (e.key === "Enter" || e.key === " ") {
          e.preventDefault();
          openMiniPreview();
        }
      });
    }
  }

  function openMiniPreview() {
    const drawer = document.getElementById("mini-preview-drawer");
    const tagEl = document.getElementById("mini-preview-tag");
    const bodyEl = document.getElementById("mini-preview-body");
    if (!drawer || !tagEl || !bodyEl) return;

    drawer.hidden = false;
    if (state.previewTab === "opening") {
      tagEl.textContent = t("preview_duel_tag");
      const opts = t("preview_duel_opts");
      const correctIdx = 1;
      bodyEl.innerHTML = `
        <p class="mini-q-text">${t("preview_duel_q")}</p>
        <div class="mini-options">
          ${opts.map((opt, idx) => `<button type="button" class="mini-opt-btn" data-opt-idx="${idx}">${opt}</button>`).join("")}
        </div>
        <p class="mini-result" id="mini-result-text"></p>
      `;
      bodyEl.querySelectorAll(".mini-opt-btn").forEach((btn) => {
        btn.addEventListener("click", () => {
          const idx = Number(btn.getAttribute("data-opt-idx"));
          bodyEl.querySelectorAll(".mini-opt-btn").forEach((b) => {
            b.classList.remove("is-correct", "is-wrong");
          });
          const resEl = document.getElementById("mini-result-text");
          if (idx === correctIdx) {
            btn.classList.add("is-correct");
            if (resEl) resEl.textContent = t("preview_duel_correct");
          } else {
            btn.classList.add("is-wrong");
            if (resEl) resEl.textContent = t("preview_duel_wrong");
          }
        });
      });
    } else if (state.previewTab === "auction") {
      tagEl.textContent = t("preview_auction_tag");
      bodyEl.innerHTML = `
        <p class="mini-q-text">${t("preview_auction_q")}</p>
        <div class="mini-bid-row">
          ${[0, 5, 10, 15].map((bid) => `<button type="button" class="mini-chip-btn" data-bid="${bid}">${bid}s</button>`).join("")}
        </div>
        <p class="mini-result" id="mini-result-text"></p>
      `;
      bodyEl.querySelectorAll(".mini-chip-btn").forEach((btn) => {
        btn.addEventListener("click", () => {
          bodyEl.querySelectorAll(".mini-chip-btn").forEach((b) => b.classList.remove("is-selected"));
          btn.classList.add("is-selected");
          const bid = btn.getAttribute("data-bid") || "0";
          const resEl = document.getElementById("mini-result-text");
          if (resEl) resEl.textContent = t("preview_auction_result").replace("{bid}", bid);
        });
      });
    } else {
      tagEl.textContent = t("preview_doctrine_tag");
      const doc = DOCTRINES_DATA[0];
      const seals = doc.seals[state.lang] || doc.seals.tr;
      const keys = ["Q", "W", "E"];
      bodyEl.innerHTML = `
        <p class="mini-q-text">${t("preview_doctrine_q")}</p>
        <div class="mini-seal-row">
          ${seals.map((s, idx) => `<button type="button" class="mini-chip-btn" data-seal="${idx}">[${keys[idx]}] ${s}</button>`).join("")}
        </div>
        <p class="mini-result" id="mini-result-text"></p>
      `;
      bodyEl.querySelectorAll(".mini-chip-btn").forEach((btn) => {
        btn.addEventListener("click", () => {
          bodyEl.querySelectorAll(".mini-chip-btn").forEach((b) => b.classList.remove("is-selected"));
          btn.classList.add("is-selected");
          const idx = Number(btn.getAttribute("data-seal"));
          const resEl = document.getElementById("mini-result-text");
          if (resEl) resEl.textContent = `[${keys[idx]}] ${seals[idx]} — OK`;
        });
      });
    }
  }

  function buildArenaUrl(opts) {
    const params = new URLSearchParams();
    params.set("launch", "1");
    params.set("mode", opts.mode || state.qmMode || "public");
    params.set("tc", opts.tc || state.qmTc || "rapid");
    params.set("doctrine", opts.doctrine || state.qmDoctrine || "knight");
    params.set("lang", state.lang);
    params.set("salon", state.salon);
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

    if (loader) loader.classList.remove("is-hidden");
    if (fill) fill.style.width = "8%";
    if (pct) pct.textContent = "8%";

    const targetUrl = buildArenaUrl(opts);
    frame.src = targetUrl;
  }

  function closeArena() {
    const overlay = document.getElementById("arena-overlay");
    const frame = document.getElementById("arena-frame");
    if (!overlay || !frame) return;

    state.arenaOpen = false;
    document.body.classList.remove("arena-open");
    overlay.hidden = true;
    frame.src = "about:blank";
  }

  function closeAllPopovers() {
    const nickPop = document.getElementById("nick-popover");
    const nickBtn = document.getElementById("nick-trigger");
    const salonMenu = document.getElementById("salon-menu");
    const salonBtn = document.getElementById("salon-trigger");
    if (nickPop) nickPop.hidden = true;
    if (nickBtn) nickBtn.setAttribute("aria-expanded", "false");
    if (salonMenu) salonMenu.hidden = true;
    if (salonBtn) salonBtn.setAttribute("aria-expanded", "false");
  }

  function bindEvents() {
    // Active Nav Tab highlight
    document.querySelectorAll("[data-nav-link]").forEach((link) => {
      link.addEventListener("click", () => {
        const target = link.getAttribute("data-nav-link");
        document.querySelectorAll(".nav-tab").forEach((tab) => {
          tab.classList.toggle("is-active", tab.getAttribute("data-nav-link") === target);
        });
      });
    });

    // Language pills
    document.querySelectorAll(".lang-btn").forEach((btn) => {
      btn.addEventListener("click", () => {
        applyLanguage(btn.getAttribute("data-lang") || "tr");
      });
    });

    // Salon dropdown
    const salonTrigger = document.getElementById("salon-trigger");
    const salonMenu = document.getElementById("salon-menu");
    if (salonTrigger && salonMenu) {
      salonTrigger.addEventListener("click", (e) => {
        e.stopPropagation();
        const willOpen = salonMenu.hidden;
        closeAllPopovers();
        salonMenu.hidden = !willOpen;
        salonTrigger.setAttribute("aria-expanded", willOpen ? "true" : "false");
      });
    }
    document.querySelectorAll("[data-salon-option]").forEach((btn) => {
      btn.addEventListener("click", () => {
        applySalon(btn.getAttribute("data-salon-option") || "navy");
        closeAllPopovers();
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
        closeAllPopovers();
        nickPop.hidden = !willOpen;
        nickTrigger.setAttribute("aria-expanded", willOpen ? "true" : "false");
        if (willOpen) {
          nickInput.value = state.nick;
          nickInput.focus();
        }
      });
      const saveNick = () => {
        state.nick = sanitizeNick(nickInput.value);
        safeSetStorage(STORAGE_KEYS.nick, state.nick);
        updateNickDisplay();
        closeAllPopovers();
      };
      if (nickSave) nickSave.addEventListener("click", saveNick);
      nickInput.addEventListener("keydown", (e) => {
        if (e.key === "Enter") saveNick();
        if (e.key === "Escape") closeAllPopovers();
      });
    }

    document.addEventListener("click", (e) => {
      if (!e.target.closest(".salon-wrap") && !e.target.closest(".nick-wrap")) {
        closeAllPopovers();
      }
    });

    // Hero primary CTA buttons
    document.querySelectorAll("[data-launch-mode]").forEach((btn) => {
      btn.addEventListener("click", () => {
        const mode = btn.getAttribute("data-launch-mode") || "public";
        launchArena({ mode, tc: state.qmTc, doctrine: state.qmDoctrine });
      });
    });

    // Quick Match bar controls
    document.querySelectorAll("[data-qm-mode]").forEach((btn) => {
      btn.addEventListener("click", () => {
        const mode = btn.getAttribute("data-qm-mode") || "public";
        state.qmMode = mode;
        document.querySelectorAll("[data-qm-mode]").forEach((b) => {
          const active = b.getAttribute("data-qm-mode") === mode;
          b.classList.toggle("is-active", active);
          b.setAttribute("aria-selected", active ? "true" : "false");
        });
      });
    });

    const tcSelect = document.getElementById("qm-tc");
    if (tcSelect) {
      tcSelect.addEventListener("change", () => {
        state.qmTc = tcSelect.value;
      });
    }

    const docSelect = document.getElementById("qm-doctrine");
    if (docSelect) {
      docSelect.addEventListener("change", () => {
        state.qmDoctrine = docSelect.value;
      });
    }

    const qmStart = document.getElementById("btn-qm-start");
    if (qmStart) {
      qmStart.addEventListener("click", () => {
        launchArena({ mode: state.qmMode, tc: state.qmTc, doctrine: state.qmDoctrine });
      });
    }

    // Live Arena Portal preview tabs
    document.querySelectorAll("[data-preview-tab]").forEach((btn) => {
      btn.addEventListener("click", () => {
        const tab = btn.getAttribute("data-preview-tab") || "opening";
        state.previewTab = tab;
        document.querySelectorAll("[data-preview-tab]").forEach((b) => {
          const active = b.getAttribute("data-preview-tab") === tab;
          b.classList.toggle("is-active", active);
          b.setAttribute("aria-selected", active ? "true" : "false");
        });
        renderPreviewBoard();
      });
    });

    const miniClose = document.getElementById("mini-preview-close");
    if (miniClose) {
      miniClose.addEventListener("click", () => {
        const drawer = document.getElementById("mini-preview-drawer");
        if (drawer) drawer.hidden = true;
      });
    }

    const enterArenaBtn = document.getElementById("btn-arena-enter");
    if (enterArenaBtn) {
      enterArenaBtn.addEventListener("click", () => {
        launchArena({ mode: state.qmMode, tc: state.qmTc, doctrine: state.qmDoctrine });
      });
    }

    // Exit arena overlay button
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
        tc: state.qmTc,
        doctrine: state.qmDoctrine,
        room: room || "",
        tab: tab || "",
        ws: ws || "",
      });
    }
  }

  function init() {
    state.salon = safeGetStorage(STORAGE_KEYS.salon, "navy");
    state.lang = safeGetStorage(STORAGE_KEYS.lang, "tr");
    state.nick = sanitizeNick(safeGetStorage(STORAGE_KEYS.nick, ""));

    applySalon(state.salon);
    applyLanguage(state.lang);
    bindEvents();
    handleIncomingInvite();
  }

  window.LoreConquestPortal = {
    launchArena,
    closeArena,
    applySalon,
    applyLanguage,
    buildArenaUrl,
  };

  if (document.readyState === "loading") {
    document.addEventListener("DOMContentLoaded", init);
  } else {
    init();
  }
}());

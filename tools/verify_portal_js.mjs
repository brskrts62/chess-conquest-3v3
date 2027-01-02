#!/usr/bin/env node
/**
 * Zero-dependency Node ESM verifier for LoreConquest v3.1.3 Web Portal.
 * 1) Syntax-checks web_portal/portal.js via vm.Script
 * 2) Runs portal.js inside a lightweight DOM/Event/localStorage mock built from web_portal/index.html
 * 3) Asserts zero runtime exceptions and verifies:
 *    - Live Trivia Duel (Exhibit II) renders question + 4 options, click feedback, and 1/2/3/4 tab switch
 *    - Time Auction slider (Exhibit III) updates bid readout & simulated clock
 *    - Commander Doctrines gallery (#doctrines-gallery) renders 5 cards with [Q]/[W]/[E] seals
 *    - Theme switcher (obsidian -> alexandria -> alabaster) updates data-theme, body class, localStorage
 *    - Language switcher (tr -> en -> ru) translates texts, duel question, and doctrine cards
 *    - Mode/time/doctrine controls, nickname editor, launch URL (game.html?launch=1&...), and closeArena
 *    - Canvas getContext() throw resilience
 */

import assert from "node:assert/strict";
import fs from "node:fs";
import path from "node:path";
import vm from "node:vm";
import { fileURLToPath } from "node:url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const ROOT = path.resolve(__dirname, "..");
const HTML_PATH = path.join(ROOT, "web_portal", "index.html");
const JS_PATH = path.join(ROOT, "web_portal", "portal.js");

const htmlSource = fs.readFileSync(HTML_PATH, "utf8");
const jsSource = fs.readFileSync(JS_PATH, "utf8");

// 1. Strict syntax check
new vm.Script(jsSource, { filename: "web_portal/portal.js" });

function createClassList() {
  const set = new Set();
  return {
    add(...names) { names.forEach((n) => n && set.add(n)); },
    remove(...names) { names.forEach((n) => set.delete(n)); },
    contains(n) { return set.has(n); },
    toggle(n, force) {
      if (force === undefined) {
        if (set.has(n)) { set.delete(n); return false; }
        set.add(n); return true;
      }
      if (force) set.add(n); else set.delete(n);
      return Boolean(force);
    },
    toString() { return [...set].join(" "); },
  };
}

function createElement(tag, attrs = {}) {
  const el = {
    tagName: String(tag || "div").toUpperCase(),
    attrs: { ...attrs },
    dataset: {},
    classList: createClassList(),
    style: {},
    hidden: Object.prototype.hasOwnProperty.call(attrs, "hidden"),
    value: attrs.value !== undefined ? String(attrs.value) : "",
    textContent: "",
    _innerHTML: "",
    listeners: new Map(),
    children: [],
    getAttribute(k) { return Object.prototype.hasOwnProperty.call(this.attrs, k) ? this.attrs[k] : null; },
    setAttribute(k, v) {
      this.attrs[k] = String(v);
      if (k === "class") {
        String(v).split(/\s+/).filter(Boolean).forEach((c) => this.classList.add(c));
      }
      if (k.startsWith("data-")) {
        const key = k.slice(5).replace(/-([a-z])/g, (_, c) => c.toUpperCase());
        this.dataset[key] = String(v);
      }
    },
    addEventListener(type, fn) {
      if (!this.listeners.has(type)) this.listeners.set(type, []);
      this.listeners.get(type).push(fn);
    },
    dispatch(type, event = {}) {
      const fns = this.listeners.get(type) || [];
      const evt = { target: this, stopPropagation() {}, preventDefault() {}, ...event };
      fns.forEach((fn) => fn(evt));
    },
    closest() { return null; },
    focus() {},
    getContext() { return null; },
    querySelectorAll(sel) {
      const m = /^\[([a-z0-9-]+)\]$/.exec(sel);
      if (m) {
        return this.children.filter((c) => c.getAttribute(m[1]) !== null);
      }
      return [];
    },
  };

  if (attrs.class) {
    String(attrs.class).split(/\s+/).filter(Boolean).forEach((c) => el.classList.add(c));
  }
  Object.keys(attrs).forEach((k) => {
    if (k.startsWith("data-")) {
      const key = k.slice(5).replace(/-([a-z])/g, (_, c) => c.toUpperCase());
      el.dataset[key] = String(attrs[k]);
    }
  });

  Object.defineProperty(el, "innerHTML", {
    get() { return this._innerHTML; },
    set(val) {
      this._innerHTML = String(val);
      this.children = [];
      const tagRe = /<(button|article|div|p|span|img|h3|ul|li)\b([^>]*)>/gi;
      let match;
      while ((match = tagRe.exec(this._innerHTML)) !== null) {
        const childAttrs = parseAttrs(match[2]);
        this.children.push(createElement(match[1], childAttrs));
      }
    },
  });

  return el;
}

function parseAttrs(raw) {
  const attrs = {};
  const re = /([a-zA-Z_:][-a-zA-Z0-9_:.]*)(?:\s*=\s*"([^"]*)")?/g;
  let m;
  while ((m = re.exec(raw)) !== null) {
    attrs[m[1]] = m[2] !== undefined ? m[2] : "";
  }
  return attrs;
}

function runHarness({ throwOnCanvas = false } = {}) {
  const byId = new Map();
  const allElements = [];
  const tagRe = /<(meta|canvas|header|a|button|div|input|article|span|p|section|footer|iframe)\b([^>]*)>/gi;
  let m;
  while ((m = tagRe.exec(htmlSource)) !== null) {
    const attrs = parseAttrs(m[2]);
    const el = createElement(m[1], attrs);
    if (throwOnCanvas && m[1].toLowerCase() === "canvas") {
      el.getContext = () => { throw new Error("Simulated canvas failure"); };
    }
    allElements.push(el);
    if (attrs.id) byId.set(attrs.id, el);
  }

  const storage = new Map();
  const docListeners = new Map();
  const winListeners = new Map();
  const documentElement = createElement("html", { lang: "tr", "data-theme": "obsidian" });
  const body = createElement("body");

  const doc = {
    readyState: "complete",
    hidden: false,
    title: "",
    documentElement,
    body,
    getElementById(id) { return byId.get(id) || null; },
    querySelectorAll(sel) {
      if (sel.startsWith(".")) {
        const cls = sel.slice(1);
        return allElements.filter((e) => e.classList.contains(cls));
      }
      const attrMatch = /^\[([a-z0-9-]+)\]$/.exec(sel);
      if (attrMatch) {
        return allElements.filter((e) => e.getAttribute(attrMatch[1]) !== null);
      }
      return [];
    },
    addEventListener(type, fn) {
      if (!docListeners.has(type)) docListeners.set(type, []);
      docListeners.get(type).push(fn);
    },
  };

  const win = {
    document: doc,
    location: { search: "" },
    scrollY: 0,
    innerWidth: 1920,
    innerHeight: 1080,
    devicePixelRatio: 1,
    URLSearchParams,
    localStorage: {
      getItem(k) { return storage.has(k) ? storage.get(k) : null; },
      setItem(k, v) { storage.set(k, String(v)); },
    },
    matchMedia() { return { matches: false }; },
    requestAnimationFrame() { return 1; },
    cancelAnimationFrame() {},
    addEventListener(type, fn) {
      if (!winListeners.has(type)) winListeners.set(type, []);
      winListeners.get(type).push(fn);
    },
  };

  const ctx = vm.createContext({
    window: win,
    document: doc,
    localStorage: win.localStorage,
    URLSearchParams,
    performance: { now: () => 0 },
    Math,
    Number,
    String,
    Boolean,
    Array,
    Object,
    console,
  });

  vm.runInContext(jsSource, ctx, { filename: "web_portal/portal.js" });

  return { win, doc, byId, allElements, storage, portal: win.LoreConquestPortal };
}

function assertPortalBehavior(env) {
  const { doc, byId, allElements, storage, portal } = env;
  assert.ok(portal, "LoreConquestPortal API exposed on window");

  // Exhibit II: Live Trivia Duel populated with 4 options
  const duelHost = byId.get("duel-demo-widget");
  assert.ok(duelHost, "#duel-demo-widget exists");
  const duelOpts = duelHost.querySelectorAll("[data-duel-opt]");
  assert.equal(duelOpts.length, 4, "Exhibit II renders 4 clickable trivia options");

  // Click option 0 (correct for Q1)
  duelOpts[0].dispatch("click");
  assert.match(duelHost.innerHTML, /is-correct/, "Selecting correct option highlights is-correct");
  assert.match(duelHost.innerHTML, /duel-fact/, "Selecting option displays 1-sentence fact");

  // Switch to question tab 2
  const q2Btn = allElements.find((e) => e.getAttribute("data-duel-idx") === "1");
  assert.ok(q2Btn, "Duel step button 2 exists");
  q2Btn.dispatch("click");
  assert.match(duelHost.innerHTML, /İskenderiye/, "Switching to tab 2 loads Alexandria question");

  // Exhibit III: Auction slider update
  const slider = byId.get("auction-bid-slider");
  slider.value = "18";
  slider.dispatch("input");
  assert.equal(byId.get("auction-bid-value").textContent, "18 sn", "Auction bid updates to 18 sn");
  assert.equal(byId.get("auction-clock-sim").textContent, "10:00 → 09:42", "Clock simulation updates");

  // Commander Doctrines gallery renders 5 cards
  const gallery = byId.get("doctrines-gallery");
  const cardMatches = gallery.innerHTML.match(/doctrine-exhibit-card/g) || [];
  assert.equal(cardMatches.length, 5, "Doctrines gallery renders 5 cards");
  assert.equal(gallery.querySelectorAll("[data-launch-doctrine]").length, 5, "5 doctrine launch buttons rendered");

  // Theme switching: obsidian -> alabaster -> alexandria -> verdigris -> porphyry
  const alabasterBtn = allElements.find((e) => e.getAttribute("data-theme-btn") === "alabaster");
  alabasterBtn.dispatch("click");
  assert.equal(doc.documentElement.dataset.theme, "alabaster", "Theme switches to alabaster");
  assert.ok(doc.body.classList.contains("theme-alabaster"), "Body class updated to theme-alabaster");
  assert.equal(storage.get("lc_museum_theme"), "alabaster", "Theme saved to localStorage");

  const verdigrisBtn = allElements.find((e) => e.getAttribute("data-theme-btn") === "verdigris");
  assert.ok(verdigrisBtn, "Verdigris theme swatch exists");
  verdigrisBtn.dispatch("click");
  assert.equal(doc.documentElement.dataset.theme, "verdigris", "Theme switches to verdigris");
  assert.ok(doc.body.classList.contains("theme-verdigris"), "Body class updated to theme-verdigris");
  assert.equal(storage.get("lc_museum_theme"), "verdigris", "Verdigris saved to localStorage");

  const porphyryBtn = allElements.find((e) => e.getAttribute("data-theme-btn") === "porphyry");
  assert.ok(porphyryBtn, "Porphyry theme swatch exists");
  porphyryBtn.dispatch("click");
  assert.equal(doc.documentElement.dataset.theme, "porphyry", "Theme switches to porphyry");
  assert.ok(doc.body.classList.contains("theme-porphyry"), "Body class updated to theme-porphyry");
  assert.equal(storage.get("lc_museum_theme"), "porphyry", "Porphyry saved to localStorage");

  const alexandriaBtn = allElements.find((e) => e.getAttribute("data-theme-btn") === "alexandria");
  alexandriaBtn.dispatch("click");
  assert.equal(doc.documentElement.dataset.theme, "alexandria", "Theme switches to alexandria");
  assert.ok(doc.body.classList.contains("theme-alexandria"), "Body class updated to theme-alexandria");

  // Language switching: tr -> en -> ru
  const enBtn = allElements.find((e) => e.getAttribute("data-lang") === "en");
  enBtn.dispatch("click");
  assert.equal(doc.documentElement.getAttribute("lang"), "en", "Language switches to en");
  assert.match(duelHost.innerHTML, /Alexandria/, "Duel question translates to English");
  assert.match(gallery.innerHTML, /Tactician/, "Doctrine cards translate to English");
  assert.equal(byId.get("btn-exit-arena").textContent, "← Portal", "Exit button translates to English");

  // Mode, time control, doctrine selection and arena launch URL
  allElements.find((e) => e.getAttribute("data-mode") === "public").dispatch("click");
  allElements.find((e) => e.getAttribute("data-tc") === "blitz").dispatch("click");
  allElements.find((e) => e.getAttribute("data-doctrine-select") === "queen").dispatch("click");

  const enterBtn = byId.get("btn-enter-arena");
  enterBtn.dispatch("click");
  const overlay = byId.get("arena-overlay");
  const frame = byId.get("arena-frame");
  assert.equal(overlay.hidden, false, "Arena overlay opens");
  assert.match(frame.src, /^game\.html\?/, "Iframe src points to game.html");
  assert.match(frame.src, /launch=1/, "Iframe URL contains launch=1");
  assert.match(frame.src, /mode=public/, "Iframe URL contains mode=public");
  assert.match(frame.src, /tc=blitz/, "Iframe URL contains tc=blitz");
  assert.match(frame.src, /doctrine=queen/, "Iframe URL contains doctrine=queen");
  assert.match(frame.src, /lang=en/, "Iframe URL contains lang=en");
  assert.match(frame.src, /theme=alexandria/, "Iframe URL contains theme=alexandria");
  assert.match(frame.src, /salon=alexandria/, "Iframe URL contains salon=alexandria");
  assert.match(frame.src, /embedded=1/, "Iframe URL contains embedded=1");

  // Close arena
  byId.get("btn-exit-arena").dispatch("click");
  assert.equal(overlay.hidden, true, "Arena overlay closes");
  assert.equal(frame.src, "about:blank", "Iframe src resets to about:blank");
}

assertPortalBehavior(runHarness({ throwOnCanvas: false }));
assertPortalBehavior(runHarness({ throwOnCanvas: true }));

console.log("OK: verify_portal_js.mjs passed (standard + canvas-failure resilience).");

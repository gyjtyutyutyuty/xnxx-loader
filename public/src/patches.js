import { MANIFEST } from "../patches/manifest.js";
import { feedInfo, loadFeed, patchHref } from "./feed.js";

const STORAGE_KEY = "xnxx.loader.active.v1";

const state = {
  packages: [],
  filter: "all",
  loaded: false,
  active: new Set(loadActive()),
  busy: new Set(),
  feed: null,
};

export async function loadPatches({ onCount, onSession, onFeed } = {}) {
  const feed = await loadFeed();
  state.feed = feed;
  const source = feed?.manifest ?? MANIFEST;
  state.packages = Array.isArray(source.packages) ? source.packages : [];
  state.loaded = true;
  onCount?.(state.packages.length);
  onFeed?.(feedInfo());
  onSession?.(sessionSnapshot());
  return state.packages;
}

export function renderPatches(container, { filter = state.filter, onToast, onSession } = {}) {
  state.filter = filter;
  container.replaceChildren();

  const items = state.packages.filter((pkg) => matches(pkg, filter));

  if (!state.loaded) {
    for (let i = 0; i < 3; i += 1) {
      const card = document.createElement("div");
      card.className = "card skeleton";
      container.append(card);
    }
    return;
  }

  if (!items.length) {
    const empty = document.createElement("div");
    empty.className = "card";
    empty.innerHTML =
      '<div class="card-body"><div class="card-name">no packages</div><div class="card-meta"><span class="mini">manifest empty</span></div></div>';
    container.append(empty);
    return;
  }

  items.forEach((pkg, index) => {
    const card = document.createElement("article");
    card.className = "card";
    card.dataset.id = pkg.id;
    card.style.animationDelay = `${Math.min(index * 35, 280)}ms`;

    const art = document.createElement("div");
    art.className = "card-art";
    if (pkg.preview) {
      const img = document.createElement("img");
      img.src = pkg.preview;
      img.alt = pkg.name;
      img.loading = "lazy";
      art.append(img);
    } else {
      const glyph = document.createElement("span");
      glyph.className = "glyph";
      glyph.textContent = "XNXX";
      art.append(glyph);
    }
    const armedDot = document.createElement("span");
    armedDot.className = "armed-dot";
    armedDot.textContent = "✓";
    art.append(armedDot);

    const body = document.createElement("div");
    body.className = "card-body";

    const top = document.createElement("div");
    top.className = "card-top";
    const name = document.createElement("span");
    name.className = "card-name";
    name.textContent = pkg.name;
    const size = document.createElement("span");
    size.className = "card-size";
    size.textContent = formatBytes(pkg.size);
    top.append(name, size);

    const meta = document.createElement("div");
    meta.className = "card-meta";
    const scope = document.createElement("span");
    scope.className = "mini";
    scope.textContent = pkg.scope ?? "FF MAX";
    const tags = (pkg.tags ?? []).slice(0, 2).map((tag) => {
      const chip = document.createElement("span");
      chip.className = "mini";
      chip.textContent = tag;
      return chip;
    });
    meta.append(scope, ...tags);

    const actions = document.createElement("div");
    actions.className = "card-actions";

    const arm = document.createElement("button");
    arm.type = "button";
    arm.className = "arm glass";
    arm.setAttribute("role", "switch");
    arm.setAttribute("aria-checked", "false");
    arm.innerHTML =
      '<span class="switch"><i class="knob"></i></span><span class="arm-label">Arm</span>';

    const download = document.createElement("a");
    download.className = "mini-btn glass";
    download.href = patchHref(pkg.file);
    download.download = pkg.file;
    download.textContent = "Download";
    download.addEventListener("click", () => onToast?.(`${pkg.name} · ${pkg.file}`));

    const sha = document.createElement("button");
    sha.className = "mini-btn glass";
    sha.type = "button";
    sha.textContent = "SHA";
    sha.title = pkg.sha256;
    sha.addEventListener("click", async () => {
      try {
        await navigator.clipboard.writeText(pkg.sha256);
        onToast?.(`sha256 copied · ${pkg.sha256.slice(0, 12)}…`);
      } catch {
        onToast?.(pkg.sha256.slice(0, 24) + "…");
      }
    });

    arm.addEventListener("click", () => toggle(pkg, card, { onToast, onSession }));
    actions.append(arm, download, sha);
    body.append(top, meta, actions);
    card.append(art, body);
    container.append(card);
    paintCard(card, pkg);
  });
}

export function restoreAll({ onToast, onSession } = {}) {
  const count = state.active.size;
  state.active.clear();
  persist();
  document.querySelectorAll(".cards .card").forEach((card) => {
    const pkg = state.packages.find((entry) => entry.id === card.dataset.id);
    if (pkg) paintCard(card, pkg);
  });
  onSession?.(sessionSnapshot());
  onToast?.(count ? `restored ${count} package${count === 1 ? "" : "s"}` : "nothing armed");
}

export function sessionSnapshot() {
  const active = state.packages.filter((pkg) => state.active.has(pkg.id));
  return {
    count: active.length,
    bytes: active.reduce((sum, pkg) => sum + pkg.size, 0),
    total: state.packages.length,
  };
}

async function toggle(pkg, card, { onToast, onSession } = {}) {
  if (state.busy.has(pkg.id)) return;

  if (state.active.has(pkg.id)) {
    state.active.delete(pkg.id);
    persist();
    paintCard(card, pkg);
    onSession?.(sessionSnapshot());
    onToast?.(`${pkg.name} restored`);
    return;
  }

  state.busy.add(pkg.id);
  card.dataset.state = "busy";
  paintCard(card, pkg);

  try {
    const response = await fetch(patchHref(pkg.file), { cache: "no-store" });
    if (!response.ok) throw new Error(`HTTP ${response.status}`);
    const buffer = await response.arrayBuffer();
    if (buffer.byteLength !== pkg.size) {
      throw new Error(`size ${buffer.byteLength} ≠ ${pkg.size}`);
    }
    const digest = await digestHex(buffer);
    if (digest && digest !== pkg.sha256) {
      throw new Error("sha256 mismatch");
    }
    state.active.add(pkg.id);
    persist();
    delete card.dataset.state;
    paintCard(card, pkg);
    onSession?.(sessionSnapshot());
    onToast?.(`${pkg.name} armed · ${digest ? "sha ok" : "size ok"}`);
  } catch (error) {
    card.dataset.state = "error";
    paintCard(card, pkg);
    window.setTimeout(() => delete card.dataset.state, 1600);
    onToast?.(`${pkg.name} refused · ${error.message}`);
  } finally {
    state.busy.delete(pkg.id);
    paintCard(card, pkg);
  }
}

function matches(pkg, filter) {
  if (!filter || filter === "all") return true;
  if (filter === "max") return pkg.scope === "FF MAX";
  if (filter === "normal") return pkg.scope === "FF NORMAL";
  return pkg.tags?.includes(filter);
}

function paintCard(card, pkg) {
  const active = state.active.has(pkg.id);
  const busy = state.busy.has(pkg.id);
  card.classList.toggle("is-active", active);
  const arm = card.querySelector(".arm");
  const label = card.querySelector(".arm-label");
  if (!arm || !label) return;
  arm.setAttribute("aria-checked", String(active));
  arm.disabled = busy;
  label.textContent = busy ? "Verify" : active ? "Armed" : "Arm";
}

async function digestHex(buffer) {
  if (!globalThis.crypto?.subtle) return null;
  const digest = await globalThis.crypto.subtle.digest("SHA-256", buffer);
  return Array.from(new Uint8Array(digest))
    .map((byte) => byte.toString(16).padStart(2, "0"))
    .join("");
}

function loadActive() {
  try {
    const raw = localStorage.getItem(STORAGE_KEY);
    const parsed = JSON.parse(raw ?? "[]");
    return Array.isArray(parsed) ? parsed.filter((id) => typeof id === "string") : [];
  } catch {
    return [];
  }
}

function persist() {
  try {
    localStorage.setItem(STORAGE_KEY, JSON.stringify(Array.from(state.active)));
  } catch {
    /* private mode: the session stays in memory */
  }
}

export function formatBytes(bytes) {
  if (!Number.isFinite(bytes) || bytes <= 0) return "—";
  if (bytes < 1024) return `${bytes} B`;
  if (bytes < 1024 * 1024) return `${(bytes / 1024).toFixed(0)} KB`;
  return `${(bytes / (1024 * 1024)).toFixed(2)} MB`;
}

import { createStage } from "./scene.js";
import {
  detectDevice,
  formatVersion,
  latest,
  majors,
  minorsFor,
  patchesFor,
  representative,
  resolve,
  routes,
  statusClass,
} from "./compat.js";
import { formatBytes, loadPatches, renderPatches, restoreAll, sessionSnapshot } from "./patches.js";

const el = {
  bg: document.getElementById("bg"),
  bgToggle: document.getElementById("bg-toggle"),
  major: document.getElementById("major"),
  minor: document.getElementById("minor"),
  patch: document.getElementById("patch"),
  detect: document.getElementById("detect"),
  latest: document.getElementById("latest"),
  routeState: document.getElementById("route-state"),
  routeRange: document.getElementById("route-range"),
  routeChain: document.getElementById("route-chain"),
  routeSandbox: document.getElementById("route-sandbox"),
  routeContainer: document.getElementById("route-container"),
  routeGroup: document.getElementById("route-group"),
  routeBuilds: document.getElementById("route-builds"),
  routeNote: document.getElementById("route-note"),
  routeTag: document.getElementById("route-tag"),
  matrix: document.getElementById("matrix"),
  cardsMax: document.getElementById("cards-max"),
  cardsNormal: document.getElementById("cards-normal"),
  countMax: document.getElementById("count-max"),
  countNormal: document.getElementById("count-normal"),
  countTag: document.getElementById("count-tag"),
  feedTag: document.getElementById("feed-tag"),
  session: document.getElementById("session"),
  sessionCount: document.getElementById("session-count"),
  sessionMeter: document.getElementById("session-meter"),
  sessionSize: document.getElementById("session-size"),
  restore: document.getElementById("restore"),
  deviceLabel: document.getElementById("device-label"),
  heroHint: document.querySelector(".hero-hint"),
  modelStatus: document.getElementById("model-status"),
  toast: document.getElementById("toast"),
};

let toastTimer = 0;
let stage = null;
let version = { ...latest() };

boot();

function boot() {
  populateMajors();
  populateMinors(version.major);
  populatePatches();
  syncSelects();
  renderRoute();
  renderMatrix();

  el.major.addEventListener("change", () => {
    version.major = Number(el.major.value);
    version.minor = Math.min(version.minor, minorsFor(version.major).at(-1) ?? 0);
    populateMinors(version.major);
    syncSelects();
    renderRoute();
    renderMatrix();
  });
  el.minor.addEventListener("change", () => {
    version.minor = Number(el.minor.value);
    renderRoute();
    renderMatrix();
  });
  el.patch.addEventListener("change", () => {
    version.patch = Number(el.patch.value);
    renderRoute();
    renderMatrix();
  });

  el.detect.addEventListener("click", () => {
    const detected = detectDevice();
    if (!detected) {
      toast("not an iOS user agent · pick the build by hand");
      return;
    }
    version = detected;
    if (!majors().includes(version.major)) {
      toast(`iOS ${formatVersion(version)} is outside the table`);
    }
    if (majors().includes(version.major)) {
      populateMinors(version.major);
      version.minor = Math.min(version.minor, minorsFor(version.major).at(-1) ?? 0);
      version.patch = Math.min(version.patch, 10);
    }
    syncSelects();
    renderRoute();
    renderMatrix();
    toast(`detected iOS ${formatVersion(version)}`);
  });

  el.latest.addEventListener("click", () => {
    version = { ...latest() };
    populateMinors(version.major);
    syncSelects();
    renderRoute();
    renderMatrix();
  });

  el.restore.addEventListener("click", () => {
    restoreAll({ onToast: toast, onSession: updateSession });
  });

  el.bgToggle.addEventListener("click", () => {
    const visible = el.bgToggle.getAttribute("aria-pressed") === "true";
    el.bgToggle.setAttribute("aria-pressed", String(!visible));
    document.body.classList.toggle("bg-off", visible);
  });

  rotateBackground();
  setDeviceChip();
  loadLibrary();
  initEffects();

  stage = createStage(document.getElementById("stage"), { onStatus: onModelStatus });
  document.addEventListener("keydown", (event) => {
    if (event.code === "Space" && event.target === document.body) {
      event.preventDefault();
      stage?.setAutoRotate(true);
      toast("auto-rotate resumed");
    }
  });
}

function populateMajors() {
  el.major.replaceChildren(
    ...majors().map((major) => {
      const option = document.createElement("option");
      option.value = String(major);
      option.textContent = `iOS ${major}`;
      return option;
    })
  );
}

function populateMinors(major) {
  const minors = minorsFor(major);
  el.minor.replaceChildren(
    ...minors.map((minor) => {
      const option = document.createElement("option");
      option.value = String(minor);
      option.textContent = `.${minor}`;
      return option;
    })
  );
  if (!minors.includes(version.minor)) version.minor = minors.at(-1) ?? 0;
}

function populatePatches() {
  el.patch.replaceChildren(
    ...patchesFor().map((patch) => {
      const option = document.createElement("option");
      option.value = String(patch);
      option.textContent = `.${patch}`;
      return option;
    })
  );
  if (version.patch > 10) version.patch = 0;
}

function syncSelects() {
  el.major.value = String(version.major);
  el.minor.value = String(version.minor);
  el.patch.value = String(version.patch);
}

function renderRoute() {
  const route = resolve(version);
  const cls = statusClass(route.status);
  el.routeState.textContent = route.label;
  el.routeState.className = `route-state ${cls}`;
  el.routeRange.textContent = `iOS ${route.version} · ${route.range}`;
  el.routeChain.textContent = route.chain;
  el.routeSandbox.textContent = route.sandbox;
  el.routeContainer.textContent = route.container;
  el.routeGroup.textContent = route.group;
  el.routeBuilds.textContent = route.builds;
  el.routeNote.textContent = route.note;
  el.routeTag.textContent = route.id === "none" ? "read-only" : route.id;
  el.routeTag.style.color = cls === "ok" ? "var(--green)" : cls === "warn" ? "var(--amber)" : "var(--red)";
  el.routeTag.style.borderColor = "currentColor";
  el.routeTag.style.background = "transparent";
}

function renderMatrix() {
  const active = resolve(version).id;
  el.matrix.replaceChildren(
    ...routes().map((route) => {
      const li = document.createElement("li");
      if (route.id === active) li.classList.add("is-on");

      const dot = document.createElement("i");
      dot.className = statusClass(route.status);

      const range = document.createElement("span");
      range.className = "range";
      range.textContent = route.range;

      const chain = document.createElement("span");
      chain.className = "chain";
      chain.textContent = route.chain;

      li.append(dot, range, chain);
      li.addEventListener("click", () => {
        const target = representative(route.id);
        if (!target) return;
        version = target;
        populateMinors(version.major);
        syncSelects();
        renderRoute();
        renderMatrix();
      });
      return li;
    })
  );
}

async function loadLibrary() {
  renderPatches(el.cardsMax, { filter: "max", onToast: toast, onSession: updateSession });
  renderPatches(el.cardsNormal, { filter: "normal", onToast: toast, onSession: updateSession });

  const packages = await loadPatches({
    onCount: (count) => {
      el.countTag.textContent = `${count} sealed`;
    },
    onFeed: (feed) => {
      el.feedTag.textContent = feed.mode === "live"
        ? `feed · live${feed.signed ? " · signed" : ""}`
        : "feed · local";
      el.feedTag.classList.toggle("is-live", feed.mode === "live");
      el.feedTag.title = feed.mode === "live"
        ? `${feed.base}${feed.signed ? " · ed25519 verified" : ""}`
        : feed.reason || "bundled manifest";
    },
    onSession: updateSession,
  });

  const max = packages.filter((pkg) => pkg.scope === "FF MAX").length;
  const normal = packages.filter((pkg) => pkg.scope === "FF NORMAL").length;
  el.countMax.textContent = `${max} packages`;
  el.countNormal.textContent = `${normal} packages`;

  renderPatches(el.cardsMax, { filter: "max", onToast: toast, onSession: updateSession });
  renderPatches(el.cardsNormal, { filter: "normal", onToast: toast, onSession: updateSession });
  updateSession();
}

function updateSession(snapshot = sessionSnapshot()) {
  const count = snapshot.count;
  const total = Math.max(snapshot.total, 1);
  el.sessionCount.textContent = `${count} armed`;
  el.sessionSize.textContent = count ? `${formatBytes(snapshot.bytes)} verified` : "no packages armed";
  el.sessionMeter.style.width = `${Math.min(100, (count / total) * 100)}%`;
  el.session.classList.toggle("has-active", count > 0);
  el.restore.disabled = count === 0;
}

function setDeviceChip() {
  const detected = detectDevice();
  if (detected) {
    el.deviceLabel.textContent = `iOS ${formatVersion(detected)} · on device`;
  } else {
    el.deviceLabel.textContent = "desktop · manual";
  }
}

function rotateBackground() {
  const images = Array.from(el.bg.querySelectorAll("img"));
  if (images.length < 2) return;
  let index = 0;
  window.setInterval(() => {
    if (document.body.classList.contains("bg-off")) return;
    images[index].classList.remove("is-on");
    index = (index + 1) % images.length;
    images[index].classList.add("is-on");
  }, 7600);
}

function onModelStatus(kind, payload) {
  const node = el.modelStatus;
  if (!node) return;
  const label = node.querySelector("span:last-child");
  if (kind === "loading") {
    node.classList.remove("is-ready", "is-error");
    if (label) label.textContent = `model · loading ${payload.pct ?? 0}%`;
    return;
  }
  if (kind === "ready") {
    node.classList.add("is-ready");
    node.classList.remove("is-error");
    if (label) label.textContent = "model · ready";
    return;
  }
  node.classList.add("is-error");
  node.classList.remove("is-ready");
  if (label) label.textContent = "model · offline";
  toast("3D model failed to load");
}

function toast(message) {
  el.toast.textContent = message;
  el.toast.classList.add("is-on");
  window.clearTimeout(toastTimer);
  toastTimer = window.setTimeout(() => el.toast.classList.remove("is-on"), 2600);
}

function initEffects() {
  const fine = window.matchMedia("(hover: hover) and (pointer: fine)").matches;
  const calm = window.matchMedia("(prefers-reduced-motion: reduce)").matches;

  initRipple();

  if (!fine || calm) return;
  initPointerLight();
  initTilt();
}

function initRipple() {
  document.addEventListener("pointerdown", (event) => {
    if (event.button !== 0) return;
    const button = event.target.closest(".btn, .mini-btn, .tab, .arm, .icon-btn");
    if (!button || button.disabled) return;
    const box = button.getBoundingClientRect();
    const size = Math.max(box.width, box.height) * 2.1;
    const ripple = document.createElement("span");
    ripple.className = "ripple";
    ripple.style.width = `${size}px`;
    ripple.style.height = `${size}px`;
    ripple.style.left = `${event.clientX - box.left - size / 2}px`;
    ripple.style.top = `${event.clientY - box.top - size / 2}px`;
    ripple.addEventListener("animationend", () => ripple.remove(), { once: true });
    button.append(ripple);
  });
}

function initPointerLight() {
  let frame = 0;
  let pending = null;

  document.addEventListener("pointermove", (event) => {
    pending = event;
    if (frame) return;
    frame = window.requestAnimationFrame(() => {
      frame = 0;
      const node = pending?.target?.closest?.(".panel, .card, .session");
      if (!node) return;
      const current = pending;
      const box = node.getBoundingClientRect();
      node.style.setProperty("--mx", `${current.clientX - box.left}px`);
      node.style.setProperty("--my", `${current.clientY - box.top}px`);
    });
  });
}

function initTilt() {
  let frame = 0;
  let card = null;
  let last = null;

  document.addEventListener("pointermove", (event) => {
    const next = event.target.closest?.(".card:not(.skeleton)") ?? null;
    if (next !== card) {
      if (card) resetTilt(card);
      card = next;
    }
    if (!card) return;
    last = event;
    if (frame) return;
    frame = window.requestAnimationFrame(() => {
      frame = 0;
      if (!card || !last) return;
      const box = card.getBoundingClientRect();
      const x = (last.clientX - box.left) / box.width;
      const y = (last.clientY - box.top) / box.height;
      card.style.setProperty("--ry", `${((x - 0.5) * 5).toFixed(2)}deg`);
      card.style.setProperty("--rx", `${((0.5 - y) * 5).toFixed(2)}deg`);
    });
  });

  document.addEventListener("pointerout", (event) => {
    const node = event.target.closest?.(".card:not(.skeleton)");
    if (!node) return;
    if (event.relatedTarget && node.contains(event.relatedTarget)) return;
    resetTilt(node);
    if (card === node) card = null;
  });
}

function resetTilt(node) {
  node.style.setProperty("--rx", "0deg");
  node.style.setProperty("--ry", "0deg");
}

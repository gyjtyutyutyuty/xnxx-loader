const ROUTES = [
  {
    id: "checkm8",
    range: "12.0 – 14.8.1",
    chain: "checkm8 + unc0ver",
    sandbox: "kernel rw · AMFI bypass",
    container: "rootfs remount",
    group: "not required",
    status: "legacy",
    builds: "A5–A11",
    note:
      "Bootrom chain. Works on A5 through A11 regardless of the signed iOS build; A12 and newer fall through to the next route.",
    test: (v) => v.major >= 12 && v.major <= 14,
  },
  {
    id: "dopamine",
    range: "15.0 – 16.7.10",
    chain: "Dopamine / palera1n",
    sandbox: "kernel rw · launchd grant",
    container: "data container",
    group: "not required",
    status: "legacy",
    builds: "A11–A15",
    note:
      "Dopamine covers 15.0–16.6.1 on A12–A15; palera1n covers checkm8 devices through 16.7.x. 16.7 on A12+ has no public write chain.",
    test: (v) => v.major >= 15 && v.major <= 16,
  },
  {
    id: "kernel",
    range: "17.0 – 18.7.x",
    chain: "kexploit_opa334 + sandbox_escape",
    sandbox: "kernel task · container grant",
    container: "data container",
    group: "not required",
    status: "verified",
    builds: "77 builds",
    note:
      "Per-build kernel offsets for 17.0 through 18.7. Builds 18.7.2 and later load the 18.6–18.7 table but are unverified on device.",
    test: (v) => v.major === 17 || v.major === 18,
  },
  {
    id: "bad_query",
    range: "26.0 – 26.6.x",
    chain: "bad_query",
    sandbox: "MCM sandbox grant",
    container: "system data",
    group: "not required",
    status: "verified",
    builds: "20 builds",
    note:
      "No kernel offsets. The grant comes from the MCM sandbox token, so patch releases inside the line keep working.",
    test: (v) => v.major === 26 && v.minor <= 6,
  },
  {
    id: "worse_query",
    range: "26.7 – 27.3",
    chain: "worse_query",
    sandbox: "App Group sandbox grant",
    container: "app group container",
    group: "required",
    status: "verified",
    builds: "12 builds",
    note:
      "Reads the signed App Group and a sandbox token. 27.3.0 build 24C5037i is the experimental edge of the line.",
    test: (v) => (v.major === 26 && v.minor >= 7) || (v.major === 27 && v.minor <= 3),
  },
  {
    id: "none",
    range: "27.3 beta 2 (24C5049d) +",
    chain: "no local chain",
    sandbox: "—",
    container: "none",
    group: "—",
    status: "unsupported",
    builds: "24C5049d and later",
    note:
      "Apple patched worse_query in 27.3 beta 2 (build 24C5049d). That build and every later one stay read-only: the deck lists packages and build data but never claims a container write.",
    test: (v) => v.major >= 27 && !(v.major === 27 && v.minor <= 3),
  },
];

const MINORS = {
  12: 4, 13: 7, 14: 8, 15: 8, 16: 7, 17: 7, 18: 7, 26: 7, 27: 4,
};

const MAJORS = [12, 13, 14, 15, 16, 17, 18, 26, 27];

const LATEST = { major: 27, minor: 3, patch: 0 };

const EXPERIMENTAL = { major: 27, minor: 3, patch: 0 };

// Apple patched worse_query in 27.3 beta 2 (build 24C5049d). Build numbers
// inside one version train sort lexicographically, so beta 1 (24C5037i) sorts
// before the patched beta 2 (24C5049d).
export const WALL_BUILD = "24C5049d";

const REPRESENTATIVE = {
  checkm8: { major: 14, minor: 8, patch: 1 },
  dopamine: { major: 16, minor: 6, patch: 1 },
  kernel: { major: 18, minor: 7, patch: 1 },
  bad_query: { major: 26, minor: 6, patch: 2 },
  worse_query: { major: 27, minor: 2, patch: 1 },
  none: { major: 27, minor: 4, patch: 0 },
};

export function representative(id) {
  return { ...(REPRESENTATIVE[id] ?? LATEST) };
}

export function majors() {
  return MAJORS.slice();
}
export function minorsFor(major) {
  const max = MINORS[major] ?? 0;
  return Array.from({ length: max + 1 }, (_, i) => i);
}

export function patchesFor() {
  return Array.from({ length: 11 }, (_, i) => i);
}

export function latest() {
  return { ...LATEST };
}

export function isAtOrPastWall(build) {
  if (typeof build !== "string") return false;
  const trimmed = build.trim().toLowerCase();
  return trimmed.length > 0 && trimmed >= WALL_BUILD;
}

export function resolve(version, build) {
  const v = normalize(version);
  let route = ROUTES.find((entry) => entry.test(v)) ?? ROUTES[ROUTES.length - 1];
  let status = route.status;
  let chain = route.chain;
  let note = route.note;

  if (route.id === "kernel" && v.major === 18 && v.minor === 7 && v.patch >= 2) {
    status = "unverified";
    note =
      "The 18.6–18.7 offset table loads on this build, but no device run is on record. Treat the write as unverified.";
  }
  if (route.id === "worse_query" && sameVersion(v, EXPERIMENTAL)) {
    status = "experimental";
    note =
      "27.3.0 build 24C5037i is the experimental edge. The route works, the build is not in the verified set.";
  }
  if (route.id === "worse_query" && isAtOrPastWall(build)) {
    route = ROUTES.find((entry) => entry.id === "none") ?? route;
    status = "unsupported";
    chain = "no local chain";
    note =
      "Apple patched worse_query in 27.3 beta 2 (build " +
      WALL_BUILD +
      "). This build and every later one have no local chain.";
  }
  if (v.major < 12) {
    status = "unsupported";
    chain = "no local chain";
    note = "iOS " + v.major + " predates every route in this deck.";
  } else if (route.id === "none" && v.major !== 27) {
    note = "iOS " + v.major + " has no route in this table.";
  }

  return {
    ...route,
    chain,
    note,
    status,
    version: formatVersion(v),
    label: statusLabel(status),
  };
}

export function detectDevice() {
  const ua = navigator.userAgent || "";
  const ios = /iPhone|iPad|iPod/.test(ua);
  if (!ios) return null;
  const match = ua.match(/OS (\d+)_(\d+)(?:_(\d+))?/);
  if (!match) return null;
  return {
    major: Number(match[1]),
    minor: Number(match[2]),
    patch: Number(match[3] ?? 0),
  };
}

export function statusLabel(status) {
  switch (status) {
    case "verified": return "verified";
    case "experimental": return "experimental";
    case "unverified": return "unverified";
    case "legacy": return "legacy";
    default: return "unsupported";
  }
}

export function statusClass(status) {
  if (status === "verified") return "ok";
  if (status === "legacy" || status === "experimental" || status === "unverified") return "warn";
  return "bad";
}

export function routes() {
  return ROUTES.map((r) => ({ id: r.id, range: r.range, chain: r.chain, status: r.status }));
}

function normalize(version) {
  return {
    major: Number(version.major) || 0,
    minor: Number(version.minor) || 0,
    patch: Number(version.patch) || 0,
  };
}

function sameVersion(a, b) {
  return a.major === b.major && a.minor === b.minor && a.patch === b.patch;
}

export function formatVersion(v) {
  return v.patch ? `${v.major}.${v.minor}.${v.patch}` : `${v.major}.${v.minor}`;
}

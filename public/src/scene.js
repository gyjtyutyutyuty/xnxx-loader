import * as THREE from "three";
import { GLTFLoader } from "three/addons/loaders/GLTFLoader.js";
import { RoomEnvironment } from "three/addons/environments/RoomEnvironment.js";

const MODEL_URL = "assets/heidi/Heidi.glb";
const MODEL_HEIGHT = 2.5;
const FLOOR_Y = -1.36;

export function createStage(canvas, { onStatus = () => {} } = {}) {
  const wrap = canvas.parentElement;
  const measure = () => ({
    width: wrap?.clientWidth || window.innerWidth,
    height: wrap?.clientHeight || window.innerHeight,
  });

  const renderer = new THREE.WebGLRenderer({
    canvas,
    alpha: true,
    antialias: true,
    powerPreference: "high-performance",
  });
  const initial = measure();
  renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, 2));
  renderer.setSize(initial.width, initial.height, false);
  renderer.outputColorSpace = THREE.SRGBColorSpace;
  renderer.toneMapping = THREE.ACESFilmicToneMapping;
  renderer.toneMappingExposure = 0.86;

  const scene = new THREE.Scene();
  scene.fog = new THREE.FogExp2(0x08080a, 0.055);

  const camera = new THREE.PerspectiveCamera(34, initial.width / initial.height, 0.1, 60);
  camera.position.set(0, 0.34, 5.75);

  const pmrem = new THREE.PMREMGenerator(renderer);
  scene.environment = pmrem.fromScene(new RoomEnvironment(), 0.04).texture;
  scene.environmentIntensity = 0.35;

  const rig = new THREE.Group();
  scene.add(rig);

  const key = new THREE.DirectionalLight(0xff2e7e, 1.1);
  key.position.set(-3.4, 3.2, 2.4);
  scene.add(key);

  const rim = new THREE.DirectionalLight(0xff6a00, 1.2);
  rim.position.set(3.2, 1.6, 1.6);
  scene.add(rim);

  const top = new THREE.DirectionalLight(0xbfd4ff, 0.5);
  top.position.set(0.4, 4.6, -2.6);
  scene.add(top);

  const fill = new THREE.PointLight(0xff4f9a, 3.5, 9, 2);
  fill.position.set(-1.8, 0.6, 2.1);
  scene.add(fill);

  const back = new THREE.PointLight(0xff7a1a, 3.5, 8, 2);
  back.position.set(2.1, 1.5, -1.6);
  scene.add(back);

  scene.add(new THREE.AmbientLight(0x3a2b3d, 0.35));

  const floor = new THREE.Mesh(
    new THREE.CylinderGeometry(1.22, 1.34, 0.07, 72),
    new THREE.MeshStandardMaterial({
      color: 0x0b0b0f,
      metalness: 0.92,
      roughness: 0.28,
      envMapIntensity: 0.7,
    })
  );
  floor.position.y = FLOOR_Y - 0.035;
  scene.add(floor);

  const ringMat = new THREE.MeshBasicMaterial({ color: 0xff6a00, transparent: true, opacity: 0.85 });
  const ring = new THREE.Mesh(new THREE.TorusGeometry(1.22, 0.008, 8, 160), ringMat);
  ring.rotation.x = Math.PI / 2;
  ring.position.y = FLOOR_Y + 0.002;
  scene.add(ring);

  const haloMat = new THREE.MeshBasicMaterial({ color: 0xff2e7e, transparent: true, opacity: 0.3 });
  const halo = new THREE.Mesh(new THREE.TorusGeometry(1.62, 0.004, 6, 160), haloMat);
  halo.rotation.x = Math.PI / 2;
  halo.position.y = FLOOR_Y + 0.004;
  scene.add(halo);

  const rings = new THREE.Group();
  for (let i = 1; i <= 4; i += 1) {
    const radius = 1.9 + i * 0.55;
    const points = [];
    for (let s = 0; s <= 128; s += 1) {
      const a = (s / 128) * Math.PI * 2;
      points.push(new THREE.Vector3(Math.cos(a) * radius, FLOOR_Y + 0.002, Math.sin(a) * radius));
    }
    const geometry = new THREE.BufferGeometry().setFromPoints(points);
    const material = new THREE.LineBasicMaterial({
      color: i % 2 ? 0x3a2a33 : 0x2a2a33,
      transparent: true,
      opacity: 0.5 - i * 0.08,
    });
    rings.add(new THREE.LineLoop(geometry, material));
  }
  scene.add(rings);

  const shadow = makeContactShadow();
  shadow.position.y = FLOOR_Y + 0.006;
  scene.add(shadow);

  const dust = makeDust();
  scene.add(dust);

  const loader = new GLTFLoader();
  let model = null;
  let disposed = false;

  loader.load(
    MODEL_URL,
    (gltf) => {
      if (disposed) return;
      model = gltf.scene;
      model.traverse((child) => {
        if (!child.isMesh) return;
        child.frustumCulled = false;
        const materials = Array.isArray(child.material) ? child.material : [child.material];
        materials.forEach((material) => {
          if (!material) return;
          if (material.map) material.map.colorSpace = THREE.SRGBColorSpace;
          if (material.emissiveMap) material.emissiveMap.colorSpace = THREE.SRGBColorSpace;
          material.envMapIntensity = 0.6;
          material.needsUpdate = true;
        });
      });

      const box = new THREE.Box3().setFromObject(model);
      const size = new THREE.Vector3();
      box.getSize(size);
      const scale = MODEL_HEIGHT / Math.max(size.y, 0.0001);
      model.scale.setScalar(scale);
      box.setFromObject(model);
      const center = new THREE.Vector3();
      box.getCenter(center);
      model.position.x -= center.x;
      model.position.z -= center.z;
      model.position.y -= box.min.y + 1.34;
      rig.add(model);
      onStatus("ready", { height: size.y });
    },
    (event) => {
      if (!event.total) return;
      const pct = Math.min(100, Math.round((event.loaded / event.total) * 100));
      onStatus("loading", { pct });
    },
    (error) => {
      onStatus("error", { message: error?.message ?? "model failed to load" });
    }
  );

  let yaw = Math.PI;
  let pitch = 0.02;
  let targetYaw = yaw;
  let targetPitch = pitch;
  let auto = true;
  let dragging = false;
  let lastX = 0;
  let lastY = 0;
  let zoom = camera.position.z;
  let targetZoom = zoom;

  const onPointerDown = (event) => {
    dragging = true;
    lastX = event.clientX;
    lastY = event.clientY;
    canvas.setPointerCapture?.(event.pointerId);
  };
  const onPointerMove = (event) => {
    if (!dragging) return;
    const dx = event.clientX - lastX;
    const dy = event.clientY - lastY;
    lastX = event.clientX;
    lastY = event.clientY;
    targetYaw += dx * 0.006;
    targetPitch = clamp(targetPitch + dy * 0.003, -0.32, 0.34);
  };
  const onPointerUp = (event) => {
    dragging = false;
    canvas.releasePointerCapture?.(event.pointerId);
  };
  const onWheel = (event) => {
    event.preventDefault();
    targetZoom = clamp(targetZoom + event.deltaY * 0.0016, 3.5, 8.2);
  };

  canvas.addEventListener("pointerdown", onPointerDown);
  canvas.addEventListener("pointermove", onPointerMove);
  canvas.addEventListener("pointerup", onPointerUp);
  canvas.addEventListener("pointercancel", onPointerUp);
  canvas.addEventListener("wheel", onWheel, { passive: false });

  const calm = window.matchMedia("(prefers-reduced-motion: reduce)").matches;
  let parallaxX = 0;
  let parallaxY = 0;
  let targetX = 0;
  let targetY = 0;
  const onParallax = (event) => {
    targetX = event.clientX / window.innerWidth - 0.5;
    targetY = event.clientY / window.innerHeight - 0.5;
  };
  if (!calm) window.addEventListener("pointermove", onParallax, { passive: true });

  const onResize = () => {
    const size = measure();
    renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, 2));
    renderer.setSize(size.width, size.height, false);
    camera.aspect = size.width / size.height;
    camera.updateProjectionMatrix();
  };
  window.addEventListener("resize", onResize);
  let resizeObserver = null;
  if (typeof ResizeObserver !== "undefined" && wrap) {
    resizeObserver = new ResizeObserver(onResize);
    resizeObserver.observe(wrap);
  }

  const clock = new THREE.Clock();
  let frame = 0;
  let running = true;

  const tick = () => {
    frame = requestAnimationFrame(tick);
    if (!running) return;
    const delta = Math.min(clock.getDelta(), 0.05);
    const elapsed = clock.elapsedTime;

    if (auto && !dragging) targetYaw += delta * 0.28;
    yaw += (targetYaw - yaw) * Math.min(1, delta * 7);
    pitch += (targetPitch - pitch) * Math.min(1, delta * 7);
    zoom += (targetZoom - zoom) * Math.min(1, delta * 6);
    parallaxX += (targetX - parallaxX) * Math.min(1, delta * 2.2);
    parallaxY += (targetY - parallaxY) * Math.min(1, delta * 2.2);

    rig.rotation.y = yaw;
    rig.rotation.x = pitch * 0.6;
    rig.position.y = Math.sin(elapsed * 0.85) * 0.012;
    camera.position.z = zoom;
    camera.position.x = parallaxX * 0.5;
    camera.position.y = 0.34 + pitch * 0.25 - parallaxY * 0.24;
    camera.lookAt(parallaxX * 0.16, 0.16 - parallaxY * 0.12, 0);

    ring.rotation.z = elapsed * 0.12;
    halo.rotation.z = -elapsed * 0.08;
    rings.rotation.y = elapsed * 0.02;
    dust.rotation.y = elapsed * 0.01;
    ringMat.opacity = 0.62 + Math.sin(elapsed * 2.1) * 0.16;
    haloMat.opacity = 0.22 + Math.sin(elapsed * 1.4 + 1) * 0.08;
    back.intensity = 10 + Math.sin(elapsed * 1.7) * 2;
    dust.position.y = Math.sin(elapsed * 0.4) * 0.06;

    renderer.render(scene, camera);
  };
  tick();

  const onVisibility = () => {
    running = !document.hidden;
    if (running) clock.getDelta();
  };
  document.addEventListener("visibilitychange", onVisibility);

  return {
    setAutoRotate(value) {
      auto = Boolean(value);
    },
    setBackgroundVisible() {},
    zoomBy(factor) {
      targetZoom = clamp(targetZoom * factor, 3.5, 8.2);
    },
    hasModel() {
      return Boolean(model);
    },
    dispose() {
      disposed = true;
      cancelAnimationFrame(frame);
      canvas.removeEventListener("pointerdown", onPointerDown);
      canvas.removeEventListener("pointermove", onPointerMove);
      canvas.removeEventListener("pointerup", onPointerUp);
      canvas.removeEventListener("pointercancel", onPointerUp);
      canvas.removeEventListener("wheel", onWheel);
      window.removeEventListener("pointermove", onParallax);
      window.removeEventListener("resize", onResize);
      resizeObserver?.disconnect();
      document.removeEventListener("visibilitychange", onVisibility);
      renderer.dispose();
      pmrem.dispose();
    },
  };
}

function makeContactShadow() {
  const canvas = document.createElement("canvas");
  canvas.width = 256;
  canvas.height = 256;
  const ctx = canvas.getContext("2d");
  const gradient = ctx.createRadialGradient(128, 128, 8, 128, 128, 124);
  gradient.addColorStop(0, "rgba(0,0,0,0.72)");
  gradient.addColorStop(0.55, "rgba(0,0,0,0.34)");
  gradient.addColorStop(1, "rgba(0,0,0,0)");
  ctx.fillStyle = gradient;
  ctx.fillRect(0, 0, 256, 256);
  const texture = new THREE.CanvasTexture(canvas);
  texture.colorSpace = THREE.SRGBColorSpace;
  const mesh = new THREE.Mesh(
    new THREE.PlaneGeometry(4.6, 4.6),
    new THREE.MeshBasicMaterial({
      map: texture,
      transparent: true,
      opacity: 0.7,
      depthWrite: false,
      toneMapped: false,
    })
  );
  mesh.rotation.x = -Math.PI / 2;
  return mesh;
}

function makeDust() {
  const count = 260;
  const positions = new Float32Array(count * 3);
  const colors = new Float32Array(count * 3);
  const pink = new THREE.Color(0xff4f9a);
  const orange = new THREE.Color(0xff8a3d);
  for (let i = 0; i < count; i += 1) {
    const radius = 1.4 + Math.random() * 4.2;
    const angle = Math.random() * Math.PI * 2;
    positions[i * 3] = Math.cos(angle) * radius;
    positions[i * 3 + 1] = -1.1 + Math.random() * 4.4;
    positions[i * 3 + 2] = Math.sin(angle) * radius;
    const color = Math.random() > 0.5 ? pink : orange;
    colors[i * 3] = color.r;
    colors[i * 3 + 1] = color.g;
    colors[i * 3 + 2] = color.b;
  }
  const geometry = new THREE.BufferGeometry();
  geometry.setAttribute("position", new THREE.BufferAttribute(positions, 3));
  geometry.setAttribute("color", new THREE.BufferAttribute(colors, 3));
  const material = new THREE.PointsMaterial({
    size: 0.018,
    vertexColors: true,
    transparent: true,
    opacity: 0.62,
    depthWrite: false,
    blending: THREE.AdditiveBlending,
    toneMapped: false,
  });
  return new THREE.Points(geometry, material);
}

function clamp(value, min, max) {
  return Math.max(min, Math.min(max, value));
}

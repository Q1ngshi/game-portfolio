import * as THREE from 'three';
import { GLTFLoader } from 'three/addons/loaders/GLTFLoader.js';
window.__BUILD = '64n1';

// ---------------------------------------------------------------- renderer
const canvas = document.getElementById('c');
const renderer = new THREE.WebGLRenderer({ canvas, antialias: false, powerPreference: 'high-performance' });
renderer.setPixelRatio(1);
renderer.setSize(640, 360, false);
renderer.outputColorSpace = THREE.SRGBColorSpace;
renderer.toneMapping = THREE.ACESFilmicToneMapping;
renderer.toneMappingExposure = 1.0;
renderer.shadowMap.enabled = false;
renderer.shadowMap.type = THREE.PCFSoftShadowMap;

const scene = new THREE.Scene();
scene.background = new THREE.Color(0xf7f4ee);
const H = 34;
let aspect = 16 / 9;
const camera = new THREE.OrthographicCamera(-H * aspect / 2, H * aspect / 2, H / 2, -H / 2, 1, 160);
function resize() {
  aspect = window.innerWidth / window.innerHeight;
  camera.left = -H * aspect / 2; camera.right = H * aspect / 2;
  camera.top = H / 2; camera.bottom = -H / 2;
  camera.updateProjectionMatrix();
}
window.addEventListener('resize', resize); resize();

const hemi = new THREE.HemisphereLight(0xffffff, 0x8a9a80, 1.15);
scene.add(hemi);
const sun = new THREE.DirectionalLight(0xffe8c8, 2.4);
sun.position.set(22, 34, 18); sun.castShadow = false;
sun.shadow.mapSize.set(2048, 2048);
const sc = sun.shadow.camera;
sc.left = -48; sc.right = 48; sc.top = 48; sc.bottom = -48; sc.near = 1; sc.far = 120;
sun.shadow.bias = -0.0002;
sun.shadow.normalBias = 0.02;
scene.add(sun);
const fill = new THREE.DirectionalLight(0xb8d8e8, 0.7);
fill.position.set(-20, 18, -20);
scene.add(fill);
// ---------------------------------------------------------------- first-person dorm room
let mode = 'iso';
let camYaw = Math.PI * 0.75, camDist = 20;
let camFocusX = 0, camFocusZ = 0, camHeight = 14;
let camLastPX = 0, camLastPZ = 0;
let bobPhase = 0;
let camTipTimer = 0;
let phoneOpen = false;
let phoneLocked = true;
let bagOpen = false;
let bagSel = null;
let classCamera = null;
let classGroup = null;
let classOpen = false;
let extortOpen = false;
let extortDemand = null;
let extortPhase = 'demand';
let dreamOpen = false, dreamState = null, dreamStep = 0;
let portOpen = false;
const GROUP_REP = 6, GROUP_FAME = 60;
// 名气高但口碑低：会被校园里的人盯上，夜里可能被堵。
const FAME_EXTORT = 40, FAME_EXTORT_REP = 4;
let unlockActive = false;
let unlockBuffer = '';
let stationOpen = false;
let stationStage = 'gate';
let stationMsg = '';
let phoneEvent = null;
let phoneDrop = null;
let eventFocus = null;
let southCar = null;
let computerOpen = false;
let dialogueOpen = false;
let dialogueActor = null;
let dialogueMode = 'first';
const fpScene = new THREE.Scene();
fpScene.background = new THREE.Color(0x0a0c0e);
const fpCamera = new THREE.PerspectiveCamera(78, 16 / 9, 0.05, 100);
fpCamera.rotation.order = 'YXZ';
const fpPlayer = { yaw: 0, pitch: 0, battery: 100, flash: true };
const fpUsed = { locker: false, desk: false, bed: false };
const fpMarkers = {};

function fmat(color, rough = 0.9) { return new THREE.MeshStandardMaterial({ color, roughness: rough }); }
function fbox(w, h, d, x, y, z, m) {
  const o = new THREE.Mesh(new THREE.BoxGeometry(w, h, d), m);
  o.position.set(x, y, z); o.castShadow = true; o.receiveShadow = true; fpScene.add(o); return o;
}
const fFloor = fmat(0x7a6650, 0.95);
const fWall = fmat(0xe6ded2, 0.95);
const fWall2 = fmat(0xcfc4b4, 0.95);
const fWood = fmat(0x6a4a32, 0.9);
const fMetal = fmat(0x3a3e40, 0.6);
const fBed = fmat(0xa08e72, 0.9);
const fMark = fmat(0xffd050, 0.4);
function makeProceduralTexture(kind, w = 128, h = 128, rx = 1, ry = 1) {
  const c = document.createElement('canvas'); c.width = w; c.height = h;
  const g = c.getContext('2d');
  if (kind === 'wall') {
    g.fillStyle = '#ded8ce'; g.fillRect(0, 0, w, h);
    for (let i = 0; i < 320; i++) {
      const x = Math.random() * w, y = Math.random() * h;
      g.fillStyle = `rgba(${90 + Math.random() * 30},${74 + Math.random() * 24},${56 + Math.random() * 20},${Math.random() * 0.07})`;
      g.fillRect(x, y, 1 + Math.random() * 3, 1 + Math.random() * 2);
    }
    for (let i = 0; i < 6; i++) {
      g.strokeStyle = `rgba(90,70,46,${0.025 + Math.random() * 0.035})`;
      g.beginPath(); g.moveTo(Math.random() * w, 0); g.lineTo(Math.random() * w, h); g.stroke();
    }
  } else if (kind === 'floor') {
    g.fillStyle = '#a08060'; g.fillRect(0, 0, w, h);
    for (let y = 0; y < h; y += 16) {
      g.fillStyle = y % 32 === 0 ? '#9a8064' : '#a88866'; g.fillRect(0, y, w, 15);
      g.strokeStyle = 'rgba(40,28,18,.28)'; g.beginPath(); g.moveTo(0, y); g.lineTo(w, y); g.stroke();
    }
    for (let i = 0; i < 180; i++) {
      g.fillStyle = `rgba(70,50,32,${Math.random() * 0.06})`;
      g.fillRect(Math.random() * w, Math.random() * h, 1 + Math.random() * 2, 1 + Math.random() * 6);
    }
  } else if (kind === 'wood') {
    g.fillStyle = '#b08a60'; g.fillRect(0, 0, w, h);
    for (let i = 0; i < 18; i++) {
      g.strokeStyle = `rgba(80,54,32,${0.035 + Math.random() * 0.06})`;
      g.beginPath(); g.moveTo(0, Math.random() * h); g.bezierCurveTo(w * .3, Math.random() * h, w * .6, Math.random() * h, w, Math.random() * h); g.stroke();
    }
    for (let i = 0; i < 500; i++) { g.fillStyle = `rgba(50,30,18,${Math.random() * .12})`; g.fillRect(Math.random() * w, Math.random() * h, 1, 1 + Math.random() * 2); }
  }
  const t = new THREE.CanvasTexture(c);
  t.wrapS = t.wrapT = THREE.RepeatWrapping; t.repeat.set(rx, ry);
  t.colorSpace = THREE.SRGBColorSpace;
  return t;
}
fWall.map = null; fWall2.map = null; fWood.map = null;
fWall.needsUpdate = true; fWall2.needsUpdate = true; fWood.needsUpdate = true;
fFloor.map = makeProceduralTexture('floor', 128, 128, 4, 4);
fWood.map = null;
[fWall, fWall2, fFloor, fWood].forEach(m => { m.needsUpdate = true; });
fbox(8, 0.1, 6, 0, -0.05, 0, fFloor);
fbox(8, 0.1, 6, 0, 3.05, 0, fWall2);
fbox(8, 3, 0.2, 0, 1.5, -3, fWall);
fbox(8, 3, 0.2, 0, 1.5, 3, fWall);
fbox(0.2, 3, 6, -4, 1.5, 0, fWall);
fbox(0.2, 3, 6, 4, 1.5, 0, fWall);
// door
fbox(1.2, 2.4, 0.08, 0, 1.2, -2.86, fWood);
fbox(1.5, 2.6, 0.06, 0, 1.3, -2.9, fMetal);
fbox(0.12, 0.12, 0.12, 0.35, 1.1, -2.8, fMark);
// window
const roomWindow = fbox(0.08, 1.2, 2.2, 3.9, 1.7, 0, new THREE.MeshStandardMaterial({ color: 0x9fc8d8, emissive: 0x9fc8d8, emissiveIntensity: 0.6 }));
// four-person dorm: two bunk beds on the right, long desk on the left
const fCloth = fmat(0x2a3444, 0.95);
const fPillow = fmat(0xd8d4c8, 0.9);
const fScreen = new THREE.MeshStandardMaterial({ color:0x0a1410, emissive:0x2a6a4a, emissiveIntensity:0.55 });
function bunk(x, z) {
  for (const dx of [-0.62, 0.62]) for (const dz of [-0.95, 0.95]) fbox(0.08, 2.0, 0.08, x + dx, 0.9, z + dz, fMetal);
  for (const y of [0.55, 1.55]) {
    fbox(1.25, 0.12, 2.0, x, y, z, fMetal);
    fbox(1.1, 0.16, 1.85, x, y + 0.11, z, fBed);
    fbox(1.05, 0.08, 1.45, x, y + 0.21, z - 0.15, fCloth);
    fbox(0.62, 0.14, 0.35, x, y + 0.24, z - 0.68, fPillow);
  }
  for (const dz of [-0.8, 0, 0.8]) fbox(0.06, 0.06, 0.55, x - 0.72, 1.05, z + dz, fMetal);
  fbox(0.05, 1.4, 0.05, x - 0.72, 0.85, z - 0.95, fMetal);
  fbox(0.05, 1.4, 0.05, x - 0.72, 0.85, z + 0.95, fMetal);
}
bunk(2.5, -1.35);
bunk(2.5, 1.15);
// long desk + shelves on the left
fbox(0.8, 0.08, 4.8, -3.25, 0.78, 0, fWood);
for (const dz of [-2.1, 0, 2.1]) fbox(0.08, 0.75, 0.5, -3.25, 0.38, dz, fMetal);
fbox(0.5, 0.08, 4.4, -3.55, 2.0, 0, fWood);
fbox(0.06, 0.9, 4.4, -3.78, 1.55, 0, fWall2);
for (const dz of [-2.2, -0.7, 0.7, 2.2]) fbox(0.55, 1.0, 0.06, -3.55, 1.45, dz, fWall2);
// four desk chairs: real legs, seat, cushion, slanted back, crossbars
function makeSoftShadowTexture() {
  const c = document.createElement('canvas'); c.width = 64; c.height = 64;
  const g = c.getContext('2d');
  const grd = g.createRadialGradient(32, 32, 2, 32, 32, 31);
  grd.addColorStop(0, 'rgba(10,7,4,0.62)');
  grd.addColorStop(0.55, 'rgba(10,7,4,0.30)');
  grd.addColorStop(1, 'rgba(10,7,4,0)');
  g.fillStyle = grd; g.fillRect(0, 0, 64, 64);
  const t = new THREE.CanvasTexture(c); t.colorSpace = THREE.SRGBColorSpace; return t;
}
const roomShadowMat = new THREE.MeshBasicMaterial({ map: makeSoftShadowTexture(), transparent:true, opacity:0.75, depthWrite:false });
function addShadowRect(w, d, x, z) {
  const m = new THREE.Mesh(new THREE.PlaneGeometry(w, d), roomShadowMat);
  m.rotation.x = -Math.PI / 2; m.position.set(x, 0.012, z); m.renderOrder = 1;
  fpScene.add(m); return m;
}
const chairWood = fmat(0x4a3324, 0.9);
chairWood.map = makeProceduralTexture('wood', 64, 64, 1, 1);
const chairMetal = fmat(0x2a2e30, 0.5);
const chairCushion = fmat(0x2a3444, 0.95);
const codeChairGroups = [];
function addChair(x, z, rot = 0) {
  const g = new THREE.Group(); g.position.set(x, 0, z); g.rotation.y = rot; fpScene.add(g); codeChairGroups.push(g);
  const b = (w, h, d, px, py, pz, m) => {
    const o = new THREE.Mesh(new THREE.BoxGeometry(w, h, d), m);
    o.position.set(px, py, pz); o.castShadow = false; o.receiveShadow = false; g.add(o); return o;
  };
  for (const dx of [-0.22, 0.22]) for (const dz of [-0.2, 0.2]) b(0.055, 0.46, 0.055, dx, 0.23, dz, chairMetal);
  b(0.56, 0.06, 0.52, 0, 0.46, 0, chairWood);
  b(0.52, 0.05, 0.48, 0, 0.50, 0, chairCushion);
  for (const dz of [-0.18, 0.18]) b(0.055, 0.62, 0.055, 0.25, 0.76, dz, chairMetal);
  for (const py of [0.62, 0.78, 0.94]) b(0.05, 0.08, 0.46, 0.27, py, 0, chairWood);
  b(0.48, 0.045, 0.045, 0, 0.20, -0.20, chairMetal);
  b(0.48, 0.045, 0.045, 0, 0.20, 0.20, chairMetal);
  b(0.045, 0.045, 0.38, -0.22, 0.18, 0, chairMetal);
  addShadowRect(0.72, 0.68, x, z);
}
for (const [dz, rot] of [[-1.6, 0.12], [-0.2, -0.08], [1.1, 0.16], [2.2, -0.05]]) addChair(-2.55, dz, rot);
// computer on the left desk, facing the room
fbox(0.08, 0.6, 1.0, -3.22, 1.15, -1.05, fScreen);
fbox(0.5, 0.05, 0.85, -3.05, 0.8, -1.05, fMetal);
fbox(0.16, 0.2, 0.16, -3.25, 0.9, -1.05, fMetal);
// clutter: books, bottles, shoes
fbox(0.5, 0.12, 0.3, -3.15, 0.9, 0.6, fPillow);
fbox(0.18, 0.2, 0.18, -3.1, 0.9, 1.4, fMark);
fbox(0.5, 0.1, 0.2, 0.2, 0.05, -1.9, fCloth);
fbox(0.22, 0.08, 0.32, 0.5, 0.04, -1.7, fMetal);
// --- 416 detail pass: desk, beds, door, walls, clutter ---
// fake contact shadows (realtime shadows are off)
addShadowRect(1.05, 4.6, -3.05, 0);
addShadowRect(1.6, 2.2, 2.5, -1.35);
addShadowRect(1.6, 2.2, 2.5, 1.15);
// desk drawer unit + panels + handles
fbox(0.72, 0.38, 0.9, -2.98, 0.52, -1.55, fWood);
for (let i = 0; i < 3; i++) {
  fbox(0.03, 0.12, 0.76, -2.61, 0.40 + i * 0.12, -1.55, fWall2);
  fbox(0.03, 0.03, 0.12, -2.58, 0.40 + i * 0.12, -1.55, fMetal);
}
// desk edge, power strip, cables
fbox(0.8, 0.035, 4.8, -2.83, 0.81, 0, fWall2);
fbox(0.12, 0.05, 0.7, -2.9, 0.82, 1.9, fMetal);
for (let i = 0; i < 5; i++) fbox(0.025, 0.02, 0.04 + i * 0.01, -2.9, 0.83, 1.7 + i * 0.09, fMetal);
fbox(0.025, 0.02, 1.6, -2.82, 0.77, 1.0, fMetal);
fbox(0.025, 0.02, 0.9, -2.82, 0.75, 0.3, fMetal);
// desk lamp
fbox(0.24, 0.04, 0.24, -2.95, 0.84, 0.75, fMetal);
fbox(0.035, 0.42, 0.035, -2.95, 1.05, 0.75, fMetal);
const lampShade = new THREE.Mesh(new THREE.CylinderGeometry(0.13, 0.2, 0.14, 10), fmat(0xd8b060, 0.6));
lampShade.position.set(-2.95, 1.28, 0.75); fpScene.add(lampShade);
fbox(0.16, 0.06, 0.16, -2.95, 1.35, 0.75, fMetal);
// books, cup, papers, medicine box
for (let i = 0; i < 4; i++) {
  fbox(0.28, 0.04, 0.4, -3.05, 0.90 + i * 0.045, -2.05, fmat([0x6a3a32, 0x2a4a5a, 0x6a5a2a, 0x3a5a3a][i], 0.9));
}
fbox(0.11, 0.14, 0.11, -2.95, 0.88, -1.85, fPillow);
fbox(0.18, 0.02, 0.26, -3.0, 0.905, -1.25, fPillow);
fbox(0.14, 0.07, 0.2, -3.0, 0.925, -0.95, fMark);
fbox(0.42, 0.03, 0.3, -3.0, 0.90, 2.1, fPillow);
// bunk blankets, clothes, under-bed boxes
fbox(1.16, 0.10, 1.55, 2.5, 0.70, -1.35, fmat(0x3a4a5a, 0.95));
fbox(1.12, 0.10, 1.45, 2.5, 1.70, 1.15, fmat(0x5a3a3a, 0.95));
fbox(0.62, 0.14, 0.35, 2.5, 0.78, -1.65, fPillow);
fbox(0.62, 0.14, 0.35, 2.5, 1.78, 0.9, fPillow);
for (let i = 0; i < 3; i++) fbox(0.72, 0.28, 0.52, 2.4, 0.14, 0.2 + i * 0.55, fmat([0x5a5040, 0x3a3a3a, 0x6a4a32][i], 0.9));
for (let i = 0; i < 4; i++) fbox(0.035, 0.5, 0.5, 1.62, 1.35, -0.45 + i * 0.32, fmat([0x3a4a6a, 0x8a4a3a, 0x4a5a4a, 0x6a6a5a][i], 0.95));
// door frame, handle, hinges, plaque
fbox(0.10, 2.55, 0.10, -0.64, 1.28, -2.88, fMetal);
fbox(0.10, 2.55, 0.10, 0.64, 1.28, -2.88, fMetal);
fbox(1.4, 0.10, 0.10, 0, 2.58, -2.88, fMetal);
fbox(0.10, 0.10, 0.10, -0.53, 1.18, -2.80, fMetal);
fbox(0.10, 0.10, 0.10, -0.53, 1.72, -2.80, fMetal);
const doorHandle = new THREE.Mesh(new THREE.CylinderGeometry(0.025, 0.025, 0.22, 8), fMetal);
doorHandle.rotation.z = Math.PI / 2; doorHandle.position.set(0.38, 1.10, -2.78); fpScene.add(doorHandle);
fbox(0.2, 0.1, 0.03, 0.38, 1.10, -2.86, fMetal);
fbox(0.34, 0.12, 0.03, 0, 2.15, -2.94, fMark);
// baseboards + wall panel seams
fbox(8, 0.16, 0.04, 0, 0.08, -2.94, fWall2);
fbox(8, 0.16, 0.04, 0, 0.08, 2.94, fWall2);
fbox(0.04, 0.16, 6, -3.94, 0.08, 0, fWall2);
fbox(0.04, 0.16, 6, 3.94, 0.08, 0, fWall2);
for (let i = 0; i < 5; i++) fbox(0.025, 2.4, 0.02, -3.2 + i * 1.6, 1.55, -2.93, fWall);
// posters and stains
function roomPoster(text, x, y, z, color, rot = 0) {
  const c = document.createElement('canvas'); c.width = 64; c.height = 96;
  const g = c.getContext('2d');
  g.fillStyle = '#1a1410'; g.fillRect(0, 0, 64, 96);
  g.strokeStyle = color; g.strokeRect(3, 3, 58, 90);
  g.fillStyle = color; g.font = 'bold 12px "Microsoft YaHei", sans-serif'; g.textAlign = 'center';
  const lines = text.split('|');
  for (let i = 0; i < lines.length; i++) g.fillText(lines[i], 32, 34 + i * 18);
  const p = new THREE.Mesh(new THREE.PlaneGeometry(0.45, 0.66), new THREE.MeshBasicMaterial({ map:new THREE.CanvasTexture(c) }));
  p.position.set(x, y, z); p.rotation.y = rot; fpScene.add(p);
}
roomPoster('生存|指南|48H', -1.4, 1.8, -2.92, '#d8b060');
roomPoster('CAMPUS|RADIO|88.7', 1.7, 1.75, -2.92, '#7ab890');
roomPoster('416|守则|断电前', -3.91, 1.8, 1.2, '#d8b060', Math.PI / 2);
roomPoster('不要|开门|03:17', -3.91, 1.65, -1.8, '#c06050', Math.PI / 2);
const stainMat = new THREE.MeshBasicMaterial({ color:0x241a12, transparent:true, opacity:0.35, depthWrite:false });
for (const [sx, sy, sz] of [[-2.2, 1.4, -2.91], [1.0, 0.7, -2.91], [-3.91, 1.1, 1.2]]) {
  const st = new THREE.Mesh(new THREE.PlaneGeometry(0.6, 0.35), stainMat);
  st.position.set(sx, sy, sz); if (sx < -3.9) st.rotation.y = Math.PI / 2; fpScene.add(st);
}
// floor rug + loose papers
fbox(2.0, 0.015, 1.3, -1.0, 0.02, 1.5, fmat(0x5a3a32, 0.95));
for (const [px, pz, pr] of [[-1.2, 1.1, 0.2], [-0.8, 1.8, -0.4], [0.2, 0.8, 0.6]]) {
  const paper = new THREE.Mesh(new THREE.PlaneGeometry(0.22, 0.3), fPillow);
  paper.rotation.x = -Math.PI / 2; paper.rotation.z = pr; paper.position.set(px, 0.025, pz); fpScene.add(paper);
}
// wall life: posters above desk, switch, sockets, hanging bag
roomPoster('416|生存|守则', -3.91, 2.35, 0.9, '#d8b060', Math.PI / 2);
roomPoster('断电|之前|写完', -3.91, 2.35, -1.9, '#c06050', Math.PI / 2);
roomPoster('本学期|课表|11月', 1.35, 2.15, -2.92, '#d8b060');
fbox(0.10, 0.16, 0.025, -3.91, 1.28, 1.92, fPillow);
// south wall posters + clock + message board (visible from the new hero angle)
roomPoster('48H|生存|清单', -1.5, 1.85, 2.91, '#d8b060', Math.PI);
roomPoster('断电|之前|写完', 1.6, 1.9, 2.91, '#7ab890', Math.PI);
const wallClock = new THREE.Mesh(new THREE.CylinderGeometry(0.2, 0.2, 0.035, 16), fPillow);
wallClock.rotation.x = Math.PI / 2; wallClock.position.set(0.1, 2.25, 2.9); fpScene.add(wallClock);
for (let i = 0; i < 12; i++) {
  const tick = new THREE.Mesh(new THREE.BoxGeometry(0.018, 0.035, 0.012), fMetal);
  const a = i / 12 * Math.PI * 2;
  tick.position.set(0.1 + Math.sin(a) * 0.17, 2.25 + Math.cos(a) * 0.17, 2.88);
  tick.rotation.z = -a; fpScene.add(tick);
}
const handA = new THREE.Mesh(new THREE.BoxGeometry(0.012, 0.13, 0.01), fMetal);
handA.position.set(0.1, 2.31, 2.88); handA.rotation.z = 0.45; fpScene.add(handA);
const handB = new THREE.Mesh(new THREE.BoxGeometry(0.012, 0.09, 0.01), fMetal);
handB.position.set(0.16, 2.25, 2.88); handB.rotation.z = -1.1; fpScene.add(handB);
// door side light switch
fbox(0.10, 0.16, 0.03, 0.92, 1.25, -2.90, fPillow);
// contact shadows under small props
addShadowRect(0.68, 0.68, 1.75, 1.85);
addShadowRect(1.0, 0.8, 2.4, 0.6);
addShadowRect(0.5, 0.4, 1.5, 1.0);
addShadowRect(0.42, 0.42, 1.95, -2.72);
addShadowRect(0.44, 0.44, 3.55, -0.8);
addShadowRect(0.6, 0.6, 2.95, -1.35);
// south wall notice board + duty rota
fbox(1.05, 0.62, 0.03, 0.55, 1.55, 2.91, fPillow);
fbox(0.95, 0.52, 0.02, 0.55, 1.55, 2.89, fWall2);
for (let i = 0; i < 4; i++) fbox(0.72, 0.025, 0.01, 0.55, 1.38 + i * 0.07, 2.88, fWood);
roomPoster('值日|表|今天', 0.55, 1.82, 2.90, '#d8b060', Math.PI);
const boardPin = new THREE.Mesh(new THREE.SphereGeometry(0.025, 6, 5), fMark);
boardPin.position.set(0.2, 1.72, 2.88); fpScene.add(boardPin);
const boardPin2 = new THREE.Mesh(new THREE.SphereGeometry(0.025, 6, 5), fMetal);
boardPin2.position.set(0.9, 1.45, 2.88); fpScene.add(boardPin2);
fbox(0.10, 0.08, 0.025, -3.91, 0.34, 1.60, fPillow);
fbox(0.10, 0.08, 0.025, -3.91, 0.34, 0.95, fPillow);
fbox(0.05, 0.85, 0.03, -3.91, 0.55, 1.05, fMetal);
fbox(0.36, 0.42, 0.14, -1.25, 0.85, -2.84, fmat(0x3a4a6a, 0.95));
fbox(0.04, 0.5, 0.04, -1.25, 1.35, -2.84, fMetal);
const bagStrap = new THREE.Mesh(new THREE.TorusGeometry(0.16, 0.025, 6, 12), fMetal);
bagStrap.position.set(-1.25, 1.42, -2.83); bagStrap.rotation.y = Math.PI / 2; fpScene.add(bagStrap);
// desk life: keyboard, mouse, cup, noodles, headphones, phone
fbox(0.52, 0.025, 0.16, -2.92, 0.82, -1.05, fMetal);
for (let row = 0; row < 3; row++) for (let k = 0; k < 8; k++) fbox(0.035, 0.012, 0.025, -3.13 + k * 0.055, 0.836, -1.13 + row * 0.045, fWall2);
fbox(0.10, 0.025, 0.13, -2.70, 0.82, -0.72, fMetal);
const cup = new THREE.Mesh(new THREE.CylinderGeometry(0.07, 0.055, 0.13, 9), fPillow);
cup.position.set(-2.95, 0.88, -0.42); fpScene.add(cup);
const noodle = new THREE.Mesh(new THREE.CylinderGeometry(0.085, 0.07, 0.15, 9), fMark);
noodle.position.set(-3.10, 0.885, 0.42); fpScene.add(noodle);
const headset = new THREE.Mesh(new THREE.TorusGeometry(0.09, 0.018, 5, 12, Math.PI), fMetal);
headset.position.set(-2.95, 0.88, -0.72); headset.rotation.x = Math.PI / 2; headset.rotation.z = Math.PI; fpScene.add(headset);
fbox(0.075, 0.02, 0.14, -2.80, 0.83, -0.30, fPillow);
fbox(0.025, 0.015, 0.05, -2.80, 0.845, -0.30, fMark);
// backpack / sneakers by the bunk
fbox(0.48, 0.55, 0.26, 1.75, 0.30, 1.85, fmat(0x3a4a4a, 0.95));
fbox(0.14, 0.08, 0.32, 1.45, 0.04, 0.95, fPillow);
fbox(0.14, 0.08, 0.32, 1.63, 0.04, 1.02, fPillow);

// window curtain / frame
for (const dz of [-1.15, 1.15]) fbox(0.12, 2.0, 0.35, 3.72, 1.6, dz, fmat(0x6a5a48, 0.95));
fbox(0.12, 0.12, 2.5, 3.72, 2.55, 0, fWood);
fbox(0.12, 0.12, 2.5, 3.72, 0.65, 0, fWood);
// bed / window / door side density (416)
// window frame, sill, curtains, plant
for (const dz of [-1.12, 1.12]) fbox(0.10, 2.15, 0.08, 3.72, 1.65, dz, fWood);
fbox(0.10, 0.10, 2.35, 3.72, 2.62, 0, fWood);
fbox(0.10, 0.10, 2.35, 3.72, 0.65, 0, fWood);
fbox(0.35, 0.07, 2.55, 3.62, 0.94, 0, fWood);
const curtainMat = fmat(0x4a3a36, 0.95);
fbox(0.06, 2.05, 0.30, 3.64, 1.62, -1.22, curtainMat);
fbox(0.06, 2.05, 0.30, 3.64, 1.62, 1.22, curtainMat);
const pot = new THREE.Mesh(new THREE.CylinderGeometry(0.12, 0.09, 0.18, 8), fmat(0x8a5a3a, 0.9));
pot.position.set(3.55, 1.07, -0.8); fpScene.add(pot);
for (let i = 0; i < 5; i++) {
  const leaf = new THREE.Mesh(new THREE.BoxGeometry(0.16, 0.03, 0.05), fmat(0x3a6a3a, 0.9));
  leaf.position.set(3.52 + (i % 2) * 0.04, 1.17 + i * 0.06, -0.8 + (i - 2) * 0.035);
  leaf.rotation.z = (i - 2) * 0.25; fpScene.add(leaf);
}
// east wall posters above bunks
roomPoster('416|夜谈|规则', 3.88, 2.15, -1.55, '#d8b060', -Math.PI / 2);
roomPoster('明天|没课|睡觉', 3.88, 2.05, 1.45, '#7ab890', -Math.PI / 2);
// bunk ladder, privacy curtain, towels, caddy
fbox(0.05, 1.9, 0.05, 1.68, 0.95, -1.85, fMetal);
fbox(0.05, 1.9, 0.05, 1.68, 0.95, -0.85, fMetal);
for (let i = 0; i < 5; i++) fbox(0.05, 0.04, 1.0, 1.68, 0.35 + i * 0.33, -1.35, fMetal);
// privacy curtain: rail + folded cloth, not a black slab
fbox(0.05, 0.04, 1.9, 1.76, 1.58, -1.35, fMetal);
function makeCurtainTexture() {
  const c = document.createElement('canvas'); c.width = 128; c.height = 64;
  const g = c.getContext('2d');
  g.fillStyle = '#3a4652'; g.fillRect(0, 0, 128, 64);
  for (let x = 0; x < 128; x++) {
    const shade = 0.55 + 0.45 * (0.5 + 0.5 * Math.sin(x * 0.23 + Math.sin(x * 0.07)));
    g.fillStyle = `rgba(20,28,36,${0.18 + shade * 0.22})`;
    g.fillRect(x, 0, 1, 64);
    if (x % 9 === 0) { g.fillStyle = 'rgba(200,210,220,.10)'; g.fillRect(x, 0, 1, 64); }
  }
  for (let i = 0; i < 120; i++) {
    g.fillStyle = `rgba(10,14,20,${Math.random() * 0.08})`;
    g.fillRect(Math.random() * 128, Math.random() * 64, 1, 1 + Math.random() * 2);
  }
  const t = new THREE.CanvasTexture(c); t.colorSpace = THREE.SRGBColorSpace; return t;
}
const curtainPlane = new THREE.Mesh(
  new THREE.PlaneGeometry(1.72, 0.88),
  new THREE.MeshStandardMaterial({ map: makeCurtainTexture(), roughness: 0.95, side: THREE.DoubleSide })
);
curtainPlane.rotation.y = Math.PI / 2;
curtainPlane.position.set(1.76, 1.13, -1.35);
fpScene.add(curtainPlane);
fbox(0.06, 0.05, 0.5, 1.80, 1.18, -1.62, fmat(0x7a6a50, 0.9));
fbox(0.30, 0.04, 0.36, 2.95, 1.03, -1.35, fWood);
fbox(0.05, 0.16, 0.05, 2.95, 0.95, -1.35, fMetal);
for (let i = 0; i < 3; i++) fbox(0.04, 0.42, 0.26, 1.89, 1.10, -0.4 + i * 0.3, fmat([0x8a4a3a, 0x4a5a6a, 0x6a5a3a][i], 0.95));
// door side: hooks, jacket, umbrella, shoes
fbox(0.06, 0.06, 0.06, 1.35, 1.90, -2.87, fMetal);
fbox(0.44, 0.68, 0.12, 1.35, 1.45, -2.84, fmat(0x3a4a5a, 0.95));
fbox(0.08, 0.30, 0.08, 1.90, 0.55, -2.82, fMetal);
const umbrella = new THREE.Mesh(new THREE.CylinderGeometry(0.06, 0.12, 0.55, 8), fmat(0x5a2a2a, 0.9));
umbrella.position.set(1.95, 0.45, -2.72); fpScene.add(umbrella);
fbox(0.70, 0.28, 0.28, 1.65, 0.20, -2.30, fWood);
for (let i = 0; i < 3; i++) fbox(0.18, 0.07, 0.24, 1.5 + i * 0.16, 0.38, -2.30, fPillow);
// fairy lights over the window
for (let i = 0; i < 9; i++) {
  const b = new THREE.Mesh(new THREE.SphereGeometry(0.025, 6, 5), fMark);
  b.position.set(3.55, 2.55 - Math.sin(i * 0.8) * 0.06, -1.1 + i * 0.27); fpScene.add(b);
}
// darker wall-floor contact strips
addShadowRect(8.0, 0.28, 0, -2.78);
addShadowRect(8.0, 0.28, 0, 2.78);
addShadowRect(0.28, 5.6, -3.78, 0);
addShadowRect(0.28, 5.6, 3.78, 0);
// AC + ceiling fan
fbox(1.7, 0.35, 0.3, 0, 2.55, -2.85, fPillow);
const fanHub = new THREE.Mesh(new THREE.CylinderGeometry(0.12, 0.12, 0.12, 10), fMetal);
fanHub.position.set(0, 2.9, 0); fpScene.add(fanHub);
for (let i = 0; i < 3; i++) {
  const blade = new THREE.Mesh(new THREE.BoxGeometry(1.0, 0.03, 0.22), fCloth);
  blade.position.set(0, 2.88, 0); blade.rotation.y = i * Math.PI * 2 / 3; blade.translateX(0.5); fpScene.add(blade);
}
// three roommates (static)
const roommateMeshes = [];
function roommate(x, z, color, sitting) {
  const body = fbox(0.44, 0.55, 0.3, x, sitting ? 0.75 : 1.05, z, fmat(color, 0.9));
  const head = new THREE.Mesh(new THREE.SphereGeometry(0.18, 10, 8), fmat(0xd8a878, 0.75));
  head.position.set(x, sitting ? 1.18 : 1.48, z); fpScene.add(head);
  const neck = fbox(0.12, 0.1, 0.12, x, sitting ? 1.03 : 1.33, z, fmat(0xd8a878, 0.8));
  const armL = fbox(0.1, 0.34, 0.12, x - 0.27, sitting ? 0.78 : 1.08, z, fmat(color, 0.9));
  const armR = fbox(0.1, 0.34, 0.12, x + 0.27, sitting ? 0.78 : 1.08, z, fmat(color, 0.9));
  const legs = fbox(0.5, 0.1, 0.1, x, sitting ? 0.48 : 0.78, z, fMetal);
  roommateMeshes.push(body, head, neck, armL, armR, legs);
}
roommate(-2.75, 0.7, 0x3a5a8a, true);
roommate(-2.75, 1.9, 0x8a4a3a, true);
roommate(1.7, -0.1, 0xc8a050, false);
// light// light
const fpAmbient = new THREE.AmbientLight(0xa8b4c0, 0.85);
fpScene.add(fpAmbient);
const fpCeil = new THREE.SpotLight(0xffd8a0, 2.4, 8, 1.05, 0.9, 1.0);
fpCeil.position.set(0, 2.75, 0);
fpCeil.target.position.set(0, 0, 0); fpScene.add(fpCeil, fpCeil.target);
const fpFill = new THREE.SpotLight(0xffd0a0, 0.8, 9, 1.15, 1.0, 1.0);
fpFill.position.set(0, 2.1, 1.6);
fpFill.target.position.set(0, 0, 1.6); fpScene.add(fpFill, fpFill.target);
const fpLamp = new THREE.Mesh(new THREE.CylinderGeometry(0.22, 0.22, 0.08, 12), new THREE.MeshStandardMaterial({ color: 0xfff0c0, emissive: 0xffd8a0, emissiveIntensity: 1.5 }));
fpLamp.position.set(0, 2.95, 0); fpScene.add(fpLamp);
const fpFlash = new THREE.SpotLight(0xfff0d0, 10, 18, 0.8, 1.0, 1.1);
fpFlash.position.set(0, 0, 0); fpFlash.target.position.set(0, 0, -6);
fpCamera.add(fpFlash); fpCamera.add(fpFlash.target); fpScene.add(fpCamera);
// silhouette
const silhouette = new THREE.Group();
const darkMat = new THREE.MeshBasicMaterial({ color: 0x050607 });
const sb = new THREE.Mesh(new THREE.BoxGeometry(0.5, 1.3, 0.3), darkMat); sb.position.y = 0.9; silhouette.add(sb);
const sh = new THREE.Mesh(new THREE.BoxGeometry(0.32, 0.3, 0.3), darkMat); sh.position.y = 1.75; silhouette.add(sh);
silhouette.position.set(0, 0, -2.2);
fpScene.add(silhouette);
// CRT bank on the left wall (MOLE-like information wall)
const crtGreen = new THREE.MeshStandardMaterial({ color:0x061008, emissive:0x4a9a5a, emissiveIntensity:0.9 });
const crtAmber = new THREE.MeshStandardMaterial({ color:0x100c04, emissive:0xc08a30, emissiveIntensity:0.9 });
const crtBlue = new THREE.MeshStandardMaterial({ color:0x061018, emissive:0x3a8aaa, emissiveIntensity:0.9 });
for (let i = 0; i < 3; i++) {
  const z = -1.9 + i * 0.8;
  fbox(0.06, 0.44, 0.64, -3.84, 1.6, z, fMetal);
  fbox(0.02, 0.32, 0.5, -3.80, 1.6, z, [crtGreen, crtAmber, crtBlue][i]);
  fbox(0.03, 0.05, 0.12, -3.78, 1.38, z + 0.2, fMetal);
}
const crtScreens = [];
function makeCrtTexture(lines, color) {
  const c = document.createElement('canvas'); c.width = 128; c.height = 80;
  const g = c.getContext('2d');
  g.fillStyle = '#050806'; g.fillRect(0, 0, 128, 80);
  g.fillStyle = color; g.font = 'bold 13px monospace';
  for (let i = 0; i < lines.length; i++) g.fillText(lines[i], 9, 20 + i * 14);
  g.strokeStyle = color; g.globalAlpha = 0.35; g.strokeRect(3, 3, 122, 74);
  return new THREE.CanvasTexture(c);
}
function addCrtScreen(z, lines) {
  const mat = new THREE.MeshBasicMaterial({ map: makeCrtTexture(lines, '#7ad08a'), transparent: false });
  const p = new THREE.Mesh(new THREE.PlaneGeometry(0.46, 0.3), mat);
  p.position.set(-3.78, 1.6, z); p.rotation.y = Math.PI / 2; fpScene.add(p);
  crtScreens.push({ mesh:p, before:mat.map, after:makeCrtTexture(['NO SIGNAL', '03:17', '...'], '#d09050') });
}
addCrtScreen(-1.9, ['SYS 03', 'CAM2 02', 'TEMP 19', 'NET 03']);
addCrtScreen(-1.1, ['2F ISO', 'POWER 62', 'DOOR LOCK', 'ELEV 1F']);
addCrtScreen(-0.3, ['MAIL 04', 'CAMPUS', 'LIVE 00:03', 'NO SIGNAL']);
fbox(0.55, 0.04, 0.22, -2.95, 0.84, -1.05, fMetal);
fbox(0.5, 0.03, 0.04, -2.95, 0.88, -1.15, fMetal);
const fpCrt = new THREE.PointLight(0x5aa87a, 0.25, 3.4);
fpCrt.position.set(-3.2, 1.35, -1.05); fpScene.add(fpCrt);
const deskLamp = new THREE.PointLight(0xffb060, 0.15, 3.5);
deskLamp.position.set(-2.95, 1.25, 0.75); fpScene.add(deskLamp);
const windowLight = new THREE.DirectionalLight(0xffe8c0, 1.5);
windowLight.position.set(3.2, 2.0, 0);
windowLight.target.position.set(0, 0.8, 0); fpScene.add(windowLight, windowLight.target);
const fpHemi = new THREE.HemisphereLight(0xfff0d8, 0x7a6a58, 0.9);
fpScene.add(fpHemi);
const roomSun = new THREE.DirectionalLight(0xffe0b0, 1.2);
roomSun.position.set(4, 3.2, 1.5); fpScene.add(roomSun);
const coolFill = new THREE.PointLight(0x6a9ab0, 0, 6);
coolFill.position.set(-2.0, 1.5, 1.4); fpScene.add(coolFill);
// after-disaster dressing group
const roomAfter = new THREE.Group(); fpScene.add(roomAfter); roomAfter.visible = false;
function abox(w, h, d, x, y, z, m) {
  const o = new THREE.Mesh(new THREE.BoxGeometry(w, h, d), m);
  o.position.set(x, y, z); o.castShadow = true; o.receiveShadow = true; roomAfter.add(o); return o;
}
const boardMat = fmat(0x3a2a1c, 0.95);
for (let i = 0; i < 4; i++) abox(0.12, 0.26, 2.5, 3.74, 1.15 + i * 0.34, 0, boardMat);
abox(0.5, 0.18, 2.3, 3.55, 1.0, 0, fWood);
abox(1.5, 0.18, 0.14, 0, 1.0, -2.62, boardMat);
abox(1.7, 0.14, 0.12, 0, 1.35, -2.62, boardMat);
// huddle corner
abox(1.9, 0.08, 1.1, 0.9, 0.04, 1.75, fmat(0x4a4238, 0.95));
abox(1.7, 0.1, 0.9, 0.9, 0.12, 1.75, fmat(0x3a3a3a, 0.95));
abox(0.6, 0.12, 0.35, 0.5, 0.2, 1.45, fPillow);
abox(0.28, 0.38, 0.28, 1.65, 0.19, 1.9, fMetal);
abox(0.18, 0.12, 0.18, 1.65, 0.42, 1.9, new THREE.MeshStandardMaterial({ color:0xffd890, emissive:0xffb060, emissiveIntensity:1.2 }));
abox(0.16, 0.3, 0.16, 0.2, 0.15, 1.3, fMetal);
abox(0.35, 0.25, 0.25, 1.5, 0.12, 0.7, fmat(0x5a5040, 0.9));
abox(0.7, 0.03, 0.5, 2.7, 0.02, 0.4, fmat(0x8a8478, 0.9));
const roomLantern = new THREE.PointLight(0xffb060, 0, 3.0);
roomLantern.position.set(1.65, 0.6, 1.9); fpScene.add(roomLantern);

// loot markers
for (const [k, x, y, z] of [['desk', -3.15, 1.05, 0.8], ['bed', 2.5, 0.9, 1.15]]) {
  const m = new THREE.Mesh(new THREE.BoxGeometry(0.16, 0.16, 0.16), fMark);
  m.position.set(x, y, z); m.material = fMark.clone(); m.material.emissive = new THREE.Color(0xffd050); m.material.emissiveIntensity = 1.5;
  fpScene.add(m); fpMarkers[k] = m;
}

// ---------------------------------------------------------------- apartment hall (4 floors x 12 rooms)
const hallScene = new THREE.Scene();
hallScene.background = new THREE.Color(0x0a0c0e);
const hallCamera = new THREE.PerspectiveCamera(78, 16 / 9, 0.05, 100);
hallCamera.rotation.order = 'YXZ';
const hallPlayer = { yaw: -Math.PI / 2, pitch: 0 };
let hallFloor = 1;
const HALL_FLOOR_H = 3.2;
const HALL_FLOORS = 4;
const hWall = fmat(0xa09a8e, 0.95);
const hWall2 = fmat(0x7a786e, 0.95);
const hFloor = fmat(0x5e5e54, 0.95);
const hCeil = fmat(0x4a4a44, 0.95);
const hDoor = fmat(0x6a4a32, 0.9);
const hDoorRed = fmat(0x8a4a3a, 0.9);
const hFrame = fmat(0x3a3e40, 0.7);
const hElevMetal = fmat(0xa8b0b0, 0.35);
const hElevDark = fmat(0x14181a, 0.55);
const hElevBrass = fmat(0xb08a40, 0.4);
const hStep = fmat(0x6a6658, 0.95);
const hLamp = new THREE.MeshStandardMaterial({ color:0xfff0c0, emissive:0xffd8a0, emissiveIntensity:1.2, roughness:0.4 });

function hbox(w, h, d, x, y, z, m) {
  const o = new THREE.Mesh(new THREE.BoxGeometry(w, h, d), m);
  o.position.set(x, y, z);
  o.castShadow = true; o.receiveShadow = true;
  hallScene.add(o);
  return o;
}
function hallLabel(text, x, y, z, color = '#e8e0d0') {
  const c = document.createElement('canvas'); c.width = 128; c.height = 64;
  const g = c.getContext('2d');
  g.fillStyle = 'rgba(10,18,14,0.9)'; g.fillRect(16, 8, 96, 48);
  g.strokeStyle = '#d8e0d0'; g.strokeRect(16, 8, 96, 48);
  g.fillStyle = color; g.font = 'bold 28px "Microsoft YaHei", sans-serif';
  g.textAlign = 'center'; g.textBaseline = 'middle'; g.fillText(text, 64, 33);
  const tex = new THREE.CanvasTexture(c);
  const sp = new THREE.Sprite(new THREE.SpriteMaterial({ map: tex, transparent: true, depthWrite: false }));
  sp.scale.set(0.34, 0.17, 1); sp.position.set(x, y, z); hallScene.add(sp);
  return sp;
}
const doorXs = [-7.5, -4.5, -1.5, 1.5, 4.5, 7.5];
const hallLights = [];
const hallElevDoors = [];
let hallElevOpen = false;
let hallElevPending = false;
let inCab = false;
let cabTraveling = false;
const hallCabButtons = [];
const hallFacadeDoors = [];
const hallDoorLamps = [];
const hallStageDoors = [];
const cabHitMat = new THREE.MeshBasicMaterial({ transparent:true, opacity:0, depthWrite:false });
for (let f = 0; f < HALL_FLOORS; f++) {
  const y = f * HALL_FLOOR_H;
  hbox(18.0, 0.16, 3.0, 0, y - 0.08, 0, hFloor);
  hbox(18.0, 0.14, 3.0, 0, y + HALL_FLOOR_H - 0.07, 0, hCeil);
  hbox(18.0, HALL_FLOOR_H, 0.18, 0, y + HALL_FLOOR_H / 2, -1.55, hWall);
  hbox(18.0, HALL_FLOOR_H, 0.18, 0, y + HALL_FLOOR_H / 2, 1.55, hWall);
  for (const side of [-1, 1]) {
    for (let i = 0; i < doorXs.length; i++) {
      const x = doorXs[i];
      const num = f * 100 + (side < 0 ? i + 1 : i + 7);
      const dm = num === 101 ? hDoorRed : hDoor;
      hbox(0.95, 2.05, 0.08, x, y + 1.02, side * 1.44, dm);
      hbox(1.12, 0.1, 0.12, x, y + 2.1, side * 1.44, hFrame);
      hbox(0.1, 2.1, 0.12, x - 0.5, y + 1.05, side * 1.44, hFrame);
      hbox(0.1, 2.1, 0.12, x + 0.5, y + 1.05, side * 1.44, hFrame);
      hbox(0.1, 0.1, 0.12, x + 0.32, y + 1.0, side * 1.39, hLamp);
      hallLabel(String(num), x, y + 2.28, side * 1.43);
    }
  }
  const pl = new THREE.PointLight(0xffd8a0, 3.4, 18);
  pl.position.set(0, y + 2.65, 0); hallScene.add(pl); hallLights.push(pl);
  hbox(0.8, 0.06, 0.25, -3.6, y + 2.9, 0, hLamp);
  hbox(0.8, 0.06, 0.25, 3.6, y + 2.9, 0, hLamp);
}
// elevator (east end)
for (let f = 0; f < HALL_FLOORS; f++) {
  const y = f * HALL_FLOOR_H;
  hbox(0.16, 2.5, 0.16, 9.06, y + 1.25, -1.06, hElevDark);
  hbox(0.16, 2.5, 0.16, 9.06, y + 1.25, 1.06, hElevDark);
  hbox(0.16, 0.16, 2.2, 9.06, y + 2.42, 0, hElevDark);
  hbox(0.14, 2.5, 0.14, 9.00, y + 1.25, -1.08, hElevMetal);
  hbox(0.14, 2.5, 0.14, 9.00, y + 1.25, 1.08, hElevMetal);
  hbox(0.14, 0.14, 2.28, 9.00, y + 2.54, 0, hElevMetal);
  hbox(0.22, 0.06, 2.2, 8.98, y + 0.05, 0, hElevMetal);
  hbox(0.04, 0.035, 1.55, 8.99, y + 2.38, 0, hLamp);
  hbox(0.10, 0.34, 0.22, 8.96, y + 1.25, 0.72, hElevDark);
  hbox(0.06, 0.08, 0.08, 8.93, y + 1.34, 0.72, hLamp);
  hbox(0.06, 0.08, 0.08, 8.93, y + 1.12, 0.72, hElevBrass);
  function makeCabDoor(z) {
    const g = new THREE.Group();
    g.position.set(9.15, y + 1.15, z);
    hallScene.add(g);
    const add = (w,h,d,x2,y2,z2,m) => { const o = new THREE.Mesh(new THREE.BoxGeometry(w,h,d), m); o.position.set(x2,y2,z2); g.add(o); return o; };
    add(0.08, 2.1, 0.92, 0, 0, 0, hElevMetal);
    add(0.012, 1.82, 0.82, -0.046, 0, 0, hElevMetal);
    add(0.018, 0.22, 0.88, -0.052, -0.72, 0, hElevMetal);
    add(0.018, 0.035, 0.80, -0.052, 0.90, 0, hElevBrass);
    add(0.018, 0.16, 0.88, -0.052, 0.76, 0, hElevDark);
    add(0.018, 2.05, 0.025, -0.052, 0, 0, hElevDark);
    add(0.018, 2.05, 0.025, -0.052, 0, -0.43, hElevMetal);
    add(0.018, 2.05, 0.025, -0.052, 0, 0.43, hElevMetal);
    return g;
  }
  const dl = makeCabDoor(-0.46);
  const dr = makeCabDoor(0.46);
  hallElevDoors.push({ f, l: dl, r: dr });
  hbox(0.2, 0.12, 2.3, 9.05, y + 2.55, 0, hFrame);
  hbox(0.12, 0.12, 0.12, 8.85, y + 1.25, -0.8, hLamp);
  if (f === 1) {
    // 2F quarantine corridor dressing: frames, handles, plates, pipes, baseboards
    for (const side of [-1, 1]) {
      for (const dx of doorXs) {
        const zz = side * 1.44;
        hbox(1.24, 0.08, 0.06, dx, y + 2.34, zz, hFrame);
        hbox(0.06, 2.34, 0.06, dx - 0.56, y + 1.17, zz, hFrame);
        hbox(0.06, 2.34, 0.06, dx + 0.56, y + 1.17, zz, hFrame);
        hbox(0.10, 0.04, 0.04, dx + 0.36, y + 1.06, zz + side * -0.04, hDoor);
        hbox(0.26, 0.12, 0.025, dx, y + 2.06, zz + side * -0.05, hLamp);
      }
      hbox(15.6, 0.16, 0.05, 0, y + 0.08, side * 1.48, hFrame);
      hbox(15.6, 0.05, 0.05, 0, y + 2.62, side * 1.30, hFrame);
      hbox(15.6, 0.035, 0.035, 0, y + 2.72, side * 1.36, hFrame);
    }
    for (const px of [-7.4, -3.4, 0.6, 4.6]) hbox(0.05, 2.55, 0.05, px, y + 1.3, -1.30, hFrame);
    for (const lx of [-6.5, 0, 6.5]) {
      hbox(0.9, 0.06, 0.22, lx, y + 2.95, 0, hFrame);
      hbox(0.7, 0.02, 0.14, lx, y + 2.91, 0, hLamp);
    }
    // fire hose cabinet + extinguisher
    hbox(0.42, 0.55, 0.16, -2.55, y + 1.30, -1.43, hDoorRed);
    hbox(0.32, 0.08, 0.08, -2.55, y + 1.42, -1.48, hDoor);
    hbox(0.10, 0.26, 0.10, 3.10, y + 0.95, -1.42, hDoorRed);
    hbox(0.14, 0.05, 0.14, 3.10, y + 1.10, -1.42, hFrame);
    // wall notices and scuffs
    hbox(0.48, 0.62, 0.02, 1.35, y + 1.55, -1.44, hLamp);
    hbox(0.34, 0.46, 0.02, -1.0, y + 1.5, 1.44, hLamp);
    for (const [sx, sz] of [[-5.2, 1.42], [2.1, -1.42], [7.0, 1.42]]) hbox(0.5, 0.03, 0.02, sx, y + 0.35, sz, hFrame);
    for (const hx of [-6.5, -2.0, 3.5, 7.0]) hbox(0.12, 0.03, 0.03, hx, y + 1.02, -1.42, hLamp);
    hallLabel('安全出口', 6.8, y + 2.55, -1.40, '#7ab890');
  }
  // physical floor plate above the doors (avoid giant sprites at close range)
  {
    const fc = document.createElement('canvas'); fc.width = 128; fc.height = 64;
    const fg = fc.getContext('2d');
    fg.fillStyle = '#0a0c0e'; fg.fillRect(0,0,128,64);
    fg.strokeStyle = '#c8a050'; fg.strokeRect(3,3,122,58);
    fg.fillStyle = '#f0d090'; fg.font = 'bold 38px monospace'; fg.textAlign = 'center'; fg.textBaseline = 'middle'; fg.fillText((f+1)+'F',64,33);
    const fp = new THREE.Mesh(new THREE.PlaneGeometry(0.56, 0.28), new THREE.MeshBasicMaterial({ map:new THREE.CanvasTexture(fc), transparent:true }));
    fp.position.set(9.0, y + 2.55, 0); fp.rotation.y = -Math.PI / 2; hallScene.add(fp);
  }
  // cab interior behind the hall doors, so open doors show a real car
  hbox(2.3, 0.1, 2.2, 10.35, y + 0.02, 0, hFloor);
  hbox(2.3, 0.1, 2.2, 10.35, y + HALL_FLOOR_H - 0.08, 0, hCeil);
  hbox(0.12, HALL_FLOOR_H, 2.2, 11.45, y + HALL_FLOOR_H / 2, 0, hFrame);
  hbox(2.3, HALL_FLOOR_H, 0.12, 10.35, y + HALL_FLOOR_H / 2, -1.08, hWall);
  hbox(2.3, HALL_FLOOR_H, 0.12, 10.35, y + HALL_FLOOR_H / 2, 1.08, hWall);
  hbox(0.1, 2.1, 0.6, 11.35, y + 1.3, 0, hDoor);
  hbox(0.1, 0.7, 0.4, 11.35, y + 1.35, 0.62, hFrame);
  for (let bi = 0; bi < 4; bi++) {
    hbox(0.06, 0.08, 0.08, 11.28, y + 1.62 - bi * 0.14, 0.62, hLamp);
    const hit = new THREE.Mesh(new THREE.SphereGeometry(0.13, 6, 5), cabHitMat);
    hit.position.set(11.28, y + 1.62 - bi * 0.14, 0.62);
    hit.userData.floor = bi + 1;
    hallScene.add(hit); hallCabButtons.push(hit);
  }
  hbox(2.1, 0.02, 1.9, 10.35, y + 0.1, 0, hLamp);
  const doorLamp = new THREE.PointLight(0xffe0b0, 3.2, 5.8);
  doorLamp.position.set(8.55, y + 2.45, 0);
  hallScene.add(doorLamp);
  const cabLight = new THREE.PointLight(0xffe8c0, 3.2, 4.8);
  cabLight.position.set(10.4, y + 2.3, 0);
  hallScene.add(cabLight);
  {
    const slm = new THREE.MeshBasicMaterial({ color:0xc04030 });
    const sl = new THREE.Mesh(new THREE.BoxGeometry(0.42, 0.12, 0.06), slm);
    sl.position.set(8.86, y + 2.32, 0); hallScene.add(sl);
    hallDoorLamps.push({ f, mat:slm });
    const dm = new THREE.MeshStandardMaterial({ color:0x98a2a2, roughness:0.55, metalness:0.35 });
    for (const side of [-1, 1]) {
      const panel = new THREE.Mesh(new THREE.BoxGeometry(0.06, 2.08, 0.58), dm);
      panel.position.set(9.06, y + 1.15, side * 0.29);
      panel.userData.keep = true; hallScene.add(panel);
      hallStageDoors.push({ f, side, mesh:panel });
    }
  }
  // stronger elevator frame, call plate, cab handrails/mirror
  hbox(0.12, 2.46, 0.12, 9.04, y + 1.23, -1.04, hFrame);
  hbox(0.12, 2.46, 0.12, 9.04, y + 1.23, 1.04, hFrame);
  hbox(0.12, 0.12, 2.2, 9.04, y + 2.46, 0, hFrame);
  hbox(0.08, 0.28, 0.05, 8.96, y + 1.24, 0.78, hFrame);
  hbox(0.09, 0.08, 0.09, 8.93, y + 1.30, 0.78, hLamp);
  hbox(0.09, 0.08, 0.09, 8.93, y + 1.08, 0.78, hDoor);
  hbox(1.85, 0.05, 0.05, 10.35, y + 1.15, -0.98, hFrame);
  hbox(1.85, 0.05, 0.05, 10.35, y + 1.15, 0.98, hFrame);
  hbox(0.04, 1.25, 1.75, 11.36, y + 1.55, 0, hDoor);
  hbox(0.035, 0.16, 1.9, 11.33, y + 2.22, 0, hFrame);
  hbox(0.9, 0.02, 1.5, 10.35, y + 0.03, 0, hDoor);
}
// 2F practical ceiling lights, independent from the per-floor fill
const hall2FLights = [];
for (const lx of [-6.4, 0, 6.4]) {
  const pl = new THREE.SpotLight(0xffd8b0, 0, 8, 1.0, 0.85, 1.0);
  pl.position.set(lx, HALL_FLOOR_H + 2.62, 0);
  pl.target.position.set(lx, HALL_FLOOR_H, 0);

  hallScene.add(pl, pl.target); hall2FLights.push(pl);
}
const hall2FPools = [];
function makePoolTexture() {
  const c = document.createElement('canvas'); c.width = 128; c.height = 64;
  const g = c.getContext('2d');
  const grd = g.createRadialGradient(64, 32, 2, 64, 32, 62);
  grd.addColorStop(0, 'rgba(255,224,168,0.65)');
  grd.addColorStop(0.55, 'rgba(255,200,130,0.22)');
  grd.addColorStop(1, 'rgba(255,190,120,0)');
  g.fillStyle = grd; g.fillRect(0, 0, 128, 64);
  return new THREE.CanvasTexture(c);
}
const poolTex = makePoolTexture();
for (const lx of [-6.4, 0, 6.4]) {
  const mat = new THREE.MeshBasicMaterial({ map: poolTex, transparent: true, opacity: 0.55, depthWrite: false, blending: THREE.AdditiveBlending });
  const pool = new THREE.Mesh(new THREE.PlaneGeometry(3.4, 2.2), mat);
  pool.rotation.x = -Math.PI / 2; pool.position.set(lx, HALL_FLOOR_H + 0.025, 0);
  pool.visible = false; hallScene.add(pool); hall2FPools.push(pool);
}
// entrance / exit
hbox(0.12, 2.4, 1.5, -9.06, 1.2, 0, hDoorRed);
hbox(0.2, 0.12, 1.7, -9.06, 2.45, 0, hFrame);
hallLabel('出口', -9.0, 2.75, 0);
const hallAmbient = new THREE.AmbientLight(0xa8b4c0, 0.95);
hallScene.add(hallAmbient);

// ---------------------------------------------------------------- real elevator cab
const elevatorScene = new THREE.Scene();
elevatorScene.background = new THREE.Color(0x0a0c0e);
const elevatorCamera = new THREE.PerspectiveCamera(78, 16 / 9, 0.05, 100);
elevatorCamera.rotation.order = 'YXZ';
const elevatorPlayer = { yaw: 0, pitch: 0 };
let elevatorFloor = 1;
let elevatorDoorsOpen = true;
let elevatorDoorTarget = 1;
let elevatorMoving = false;
let elevatorDoorL = null, elevatorDoorR = null;
let elevatorDisplayCtx = null, elevatorDisplayTex = null;
const eWall = fmat(0x5e6264, 0.8);
const eWall2 = fmat(0x7a7e80, 0.7);
const eFloor = fmat(0x353a3c, 0.9);
const eDoor = fmat(0x9a9e9e, 0.45);
const ePanel = fmat(0x2e3234, 0.6);
const eButton = fmat(0xc8a050, 0.4);
function ebox(w, h, d, x, y, z, m) {
  const o = new THREE.Mesh(new THREE.BoxGeometry(w, h, d), m);
  o.position.set(x, y, z); o.castShadow = true; o.receiveShadow = true;
  elevatorScene.add(o); return o;
}
function eLabel(text, x, y, z) {
  const c = document.createElement('canvas'); c.width = 64; c.height = 64;
  const g = c.getContext('2d');
  g.fillStyle = '#0c1210'; g.fillRect(0, 0, 64, 64);
  g.strokeStyle = '#c8a050'; g.strokeRect(4, 4, 56, 56);
  g.fillStyle = '#f0e0b0'; g.font = 'bold 32px "Microsoft YaHei", sans-serif';
  g.textAlign = 'center'; g.textBaseline = 'middle'; g.fillText(text, 32, 34);
  const tex = new THREE.CanvasTexture(c);
  const plane = new THREE.Mesh(new THREE.PlaneGeometry(0.17, 0.17), new THREE.MeshBasicMaterial({ map: tex, transparent: true }));
  plane.position.set(x, y, z); plane.rotation.y = -Math.PI / 2;
  elevatorScene.add(plane);
}
// cab shell
ebox(2.5, 0.1, 2.5, 0, -0.05, 0, eFloor);
ebox(2.5, 0.1, 2.5, 0, 2.72, 0, eWall);
ebox(2.5, 2.8, 0.12, 0, 1.4, 1.25, eWall);
ebox(0.12, 2.8, 2.5, -1.25, 1.4, 0, eWall);
ebox(0.12, 2.8, 2.5, 1.25, 1.4, 0, eWall);
ebox(0.6, 2.8, 0.12, -0.95, 1.4, -1.25, eWall2);
ebox(0.6, 2.8, 0.12, 0.95, 1.4, -1.25, eWall2);
ebox(2.5, 0.5, 0.12, 0, 2.55, -1.25, eWall2);
// corridor diorama beyond the cab doors (so opening doors show a real hallway, not void)
ebox(3.0, 0.1, 5.2, 0, -0.05, -3.7, eFloor);
ebox(3.0, 0.1, 5.2, 0, 2.72, -3.7, eWall);
ebox(0.12, 2.8, 5.2, -1.45, 1.4, -3.7, eWall2);
ebox(0.12, 2.8, 5.2, 1.45, 1.4, -3.7, eWall2);
ebox(3.0, 2.8, 0.12, 0, 1.4, -6.3, eWall);
ebox(0.10, 2.0, 1.0, -1.39, 1.0, -2.7, eDoor);
ebox(0.10, 2.0, 1.0, 1.39, 1.0, -2.7, eDoor);
ebox(0.10, 2.0, 1.0, -1.39, 1.0, -4.9, eDoor);
ebox(0.10, 2.0, 1.0, 1.39, 1.0, -4.9, eDoor);
const eHallLight = new THREE.PointLight(0xffe4b8, 1.6, 7);
eHallLight.position.set(0, 2.45, -3.6); elevatorScene.add(eHallLight);

// sliding doors
elevatorDoorL = ebox(1.16, 2.2, 0.08, -0.58, 1.1, -1.2, eDoor);
elevatorDoorR = ebox(1.16, 2.2, 0.08, 0.58, 1.1, -1.2, eDoor);
elevatorDoorL.position.x = -1.12; elevatorDoorR.position.x = 1.12;
// right-side button panel, four physical/clickable buttons
ebox(0.06, 1.0, 0.5, 1.2, 1.35, 0, ePanel);
const elevatorButtons = [];
for (let i = 0; i < 4; i++) {
  const floor = 4 - i;
  const y = 1.65 - i * 0.2;
  const b = new THREE.Mesh(new THREE.CylinderGeometry(0.055, 0.055, 0.035, 12), eButton);
  b.rotation.z = Math.PI / 2;
  b.position.set(1.17, y, 0.08);
  b.userData.floor = floor;
  elevatorScene.add(b);
  const hit = new THREE.Mesh(new THREE.SphereGeometry(0.14, 8, 6), new THREE.MeshBasicMaterial({ transparent:true, opacity:0, depthWrite:false }));
  hit.position.copy(b.position);
  hit.userData.floor = floor;
  elevatorScene.add(hit);
  elevatorButtons.push(hit);
  eLabel(String(floor), 1.145, y, 0.24);
}
// floor display above doors (physical plane)
const dCanvas = document.createElement('canvas'); dCanvas.width = 128; dCanvas.height = 64;
elevatorDisplayCtx = dCanvas.getContext('2d');
elevatorDisplayTex = new THREE.CanvasTexture(dCanvas);
const dPlane = new THREE.Mesh(new THREE.PlaneGeometry(0.8, 0.4), new THREE.MeshBasicMaterial({ map: elevatorDisplayTex, transparent: true }));
dPlane.position.set(0, 2.42, -1.18);
elevatorScene.add(dPlane);
// lights
elevatorScene.add(new THREE.AmbientLight(0xa8b4c0, 0.8));
const eLight = new THREE.PointLight(0xffe8c0, 2.4, 6);
eLight.position.set(0, 2.55, 0); elevatorScene.add(eLight);

// ---------------------------------------------------------------- 2F quarantine: classmates + infected
const hallActors = [];
const hallZombies = [];
const hallZombies1F = [];
let zombieProto = null;
let zombieClips = [];
const pendingZombieDress = [];
const bloodMat = new THREE.MeshStandardMaterial({ color:0x5a1a14, roughness:0.95 });
function makeActor(x, z, kind, name, color, floor = 2) {
  const g = new THREE.Group();
  const floorY = (floor - 1) * HALL_FLOOR_H;
  g.position.set(x, floorY, z);
  const cloth = fmat(color, 0.9);
  const skin = fmat(kind === 'zombie' ? 0x7a9a6a : 0xd8a878, 0.8);
  const dark = fmat(0x1a1e20, 0.9);
  const body = new THREE.Mesh(new THREE.BoxGeometry(0.5, 0.55, 0.3), cloth); body.position.y = 0.82; g.add(body);
  const head = new THREE.Mesh(new THREE.SphereGeometry(0.2, 10, 8), skin); head.position.y = 1.24; g.add(head);
  if (kind === 'zombie') {
    const blood = new THREE.Mesh(new THREE.BoxGeometry(0.28, 0.12, 0.03), bloodMat);
    blood.position.set(0, 0.75, 0.16); g.add(blood);
  }
  const legL = new THREE.Group(); legL.position.set(-0.12, 0.5, 0);
  legL.add(new THREE.Mesh(new THREE.BoxGeometry(0.17, 0.5, 0.18), dark)); legL.children[0].position.y = -0.25;
  const legR = new THREE.Group(); legR.position.set(0.12, 0.5, 0);
  legR.add(new THREE.Mesh(new THREE.BoxGeometry(0.17, 0.5, 0.18), dark)); legR.children[0].position.y = -0.25;
  g.add(legL, legR);
  const armL = new THREE.Group(); armL.position.set(-0.32, 1.0, 0);
  armL.add(new THREE.Mesh(new THREE.BoxGeometry(0.13, 0.42, 0.14), cloth)); armL.children[0].position.y = -0.2;
  const armR = new THREE.Group(); armR.position.set(0.32, 1.0, 0);
  armR.add(new THREE.Mesh(new THREE.BoxGeometry(0.13, 0.42, 0.14), cloth)); armR.children[0].position.y = -0.2;
  if (kind === 'zombie') { armL.rotation.x = -1.2; armR.rotation.x = -1.2; }
  g.add(armL, armR);
  g.traverse((o) => { if (o.isMesh) { o.castShadow = false; o.receiveShadow = false; } });
  g.userData = { kind, name, hp: kind === 'zombie' ? 90 : 100, dead:false, attackCd:0, windup:0, stagger:0, patrolDir:1, speed:1.25, dmg:8, variant:'normal', talked:false, legL, legR, armL, armR, homeX:x, homeZ:z, floor };
  hallScene.add(g);
  hallActors.push(g);
  if (kind === 'zombie') { if (floor === 1) hallZombies1F.push(g); else hallZombies.push(g); }
  g.userData.label = hallLabel(name, x, floorY + 2.15, z, kind === 'zombie' ? '#e06040' : '#d8e8d0');
  return g;
}
makeActor(-4.5, 0.5, 'classmate', '小林', 0x3a5a8a);
makeActor(-2.5, -0.4, 'classmate', '阿哲', 0x8a4a3a);
makeActor(2.0, 0.2, 'zombie', '感染者', 0x4a5a3a);
makeActor(4.0, -0.3, 'zombie', '感染者', 0x4a5a3a);
const fastZ = makeActor(5.6, 0.4, 'zombie', '疾行者', 0x7a3a2a);
fastZ.userData.variant = 'fast';
fastZ.userData.hp = 50;
fastZ.userData.speed = 1.7;
fastZ.userData.dmg = 5;
fastZ.scale.set(1.05, 0.92, 1.05);
const bruteZ = makeActor(6.8, -0.2, 'zombie', '壮硕感染者', 0x5a3a2a);
bruteZ.userData.variant = 'brute'; bruteZ.userData.hp = 150; bruteZ.userData.speed = 0.85; bruteZ.userData.dmg = 14;
bruteZ.scale.set(1.22, 1.12, 1.22);
// quarantine dressing
hbox(1.6, 0.01, 0.8, 2.2, HALL_FLOOR_H + 0.02, 0.0, bloodMat);
hbox(1.0, 0.01, 0.5, 3.6, HALL_FLOOR_H + 0.02, -0.4, bloodMat);
hbox(0.7, 0.7, 0.5, -1.2, HALL_FLOOR_H + 0.35, -1.0, hDoor);
hbox(0.7, 0.7, 0.5, -1.2, HALL_FLOOR_H + 0.35, 1.0, hDoor);
hallLabel('2F 隔离层', 0, HALL_FLOOR_H + 2.75, 0, '#e8c060');
hbox(1.8, 0.9, 0.35, -0.8, HALL_FLOOR_H + 0.45, -1.0, hDoor);
hbox(1.8, 0.9, 0.35, -0.8, HALL_FLOOR_H + 0.45, 1.0, hDoor);
hallLabel('隔离区', -0.8, HALL_FLOOR_H + 1.35, 0, '#e8c060');
const emergencyLight = new THREE.SpotLight(0xa83a2a, 0, 10, 1.2, 0.9, 1.0);
emergencyLight.position.set(0, HALL_FLOOR_H + 2.4, 0);
emergencyLight.target.position.set(0, HALL_FLOOR_H, 0);
hallScene.add(emergencyLight, emergencyLight.target);
const questMarker = new THREE.Mesh(new THREE.OctahedronGeometry(0.18), new THREE.MeshBasicMaterial({ color:0xffd050 }));
questMarker.visible = false;
questMarker.scale.set(0.5, 0.5, 0.5);
hallScene.add(questMarker);
const hallFocus = new THREE.Mesh(new THREE.RingGeometry(0.3, 0.38, 20), new THREE.MeshBasicMaterial({ color:0xffd050, side:THREE.DoubleSide, transparent:true, opacity:0.8 }));
hallFocus.rotation.x = -Math.PI / 2;
hallFocus.visible = false;
hallScene.add(hallFocus);
// 201 keycard supply cache on 2F
const room201Reader = new THREE.MeshStandardMaterial({ color:0xa84a3a, emissive:0x5a1a14, emissiveIntensity:0.6 });
hbox(0.18, 0.32, 0.08, -7.5, HALL_FLOOR_H + 1.25, -1.05, room201Reader);
const room201Door = hbox(0.9, 1.7, 0.12, -7.5, HALL_FLOOR_H + 0.85, -1.12, hDoor);
hbox(0.5, 0.06, 0.06, -7.5, HALL_FLOOR_H + 1.55, -1.0, hLamp);

// 2F barricade collision (center gap is the bypass)
const hallBlocks2F = [
  { x0:-1.7, x1:0.1, z0:-1.18, z1:-0.82 },
  { x0:-1.7, x1:0.1, z0:0.82, z1:1.18 },
];
function hallBlocked(x, z) {
  if (hallFloor !== 2) return false;
  for (const b of hallBlocks2F) if (x > b.x0 && x < b.x1 && z > b.z0 && z < b.z1) return true;
  return false;
}

// first-person pipe
hallScene.add(hallCamera);
const hallWeapon = new THREE.Group();
const pipe = new THREE.Mesh(new THREE.CylinderGeometry(0.035, 0.045, 0.8, 6), fmat(0x6a5a48, 0.7));
pipe.rotation.z = Math.PI / 2; pipe.position.set(0.0, 0.0, -0.3); hallWeapon.add(pipe);
hallWeapon.position.set(0.46, -0.42, -0.82);
hallWeapon.rotation.set(0.2, -0.35, -0.45);
hallWeapon.scale.set(0.55, 0.55, 0.55);
hallWeapon.visible = false;
hallCamera.add(hallWeapon);
const hallFlash = new THREE.SpotLight(0xfff0d0, 9, 16, 0.75, 0.9, 1.1);
hallFlash.position.set(0, 0, 0); hallFlash.target.position.set(0, 0, -6);
hallCamera.add(hallFlash); hallCamera.add(hallFlash.target);
let weaponSwing = 0;
let dodgeCd = 0;
let hitShake = 0;
let hitmarkTimer = 0;
let stepTimer = 0;
let hallStepPhase = 0;
let fpStepPhase = 0;




// ---------------------------------------------------------------- pixel post
const RT_W = 640, RT_H = 360;
const rt = new THREE.WebGLRenderTarget(RT_W, RT_H, { minFilter: THREE.NearestFilter, magFilter: THREE.NearestFilter });
const palette = ["#f7f4ee","#e8e0d0","#d8c8b0","#b8a890","#9a9890","#7a776c","#4a4a40","#243234",
  "#2f6a8a","#4a9ac0","#8ac0d8","#c8e0e8","#3f6a32","#5c8f4c","#86b060","#b8d080",
  "#3a4a56","#2a3a44","#a84a3a","#c86a4a","#e8a0b0","#f0ece0","#c8a050","#e8802a",
  "#d8a878","#2a2018","#3a5a8a","#7a4a30","#4a2e20","#e8d8b0","#b85a4a","#8fb6c8",
  "#c0b8a8","#8a8478","#5e5e54","#3a3a34","#1a2024","#2a4a22","#6a8a40","#9ab070",
  "#1a4a6a","#6aaac8","#2a3a4a","#8a6a4a","#5a3a2a","#f0d8a0","#ffb060","#d86a5a",
  "#a83a2a","#e8d0b8","#b8b0a0","#7a9a80","#4a6a5a","#2a3a30","#0c1611","#c8d8c0",
  "#d8e8d0","#f0e8d8","#9a8a70","#6a5a48","#3a3028","#1a1410","#e8c060","#c8a050"];
const palData = new Uint8Array(palette.length * 4);
palette.forEach((h, i) => { const v = parseInt(h.slice(1), 16); palData[i*4]=(v>>16)&255; palData[i*4+1]=(v>>8)&255; palData[i*4+2]=v&255; palData[i*4+3]=255; });
const palTex = new THREE.DataTexture(palData, palette.length, 1, THREE.RGBAFormat);
palTex.magFilter = THREE.NearestFilter; palTex.minFilter = THREE.NearestFilter; palTex.needsUpdate = true;
const bayerVals = [0,8,2,10,12,4,14,6,3,11,1,9,15,7,13,5];
const bayerData = new Uint8Array(16*4);
bayerVals.forEach((v,i)=>{ bayerData[i*4]=v*17; bayerData[i*4+1]=v*17; bayerData[i*4+2]=v*17; bayerData[i*4+3]=255; });
const bayerTex = new THREE.DataTexture(bayerData, 4, 4, THREE.RGBAFormat);
bayerTex.magFilter = THREE.NearestFilter; bayerTex.minFilter = THREE.NearestFilter; bayerTex.needsUpdate = true;

const postScene = new THREE.Scene();
const postCam = new THREE.OrthographicCamera(-1,1,1,-1,0,1);
const postMat = new THREE.ShaderMaterial({
  uniforms: { tDiffuse:{value:rt.texture}, uPalette:{value:palTex}, uBayer:{value:bayerTex}, uNight:{value:0} },
  vertexShader: `varying vec2 vUv; void main(){ vUv=uv; gl_Position=vec4(position.xy,0.0,1.0); }`,
  fragmentShader: `
    precision highp float;
    uniform sampler2D tDiffuse, uPalette, uBayer;
    uniform float uNight;
    varying vec2 vUv;
    void main(){
      vec3 c = texture2D(tDiffuse, vUv).rgb;
      c = pow(c, vec3(1.0 / 2.2));
      c = mix(c, c * vec3(0.52,0.62,0.86), uNight);
      c += vec3(0.02,0.03,0.05) * uNight;
      float b = texture2D(uBayer, (mod(gl_FragCoord.xy,4.0)+0.5)/4.0).r;
      c += (b-0.5)*0.0;
      float best=1e9; vec3 bc=c;
      for(int i=0;i<64;i++){
        vec3 p=texture2D(uPalette, vec2((float(i)+0.5)/64.0,0.5)).rgb;
        float d=dot(c-p,c-p);
        if(d<best){ best=d; bc=p; }
      }
      gl_FragColor=vec4(bc,1.0);
    }`
});
postScene.add(new THREE.Mesh(new THREE.PlaneGeometry(2,2), postMat));

// ---------------------------------------------------------------- game state
const POI_DEFS = [
  { id:'dorm',   name:'宿舍',   x:0,   z:16.2,  color:0x7aa05a, kind:'interior' },
  { id:'canteen',name:'食堂',   x:18,  z:-17.2, color:0xe8802a, kind:'food', usedKey:'canteen' },
  { id:'health', name:'卫生所', x:33,  z:-17.8, color:0xe8a0b0, kind:'meds', usedKey:'health' },
  { id:'library',name:'图书馆', x:-18, z:-17.0, color:0x4a9ac0, kind:'radio', usedKey:'library' },
  { id:'pond',   name:'水塘',   x:20,  z:-8.2,  color:0x4a9ac0, kind:'water', usedKey:'pond' },
  { id:'plaza',  name:'中心广场',x:0,  z:-3.0,  color:0xc8a050, kind:'rest' },
  { id:'gate',   name:'南门',   x:-36, z:9.0,   color:0xa84a3a, kind:'escape' },
];
const SLOT_LABELS = ['08:00','14:00','20:00','02:00','08:00','14:00','20:00','02:00'];
const SLOT_NAMES = ['早上','下午','晚上','凌晨','早上','下午','晚上','凌晨'];
const NORMAL_SCHEDULE = [
  { where:'宿舍', plan:'周五早上。期末周最后一个周末，下午还有最后一堂公开课。' },
  { where:'教学楼', plan:'下午 14:00，最后一堂公开课。' },
  { where:'食堂', plan:'晚饭。校园网开始不稳。' },
  { where:'宿舍', plan:'凌晨的救护车没有鸣笛。' },
  { where:'食堂', plan:'周六早上，食堂里的人比平时多。' },
  { where:'图书馆', plan:'去图书馆查车站方向的消息。' },
  { where:'宿舍', plan:'晚上，校园网断断续续。' },
  { where:'南门', plan:'周日凌晨，去南门确认车站方向。' },
];
let state = null;
let gameStarted = false;
let player = null, ring = null, blob = null;
let poiMeshes = [];

function newState() {
  return { phase:'normal', day:1, minute:8*60, reputation:0, fame:0, relations:{ girlfriend:false, bestfriend:false }, statLog:[], upgrades:{ door:false, windows:false, stash:false }, bag:null, equipment:{ backpack:null }, keyItems:[], story:{ phone:false, video:false, countdown:false, phoneTaken:false, message:false, wechat:false, classAttended:false, classDone:false, portPass:false, portLeaked:false }, pressure:0, slot:0, hp:100, alert:0, water:0, food:0, meds:0, radio:false, over:false, won:false,
           stamina:100, money:30, shop:{ water:2, food:2, meds:1, battery:2 }, unread:1, flags:{},
           used:{ canteen:0, health:0, library:0, pond:0 } };
}
function save() { try { localStorage.setItem('d48_campus', JSON.stringify(state)); } catch(e) {} }
function load() { try { const s = localStorage.getItem('d48_campus'); return s ? JSON.parse(s) : null; } catch(e) { return null; } }
function fmtClock(m) { m = ((Math.floor(m) % 1440) + 1440) % 1440; return String(Math.floor(m / 60)).padStart(2, '0') + ':' + String(m % 60).padStart(2, '0'); }
function periodOf(m) { const h = Math.floor(((m % 1440) + 1440) % 1440 / 60); if (h < 6) return '凌晨'; if (h < 8) return '清晨'; if (h < 12) return '早上'; if (h < 18) return '下午'; if (h < 23) return '晚上'; return '深夜'; }
function dayOf() { return state ? state.day : 1; }
function clockOf() { return state ? fmtClock(state.minute) : '08:00'; }
function updateClockUI() {
  if (!state) return;
  if ($('day')) $('day').textContent = 'DAY ' + state.day;
  if ($('clock')) $('clock').textContent = clockOf();
  if ($('period')) $('period').textContent = periodOf(state.minute);
  if ($('clockHand')) $('clockHand').style.transform = 'translateX(-50%) rotate(' + Math.floor((((state.minute % 1440) + 1440) % 1440) / 1440 * 360) + 'deg)';
  if ($('repfame')) $('repfame').textContent = '口碑 ' + (state.reputation ?? 0) + ' · 名气 ' + (state.fame ?? 0);
}

// ---------------------------------------------------------------- player
function makePlayer() {
  const g = new THREE.Group();
  const jacket = new THREE.MeshStandardMaterial({ color:0xe8802a, roughness:0.8 });
  const pants = new THREE.MeshStandardMaterial({ color:0x2b3644, roughness:0.9 });
  const skin = new THREE.MeshStandardMaterial({ color:0xd8a878, roughness:0.75 });
  const hair = new THREE.MeshStandardMaterial({ color:0x2a2018, roughness:0.9 });
  const dark = new THREE.MeshStandardMaterial({ color:0x14181a, roughness:0.8 });
  const box = (w,h,d,m,x,y,z) => { const o=new THREE.Mesh(new THREE.BoxGeometry(w,h,d),m); o.position.set(x,y,z); o.castShadow=true; o.receiveShadow=true; return o; };
  const legL = new THREE.Group(); legL.position.set(-0.12,0.46,0); legL.add(box(0.18,0.46,0.2,pants,0,-0.23,0));
  const legR = new THREE.Group(); legR.position.set(0.12,0.46,0); legR.add(box(0.18,0.46,0.2,pants,0,-0.23,0));
  const armL = new THREE.Group(); armL.position.set(-0.32,0.82,0); armL.add(box(0.12,0.4,0.13,jacket,0,-0.18,0));
  const armR = new THREE.Group(); armR.position.set(0.32,0.82,0); armR.add(box(0.12,0.4,0.13,jacket,0,-0.18,0));
  g.add(legL, legR, armL, armR);
  g.add(box(0.5,0.5,0.3,jacket,0,0.78,0));
  g.add(box(0.22,0.34,0.16,dark,0,0.72,-0.2));
  const head = new THREE.Mesh(new THREE.SphereGeometry(0.24,16,12), skin); head.position.set(0,1.16,0); head.castShadow=true; g.add(head);
  const hairMesh = new THREE.Mesh(new THREE.SphereGeometry(0.245,16,10), hair); hairMesh.position.set(0,1.24,-0.02); hairMesh.scale.set(1,0.55,1); g.add(hairMesh);
  g.add(box(0.045,0.05,0.03,dark,-0.08,1.16,0.22));
  g.add(box(0.045,0.05,0.03,dark,0.08,1.16,0.22));
  g.userData = { legL, legR, armL, armR };
  return g;
}
function makeLabel(text, color) {
  const c = document.createElement('canvas'); c.width=256; c.height=64;
  const g = c.getContext('2d');
  g.font = 'bold 30px "Microsoft YaHei", "SimHei", sans-serif';
  g.textAlign='center'; g.textBaseline='middle';
  g.fillStyle='rgba(247,244,238,0.85)'; g.fillRect(24,10,208,44);
  g.strokeStyle='rgba(36,50,52,0.8)'; g.strokeRect(24,10,208,44);
  g.fillStyle=color; g.fillText(text,128,33);
  const tex = new THREE.CanvasTexture(c);
  const sp = new THREE.Sprite(new THREE.SpriteMaterial({ map:tex, transparent:true, depthWrite:false }));
  sp.scale.set(4.6,1.15,1);
  return sp;
}

// ---------------------------------------------------------------- input
const keys = new Set();
window.addEventListener('keydown', (e) => {
  if (bagOpen) {
    if (e.code === 'Escape' || e.code === 'KeyB') toggleBag(false);
    e.preventDefault(); return;
  }
  if (e.code === 'KeyB' && gameStarted) {
    if (!phoneOpen && !computerOpen && !dialogueOpen && !stationOpen && !unlockActive) { e.preventDefault(); toggleBag(); return; }
  }
  if (computerOpen) { if (e.code === 'Escape' || e.code === 'KeyE') closeComputer(); e.preventDefault(); return; }
  if (dialogueOpen) {
    if (e.code === 'Escape' || e.code === 'KeyE') closeDialogue();
    e.preventDefault(); return;
  }
  if (mode === 'hall' && inCab && gameStarted) {
    const cm = e.code.match(/^(?:Digit|Numpad)([1-4])$/);
    if (cm) { e.preventDefault(); cabSelect(Number(cm[1])); return; }
  }
  if (mode === 'elevator' && gameStarted) {
    const mm = e.code.match(/^(?:Digit|Numpad)([1-4])$/);
    if (mm) { e.preventDefault(); elevatorSelect(Number(mm[1])); return; }
  }
  if (e.code === 'Space' && mode === 'hall' && gameStarted) { e.preventDefault(); playerDodge(); return; }
  if (e.code === 'KeyH' && gameStarted) { e.preventDefault(); useMed(); return; }
  if (e.code === 'KeyM' && gameStarted) { e.preventDefault(); toggleMute(); return; }
  if (stationOpen) {
    if (e.code === 'Escape') closeStation();
    e.preventDefault(); return;
  }
  if (unlockActive) {
    if (e.code === 'Escape') { hideUnlock(); return; }
    if (/^(?:Digit|Numpad)[0-9]$/.test(e.code)) { e.preventDefault(); pressUnlock(e.code.slice(-1)); return; }
    if (e.code === 'Backspace') { e.preventDefault(); pressUnlock('del'); return; }
    if (e.code === 'Enter') { e.preventDefault(); pressUnlock('ok'); return; }
    return;
  }
  if (e.code === 'KeyP' && gameStarted) { e.preventDefault(); togglePhone(); return; }
  if (phoneOpen) { if (e.code === 'Escape') closePhone(); e.preventDefault(); return; }
  keys.add(e.code);
  if (e.code === 'KeyE') interact();
  if (e.code === 'KeyF' && (mode === 'fp' || mode === 'hall')) { fpPlayer.flash = !fpPlayer.flash; }
  if (['Space','ArrowUp','ArrowDown','ArrowLeft','ArrowRight'].includes(e.code)) e.preventDefault();
});
window.addEventListener('keyup', (e) => keys.delete(e.code));
window.addEventListener('blur', () => keys.clear());
function lockPointer() {
  try {
    const p = canvas.requestPointerLock && canvas.requestPointerLock();
    if (p && p.catch) p.catch(() => {});
  } catch (e) {}
}
canvas.addEventListener('click', () => {
  if (gameStarted) ensureAudio();
  if (mode === 'hall' && inCab && document.pointerLockElement === canvas) {
    const ray = new THREE.Raycaster();
    ray.setFromCamera(new THREE.Vector2(0, 0), hallCamera);
    const current = hallCabButtons.filter(b => Math.abs(b.position.y - (hallFloor - 1) * HALL_FLOOR_H - 1.62) < 0.5);
    const hits = ray.intersectObjects(current, false);
    if (hits.length) { cabSelect(hits[0].object.userData.floor); return; }
  }
  if (mode === 'elevator' && document.pointerLockElement === canvas) {
    const ray = new THREE.Raycaster();
    ray.setFromCamera(new THREE.Vector2(0, 0), elevatorCamera);
    const hits = ray.intersectObjects(elevatorButtons, false);
    if (hits.length) { elevatorSelect(hits[0].object.userData.floor); return; }
  }
  if ((mode === 'fp' || mode === 'hall' || mode === 'elevator') && gameStarted) lockPointer();
});
canvas.addEventListener('mousedown', (e) => {
  if (e.button === 0 && mode === 'hall' && hallFloor === 2 && document.pointerLockElement === canvas) playerAttack();
});
document.addEventListener('mousemove', (e) => {
  if (document.pointerLockElement !== canvas) return;
  if (mode === 'fp') {
    fpPlayer.yaw -= e.movementX * 0.0022;
    fpPlayer.pitch = Math.max(-1.05, Math.min(1.05, fpPlayer.pitch - e.movementY * 0.0018));
  } else if (mode === 'hall') {
    hallPlayer.yaw -= e.movementX * 0.0022;
    hallPlayer.pitch = Math.max(-1.05, Math.min(1.05, hallPlayer.pitch - e.movementY * 0.0018));
  } else if (mode === 'elevator') {
    elevatorPlayer.yaw -= e.movementX * 0.0022;
    elevatorPlayer.pitch = Math.max(-1.05, Math.min(1.05, elevatorPlayer.pitch - e.movementY * 0.0018));
  }
});

// ---------------------------------------------------------------- world collision
const BLOCKS = [
  { x0:-32, x1:-12, z0:16.5, z1:22.5 }, { x0:-10, x1:10, z0:16.5, z1:22.5 }, { x0:12, x1:32, z0:16.5, z1:22.5 },
  { x0:-27, x1:-9, z0:-26.5, z1:-17.5 },
  { x0:10, x1:26, z0:-26.0, z1:-18.0 },
  { x0:-36, x1:-30, z0:-24.5, z1:-19.5 }, { x0:30, x1:36, z0:-24.5, z1:-19.5 },
];
const POND = { x:20, z:-12, r:4.2 };
const BOUND = { x0:-36, x1:36, z0:-26, z1:26 };
function insideBlock(x,z) {
  for (const b of BLOCKS) if (x>b.x0-0.5 && x<b.x1+0.5 && z>b.z0-0.5 && z<b.z1+0.5) return true;
  const dx=x-POND.x, dz=z-POND.z;
  if (dx*dx+dz*dz < (POND.r+0.4)*(POND.r+0.4)) return true;
  return false;
}

// ---------------------------------------------------------------- hud
const $ = (id) => document.getElementById(id);
function log(msg) {
  const d = document.createElement('div'); d.textContent = msg;
  $('log').appendChild(d);
  while ($('log').children.length > 4) $('log').removeChild($('log').firstChild);
}
function flash() { $('flash').style.opacity='0.55'; setTimeout(()=>$('flash').style.opacity='0',160); }
let toastTimer = 0;
function showToast(text) {
  const el = $('toast');
  if (!el) return;
  el.textContent = text;
  el.classList.add('on');
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => el.classList.remove('on'), 1800);
}
function updateQuestUI() {
  const q = $('questInfo');
  if (!q) return;
  if (mode === 'hall' && hallFloor === 2 && state && !state.over) {
    const f = state.flags || {};
    let text = '和小林说话，拿到药和 201 钥匙卡';
    if (f.talkedLin && !f.room201Opened) text = '用钥匙卡打开 201 补给柜';
    if (f.talkedLin && f.room201Opened && !f.talkedZhe) text = '再和阿哲说话';
    if (f.q2fCleared) text = '2F 已清空，回电梯离开';
    else if (f.talkedLin && f.room201Opened && f.talkedZhe) text = '回电梯，活着离开 2F';
    q.style.display = 'block';
    q.textContent = '目标 · ' + text;
    if (questMarker) {
      questMarker.visible = true;
      let tx = -4.5, tz = 0.5;
      if (f.talkedLin && !f.room201Opened) { tx = -7.5; tz = -1.0; }
      else if (f.talkedLin && f.room201Opened && !f.talkedZhe) { tx = -2.5; tz = -0.4; }
      else if (f.talkedLin && f.room201Opened && f.talkedZhe) { tx = 8.5; tz = 0; }
      else { const lin = hallActors.find(a => a.userData.name === '小林'); if (lin) { tx = lin.position.x; tz = lin.position.z; } }
      questMarker.position.set(tx, HALL_FLOOR_H + 2.35, tz);
    }
  } else {
    q.style.display = 'none';
    if (questMarker) questMarker.visible = false;
  }
}
function isFirstPersonHUD() {
  return !!(gameStarted && state && !state.over && (mode === 'fp' || mode === 'hall' || mode === 'elevator'));
}
const VITAL_FRAME_IMG = new Image();
VITAL_FRAME_IMG.src = 'assets/ui/hud_vital_frame_slim.png';
const PIXEL_FONT = {
  '0':['01110','10001','10011','10101','11001','10001','01110'],
  '1':['00100','01100','00100','00100','00100','00100','01110'],
  '2':['01110','10001','00001','00010','00100','01000','11111'],
  '3':['11110','00001','00001','01110','00001','00001','11110'],
  '4':['00010','00110','01010','10010','11111','00010','00010'],
  '5':['11111','10000','11110','00001','00001','10001','01110'],
  '6':['00110','01000','10000','11110','10001','10001','01110'],
  '7':['11111','00001','00010','00100','01000','01000','01000'],
  '8':['01110','10001','10001','01110','10001','10001','01110'],
  '9':['01110','10001','10001','01111','00001','00010','01100'],
  'A':['01110','10001','10001','11111','10001','10001','10001'],
  'E':['11111','10000','10000','11110','10000','10000','11111'],
  'H':['10001','10001','10001','11111','10001','10001','10001'],
  'N':['10001','11001','10101','10011','10001','10001','10001'],
  'P':['11110','10001','10001','11110','10000','10000','10000'],
  'S':['01111','10000','10000','01110','00001','00001','11110'],
  'T':['11111','00100','00100','00100','00100','00100','00100'],
  'W':['10001','10001','10001','10101','10101','11011','10001'],
  ' ':['00000','00000','00000','00000','00000','00000','00000'],
};
function drawPixelText(ctx, text, x, y, scale, color, align = 'left') {
  const chars = String(text).split('');
  const cw = 5 * scale, gap = scale;
  const total = chars.length * cw + (chars.length - 1) * gap;
  let sx = x;
  if (align === 'center') sx = x - total / 2;
  else if (align === 'right') sx = x - total;
  ctx.save();
  ctx.fillStyle = color;
  for (const ch of chars) {
    const g = PIXEL_FONT[ch] || PIXEL_FONT[' '];
    for (let r = 0; r < 7; r++) for (let c = 0; c < 5; c++) {
      if (g[r][c] === '1') ctx.fillRect(Math.round(sx + c * scale), Math.round(y + r * scale), scale, scale);
    }
    sx += cw + gap;
  }
  ctx.restore();
}
function drawVitals() {
  const cv = $('vitals'); if (!cv) return;
  const ctx = cv.getContext('2d'); if (!ctx) return;
  const W = cv.width, H = cv.height;
  ctx.clearRect(0, 0, W, H);
  const hp = Math.max(0, Math.min(100, state.hp));
  const sta = Math.max(0, Math.min(100, state.stamina ?? 100));
  const bars = [
    { y: 46, p: hp / 100, c1: '#e26a35', c2: '#7f1b11' },
    { y: 78, p: sta / 100, c1: '#e7c95a', c2: '#7e6522' }
  ];
  // empty troughs
  for (const b of bars) {
    ctx.fillStyle = '#080906';
    ctx.fillRect(46, b.y, 868, 22);
    ctx.fillStyle = 'rgba(0,0,0,.45)';
    ctx.fillRect(46, b.y, 868, 4);
  }
  // fills
  for (const b of bars) {
    const w = 868 * b.p;
    if (w <= 0) continue;
    const g = ctx.createLinearGradient(0, b.y, 0, b.y + 22);
    g.addColorStop(0, b.c1); g.addColorStop(.45, b.c1); g.addColorStop(1, b.c2);
    ctx.fillStyle = g;
    ctx.fillRect(46, b.y, w, 22);
    ctx.fillStyle = 'rgba(255,235,190,.28)';
    ctx.fillRect(46, b.y + 2, w, 3);
    ctx.fillStyle = 'rgba(0,0,0,.28)';
    ctx.fillRect(46, b.y + 17, w, 5);
  }
  // frame asset over fills
  if (VITAL_FRAME_IMG.complete && VITAL_FRAME_IMG.naturalWidth) ctx.drawImage(VITAL_FRAME_IMG, 0, 0, W, H);
  else { ctx.strokeStyle = '#8a6d42'; ctx.lineWidth = 4; ctx.strokeRect(4, 4, W - 8, H - 8); }
  // labels/numbers in pixel font
  drawPixelText(ctx, 'HP', 10, 48, 2, '#ead7ae');
  drawPixelText(ctx, 'STA', 5, 80, 2, '#ead7ae');
}
function drawCompass() {
  const cv = $('compass'); if (!cv) return;
  const ctx = cv.getContext('2d'); if (!ctx) return;
  const W = cv.width, H = cv.height;
  ctx.clearRect(0, 0, W, H);
  const yaw = mode === 'fp' ? fpPlayer.yaw : mode === 'hall' ? hallPlayer.yaw : mode === 'elevator' ? elevatorPlayer.yaw : 0;
  const heading = ((-yaw * 180 / Math.PI) % 360 + 360) % 360;
  const span = 68, cx = W / 2, usable = W / 2 - 74;
  // background strip is in assets/ui/compass_strip.png (CSS background)
  const card = ['N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW'];
  const start = Math.floor((heading - span) / 5) * 5;
  for (let a = start; a <= heading + span; a += 5) {
    const n = ((a % 360) + 360) % 360;
    const x = cx + ((a - heading) / span) * usable;
    const edge = Math.min(1, (usable - Math.abs(a - heading) / span * usable) / 46);
    if (edge <= 0) continue;
    ctx.globalAlpha = Math.max(0.25, edge);
    if (n % 15 === 0) {
      const isCard = n % 45 === 0;
      const label = isCard ? card[(n / 45) | 0] : String(Math.round(n)).padStart(3, '0');
      drawPixelText(ctx, label, x, isCard ? 20 : 23, isCard ? 5 : 4, isCard ? '#f2f0e5' : '#dedcd1', 'center');
      ctx.strokeStyle = 'rgba(225,224,210,.8)'; ctx.lineWidth = 2;
      ctx.beginPath(); ctx.moveTo(x, 58); ctx.lineTo(x, 80); ctx.stroke();
    } else {
      ctx.strokeStyle = 'rgba(190,196,194,.55)'; ctx.lineWidth = 1;
      ctx.beginPath(); ctx.moveTo(x, 65); ctx.lineTo(x, 79); ctx.stroke();
    }
  }
  ctx.globalAlpha = 1;
  // center pointer
  ctx.fillStyle = '#f2f0e4';
  ctx.beginPath(); ctx.moveTo(cx, H - 12); ctx.lineTo(cx - 10, H - 27); ctx.lineTo(cx + 10, H - 27); ctx.closePath(); ctx.fill();
  ctx.fillStyle = 'rgba(12,16,18,.7)';
  ctx.beginPath(); ctx.moveTo(cx, H - 18); ctx.lineTo(cx - 5, H - 26); ctx.lineTo(cx + 5, H - 26); ctx.closePath(); ctx.fill();
}
function updateFirstPersonHUD() {
  const fp = isFirstPersonHUD();
  const hud = $('hud'), mm = $('minimap');
  if (hud) hud.classList.toggle('fp-hidden', fp);
  if (mm) mm.classList.toggle('fp-hidden', fp);
  const comp = $('compass'), meta = $('fpMeta'), vit = $('vitals');
  if (comp) comp.classList.toggle('on', fp);
  if (meta) meta.classList.toggle('on', fp);
  if (vit) vit.classList.toggle('on', fp);
  if (!fp) return;
  if ($('fpDay')) $('fpDay').textContent = 'DAY ' + state.day;
  if ($('fpClock')) $('fpClock').textContent = clockOf();
  if ($('fpFloor')) $('fpFloor').textContent = $('floorInfo') ? $('floorInfo').textContent : '';
  if ($('fpObjective')) $('fpObjective').textContent = $('objective') ? $('objective').textContent : '';
  drawVitals();
  drawCompass();
}
function updateHUD() {
  ensureBag();
  updateClockUI();
  $('hp').textContent = Math.max(0, Math.round(state.hp));
  $('alert').textContent = Math.round(state.alert);
  $('hpbar').style.width = Math.max(0, state.hp) + '%';
  $('alertfill').style.width = Math.min(100, state.alert) + '%';
  if ($('stambar')) $('stambar').style.width = Math.max(0, Math.min(100, state.stamina ?? 100)) + '%';
  $('inv').innerHTML = `水 ${state.water} · 食物 ${state.food} · 药 ${state.meds} · 收音机 ${state.radio ? '✓' : '✗'}<br>背包 ${usedSlots()}/${bagCap()} · ¥${state.money ?? 0}`;
  $('phoneBadge').textContent = state.unread ? '●' : '';
  if (state.over) {
    $('objective').textContent = state.won ? '你离开了学校。' : '你留在了学校。';
  } else if (state.day === 15) {
    $('objective').textContent = 'DAY 15 · 20:00 船到南门。带上通行证去南门。';
  } else if (state.day === 1 && !(state.flags && state.flags.classDone)) {
    $('objective').textContent = '下午 14:00 有最后一堂公开课。';
  } else if (state.story.phoneTaken && !state.story.phone) {
    $('objective').textContent = state.story.wechat ? '去背包里查看锁屏，试试密码。' : '锁屏壁纸上的女生是谁？去 2F 问问小林。';
  } else {
    $('objective').textContent = '等 D15 的船。船期和消息在手机里。';
  }
  $('prompt').style.display = 'none';
  if (mode === 'fp' || mode === 'hall') {
    $('fpinfo').style.display = 'block';
    $('fpinfo').textContent = `手电 ${fpPlayer.flash ? '开' : '关'} · 电池 ${Math.round(fpPlayer.battery)}%`;
  } else {
    $('fpinfo').style.display = 'none';
  }
  if (mode === 'hall' && (hallFloor === 1 || hallFloor === 2)) {
    const zl = hallFloor === 1 ? hallZombies1F : hallZombies;
    $('fpinfo').textContent += ` · 感染者 ${zl.filter(z => !z.userData.dead).length}/${zl.length}`;
  }
  updateQuestUI();
}

function updatePOIStates() {
  if (!state) return;
  for (const p of POI_DEFS) {
    if (!p._ring) continue;
    let used = false;
    if (p.usedKey) {
      const need = p.id === 'pond' ? 2 : 1;
      used = (state.used[p.usedKey] || 0) >= need;
    }
    if (p.id === 'library' && state.radio) used = true;
    p._ring.material.opacity = used ? 0.18 : 0.85;
  }
}
// ---------------------------------------------------------------- audio (synthesized)
let audioCtx = null, masterGain = null, muted = false;
function initAudio() {
  if (audioCtx) return;
  try {
    audioCtx = new (window.AudioContext || window.webkitAudioContext)();
    masterGain = audioCtx.createGain();
    masterGain.gain.value = 0.16;
    masterGain.connect(audioCtx.destination);
  } catch (e) { audioCtx = null; }
}
function ensureAudio() {
  initAudio();
  if (audioCtx && audioCtx.state === 'suspended') audioCtx.resume().catch(() => {});
}
function tone(freq, dur, type = 'sine', vol = 0.2, slide = 0) {
  if (!audioCtx || muted) return;
  const t = audioCtx.currentTime;
  const o = audioCtx.createOscillator();
  const g = audioCtx.createGain();
  o.type = type;
  o.frequency.setValueAtTime(freq, t);
  if (slide) o.frequency.exponentialRampToValueAtTime(Math.max(20, slide), t + dur);
  g.gain.setValueAtTime(vol, t);
  g.gain.exponentialRampToValueAtTime(0.001, t + dur);
  o.connect(g); g.connect(masterGain);
  o.start(t); o.stop(t + dur + 0.02);
}
function noiseBurst(dur = 0.08, freq = 800, vol = 0.15) {
  if (!audioCtx || muted) return;
  const t = audioCtx.currentTime;
  const len = Math.max(1, Math.floor(audioCtx.sampleRate * dur));
  const buf = audioCtx.createBuffer(1, len, audioCtx.sampleRate);
  const ch = buf.getChannelData(0);
  for (let i = 0; i < len; i++) ch[i] = (Math.random() * 2 - 1) * (1 - i / len);
  const src = audioCtx.createBufferSource();
  src.buffer = buf;
  const f = audioCtx.createBiquadFilter();
  f.type = 'lowpass'; f.frequency.value = freq;
  const g = audioCtx.createGain();
  g.gain.value = vol;
  src.connect(f); f.connect(g); g.connect(masterGain);
  src.start(t);
}
function sfx(name) {
  if (!audioCtx || muted) return;
  if (name === 'step') noiseBurst(0.055, 900, 0.10);
  else if (name === 'swing') noiseBurst(0.10, 1400, 0.08);
  else if (name === 'hit') { tone(120, 0.08, 'square', 0.22, 60); noiseBurst(0.06, 1500, 0.16); }
  else if (name === 'hurt') { tone(80, 0.22, 'sawtooth', 0.22, 40); noiseBurst(0.08, 400, 0.12); }
  else if (name === 'growl') { tone(65, 0.55, 'sawtooth', 0.10, 45); noiseBurst(0.35, 220, 0.07); }
  else if (name === 'ding') { tone(880, 0.16, 'sine', 0.18); setTimeout(() => tone(660, 0.18, 'sine', 0.16), 130); }
  else if (name === 'phone') { tone(1200, 0.08, 'sine', 0.12); setTimeout(() => tone(1600, 0.08, 'sine', 0.10), 90); }
  else if (name === 'creak') { tone(85, 0.55, 'sawtooth', 0.07, 50); noiseBurst(0.4, 280, 0.07); setTimeout(() => tone(70, 0.4, 'sawtooth', 0.05, 40), 220); }
  else if (name === 'alarm') { tone(620, 0.5, 'square', 0.08, 420); setTimeout(() => tone(620, 0.5, 'square', 0.08, 420), 600); setTimeout(() => tone(620, 0.5, 'square', 0.08, 420), 1200); }
}
function toggleMute() {
  muted = !muted;
  if (masterGain) masterGain.gain.value = muted ? 0 : 0.16;
  log(muted ? '已静音。' : '声音已开。');
}

// ---------------------------------------------------------------- phone
const NORMAL_THREADS = {
  zhe: {
    name:'阿哲（室友）',
    msgs:[
      { me:false, text:'期末周最后一门，你复习完了吗？' },
      { me:false, text:'听说车站今晚加开一班车，但站前广场已经堵了。' },
    ],
    choices:[
      { text:'我晚点去车站看看', reply:'别一个人去，车站那边人很多。', fn:()=>{ state.flags.stationHint = true; } },
      { text:'先复习，明天再说', reply:'行。导员说尽量白天走。', fn:()=>{ state.flags.study = true; } },
    ],
  },
  counselor: {
    name:'辅导员',
    msgs:[
      { me:false, text:'寒假离校通知：车站方向拥堵，尽量白天出行。' },
      { me:false, text:'期末考试安排不变，最后一场在周日。' },
    ],
    choices:[
      { text:'老师，车站还开吗？', reply:'目前只出不进。具体等通知。', fn:()=>{ state.flags.gateHint = true; } },
    ],
  },
  wall: {
    name:'校园墙',
    msgs:[
      { me:false, text:'#期末 图书馆通宵座位还有吗？' },
      { me:false, text:'#车站 站前广场有人拍到救护车，不知道真假。' },
    ],
    choices:[],
  },
};
const PHONE_ITEMS = [
  { id:'water', name:'矿泉水', price:3, desc:'水 +1' },
  { id:'food', name:'面包', price:5, desc:'食物 +1' },
  { id:'meds', name:'创可贴', price:8, desc:'药 +1' },
  { id:'battery', name:'手电电池', price:6, desc:'使用后手电电量回满' },
  { id:'pack_small', name:'旧书包', price:18, desc:'装备后背包 +4 格' },
  { id:'pack_large', name:'大背包', price:65, desc:'装备后背包 +8 格' },
];
const MISSING = { name:'王雨桐', wechat:'wwwwyt070913', birthday:'2007.09.13', password:'3190' };
const PHONE_MSG = '视频你也看了吧，快点删掉。现在别去高铁和机场，很不安全。走港口路线，出示我发你的图片就能安全通过。';
const BAG_BASE = 4;
const ITEM_DEFS = {
  water: { name:'矿泉水', max:3, use:true, desc:'干净的水。使用恢复 25 体力。' },
  food: { name:'面包', max:3, use:true, desc:'能填肚子。使用恢复 10 HP。' },
  meds: { name:'药', max:3, use:true, desc:'使用恢复 30 HP。' },
  radio: { name:'旧收音机', max:1, desc:'能收到应急广播，离开校园时必须带。' },
  battery: { name:'手电电池', max:1, use:true, desc:'使用后手电电量回满。' },
  pack_small: { name:'旧书包', max:1, equip:true, bonus:4, desc:'装备后背包 +4 格。' },
  pack_large: { name:'大背包', max:1, equip:true, bonus:8, desc:'装备后背包 +8 格。' },
};
function bagCap() {
  const eq = state && state.equipment && state.equipment.backpack;
  return BAG_BASE + (eq && ITEM_DEFS[eq] ? ITEM_DEFS[eq].bonus : 0);
}
function directCount(id) {
  if (!state || !Array.isArray(state.bag)) return 0;
  return state.bag.reduce((n, s) => n + (s && s.id === id ? s.count : 0), 0);
}
function usedSlots() {
  if (!state || !Array.isArray(state.bag)) return 0;
  return state.bag.filter(Boolean).length;
}
function ensureKeyItems() {
  if (!state) return;
  if (!Array.isArray(state.keyItems)) state.keyItems = [];
  if (state.story && state.story.phone && !state.keyItems.includes('phone')) state.keyItems.push('phone');
}
function hasKeyItem(id) {
  ensureKeyItems();
  return state.keyItems.includes(id);
}
function phoneCanSolve() {
  return !!(state && state.story && state.story.wechat && state.story.classAttended);
}
function openWechatProfile() {
  const w = $('wechat'); if (!w) return;
  if (!state || !state.story || !state.story.wechat) { log('你还没有她的微信。'); return; }
  w.classList.add('on');
}
function phoneNotifyText() {
  if (state && state.story && state.story.phone) return PHONE_MSG + '\n船期：DAY 15 · 20:00，南门接驳。';
  return '未知号码发来 1 条消息和 1 张图片。';
}
function showPhoneNotify() {
  const n = $('notify'); if (n) n.classList.add('on');
  const un = $('unlockNotify'); if (un) un.style.display = 'block';
  const line = phoneNotifyText();
  if ($('notifyBody')) $('notifyBody').textContent = line;
  const ut = $('unlockNotifyText'); if (ut) ut.textContent = line;
}
function viewMessageImage() {
  if (!state || !state.story || !state.story.message) return;
  if (state.story.phone) {
    state.story.portPass = true; save();
    $('imgView').classList.add('on');
  } else {
    $('imgLock').classList.add('on');
  }
}
function syncLegacyFromBag() {
  if (!state || !Array.isArray(state.bag)) return;
  state.water = directCount('water');
  state.food = directCount('food');
  state.meds = directCount('meds');
  state.radio = directCount('radio') > 0;
}
function fitBagToCap() {
  const cap = bagCap();
  if (state.bag.length > cap && state.bag.slice(cap).some(Boolean)) return false;
  while (state.bag.length < cap) state.bag.push(null);
  if (state.bag.length > cap) state.bag.length = cap;
  return true;
}
function ensureBag() {
  if (!state) return;
  ensureKeyItems();
  if (!state.equipment) state.equipment = { backpack:null };
  if (!Array.isArray(state.bag)) {
    state.bag = Array(BAG_BASE).fill(null);
    const legacy = [['water', state.water || 0], ['food', state.food || 0], ['meds', state.meds || 0], ['radio', state.radio ? 1 : 0]];
    for (const [id, n] of legacy) {
      if (n <= 0 || !ITEM_DEFS[id]) continue;
      const def = ITEM_DEFS[id];
      let left = Math.min(n, def.max);
      for (let i = 0; i < state.bag.length && left > 0; i++) {
        if (!state.bag[i]) { state.bag[i] = { id, count:left }; left = 0; }
      }
      if (left > 0) { for (let i = 0; i < state.bag.length && left > 0; i++) { if (state.bag[i] && state.bag[i].id === id) { const add = Math.min(left, def.max - state.bag[i].count); state.bag[i].count += add; left -= add; } } }
    }
  }
  fitBagToCap();
  syncLegacyFromBag();
}
function addItem(id, n = 1) {
  ensureBag();
  const def = ITEM_DEFS[id];
  if (!def) return false;
  const max = def.max || 1;
  let free = 0;
  for (const s of state.bag) { if (!s) free += max; else if (s.id === id) free += Math.max(0, max - s.count); }
  if (free < n) return false;
  let left = n;
  for (const s of state.bag) {
    if (!s || s.id !== id || left <= 0) continue;
    const add = Math.min(left, max - s.count); s.count += add; left -= add;
  }
  for (let i = 0; i < state.bag.length && left > 0; i++) {
    if (!state.bag[i]) { const add = Math.min(left, max); state.bag[i] = { id, count:add }; left -= add; }
  }
  syncLegacyFromBag();
  return true;
}
function removeItem(id, n = 1) {
  ensureBag();
  let left = n;
  for (let i = 0; i < state.bag.length && left > 0; i++) {
    const s = state.bag[i];
    if (!s || s.id !== id) continue;
    const take = Math.min(left, s.count); s.count -= take; left -= take;
    if (s.count <= 0) state.bag[i] = null;
  }
  syncLegacyFromBag();
  return left === 0;
}
function grantItem(id, n = 1) {
  if (id === 'radio' && directCount('radio') > 0) return true;
  if (addItem(id, n)) return true;
  log('背包满了，装不下 ' + (ITEM_DEFS[id] ? ITEM_DEFS[id].name : id) + '。');
  return false;
}
function equipBackpack(id) {
  ensureBag();
  const def = ITEM_DEFS[id];
  if (!def || !def.equip) return false;
  const old = state.equipment.backpack;
  if (old === id) return false;
  if (old && ITEM_DEFS[old].bonus > def.bonus) { log('先卸下当前的包，再换小的。'); return false; }
  const idx = state.bag.findIndex(s => s && s.id === id);
  if (idx < 0) { log('背包里没有 ' + def.name + '。'); return false; }
  if (state.bag[idx].count > 1) state.bag[idx].count -= 1; else state.bag[idx] = null;
  state.equipment.backpack = id;
  while (state.bag.length < bagCap()) state.bag.push(null);
  if (old && old !== id) {
    if (!addItem(old, 1)) {
      state.equipment.backpack = old;
      syncLegacyFromBag();
      log('换包失败：格子不够。');
      return false;
    }
  }
  syncLegacyFromBag(); save(); updateHUD();
  log('装备了 ' + def.name + '：背包 +' + def.bonus + ' 格。');
  if (bagOpen) renderBag();
  return true;
}
function unequipBackpack() {
  ensureBag();
  const old = state.equipment.backpack;
  if (!old) return false;
  state.equipment.backpack = null;
  if (!fitBagToCap()) {
    state.equipment.backpack = old;
    fitBagToCap();
    log('背包太满，先腾出格子再卸下。');
    return false;
  }
  if (!addItem(old, 1)) {
    state.equipment.backpack = old;
    fitBagToCap();
    log('格子不够，暂时不能卸下。');
    return false;
  }
  syncLegacyFromBag(); save(); updateHUD();
  log('卸下了 ' + ITEM_DEFS[old].name + '。');
  if (bagOpen) renderBag();
  return true;
}
function useItem(id) {
  ensureBag();
  const def = ITEM_DEFS[id];
  if (!def) return false;
  if (def.equip) return equipBackpack(id);
  if (id === 'radio') { log('收音机：48 小时后封校，校门是唯一出口。'); return false; }
  if (directCount(id) <= 0) return false;
  if (id === 'meds') {
    if (state.hp >= 100) { log('HP 已满。'); return false; }
    removeItem('meds', 1); state.hp = Math.min(100, state.hp + 30);
  } else if (id === 'food') {
    if (state.hp >= 100) { log('HP 已满。'); return false; }
    removeItem('food', 1); state.hp = Math.min(100, state.hp + 10);
  } else if (id === 'water') {
    if (state.stamina >= 100) { log('体力已满。'); return false; }
    removeItem('water', 1); state.stamina = Math.min(100, state.stamina + 25);
  } else if (id === 'battery') {
    removeItem('battery', 1); fpPlayer.battery = 100; fpPlayer.flash = true;
  }
  save(); updateHUD(); if (bagOpen) renderBag();
  log('使用了 ' + def.name + '。');
  return true;
}
function dropItem(id) {
  if (removeItem(id, 1)) { save(); updateHUD(); if (bagOpen) renderBag(); log('丢掉了 ' + ITEM_DEFS[id].name + '。'); }
}
const BAG_GLYPHS = { water:'水', food:'食', meds:'药', radio:'音', battery:'电', pack_small:'包', pack_large:'包' };
const BAG_ICONS = { water:'item_water', food:'item_food', meds:'item_meds', radio:'item_radio_hq', battery:'item_battery', pack_small:'item_pack', pack_large:'item_pack' };
function itemGlyph(id, name) { return BAG_GLYPHS[id] || (name ? name[0] : '?'); }
function itemIconImg(id, name) { const f = BAG_ICONS[id]; return f ? `<img class="bag-icon" src="assets/ui/${f}.png" alt="">` : `<i class="bag-glyph">${itemGlyph(id, name)}</i>`; }
function renderBag() {
  ensureBag();
  const g = $('bagGrid'), e = $('bagEquip'), d = $('bagDetail');
  if (!g || !e || !d) return;
  const cap = bagCap();
  $('bagCap').textContent = usedSlots() + ' / ' + cap + ' 格';
  if ($('bagCapFill')) $('bagCapFill').style.width = Math.min(100, Math.round(usedSlots() / Math.max(1, cap) * 100)) + '%';
  const eq = state.equipment.backpack;
  e.innerHTML = '背包装备：' + (eq ? '<b>' + ITEM_DEFS[eq].name + '</b>（+' + ITEM_DEFS[eq].bonus + ' 格）<button data-bact="unequip">卸下</button>' : '空（基础 4 格）');
  ensureKeyItems();
  const ke = $('bagKey');
  if (ke) {
    let kh = '';
    if (state.keyItems.includes('phone')) {
      const st = state.story || {};
      const label = st.phone ? '已解锁' : (phoneCanSolve() ? '锁屏中 · 似乎能试密码了' : '锁屏中');
      kh += '<b>捡到的手机</b>（' + label + '）' + (st.phone ? '' : '<button data-bact="viewPhone">查看锁屏</button>');
    }
    if (state.story && state.story.wechat) {
      if (kh) kh += ' ｜ ';
      kh += '<b>王雨桐的微信</b><button data-bact="viewWechat">查看资料</button>';
    }
    ke.innerHTML = '关键物品：' + (kh || '无');
  }
  let html = '';
  for (let i = 0; i < cap; i++) {
    const s = state.bag[i];
    html += s
      ? `<button class="bag-cell ${bagSel === i ? 'sel' : ''}" data-bact="select" data-idx="${i}">${itemIconImg(s.id, ITEM_DEFS[s.id].name)}<b>${ITEM_DEFS[s.id].name}</b><span>×${s.count}</span></button>`
      : `<div class="bag-cell empty"><b>空</b><span>—</span></div>`;
  }
  g.innerHTML = html;
  const s = bagSel != null ? state.bag[bagSel] : null;
  if (!s) { d.innerHTML = '点击一个物品查看详情。'; return; }
  const def = ITEM_DEFS[s.id];
  let acts = '';
  if (def.equip) acts += '<button data-bact="equip" data-id="' + s.id + '">装备</button>';
  else if (def.use) acts += '<button data-bact="use" data-id="' + s.id + '">使用</button>';
  acts += '<button data-bact="drop" data-id="' + s.id + '">丢弃</button>';
  d.innerHTML = '<b>' + def.name + '</b> ×' + s.count + '<br>' + def.desc + '<br>' + acts;
}
function toggleBag(open) {
  ensureBag();
  if (open === false || bagOpen) {
    bagOpen = false; bagSel = null;
    if ($('bag')) $('bag').classList.remove('on');
    return;
  }
  if (!gameStarted || !state || state.over) return;
  if (phoneOpen || computerOpen || dialogueOpen || stationOpen || bagOpen) return;
  bagOpen = true; bagSel = null;
  if ($('bag')) $('bag').classList.add('on');
  try { if (document.exitPointerLock) document.exitPointerLock(); } catch (e) {}
  renderBag();
}
function bagAct(act, id, idx) {
  if (act === 'select') { bagSel = idx; renderBag(); return; }
  if (act === 'equip') { equipBackpack(id); bagSel = null; renderBag(); return; }
  if (act === 'use') { useItem(id); return; }
  if (act === 'drop') { dropItem(id); bagSel = null; renderBag(); return; }
  if (act === 'unequip') { unequipBackpack(); renderBag(); }
  if (act === 'viewPhone') { toggleBag(false); openUnlock(); }
  if (act === 'viewWechat') { openWechatProfile(); }
}

const THREADS = {
  zhe: {
    name:'阿哲（室友）',
    msgs:[
      { me:false, text:'你看到群消息了吗？学校要封了。' },
      { me:false, text:'食堂后门还能进，别走大路。' },
    ],
    choices:[
      { text:'我马上过去', reply:'别，路上有动静。你先在宿舍待着。', fn:()=>{ state.alert = Math.min(100, state.alert + 3); } },
      { text:'锁好门，别出声', reply:'嗯。食堂后门可能还有吃的。', fn:()=>{ state.flags.canteenHint = true; } },
    ],
  },
  counselor: {
    name:'辅导员',
    msgs:[
      { me:false, text:'同学们不要恐慌，48 小时后统一封校。' },
      { me:false, text:'校门只出不进，带好证件和必需品。' },
    ],
    choices:[
      { text:'校门什么时候开？', reply:'明天。具体时间等通知，别走夜路。', fn:()=>{ state.flags.gateHint = true; } },
    ],
  },
  wall: {
    name:'校园墙',
    msgs:[
      { me:false, text:'#求助 图书馆二楼有一台旧收音机，还能收到广播。' },
      { me:false, text:'#提醒 食堂后门有人蹲着，别一个人去。' },
      { me:false, text:'#谣言 校门已经封了？求证实。' },
    ],
    choices:[],
  },
};

function ensurePhoneState() {
  if (!state) return;
  if (state.money === undefined) state.money = 30;
  if (!state.shop) state.shop = { water:2, food:2, meds:1, battery:2, pack_small:1, pack_large:1 };
  if (state.shop.pack_small === undefined) state.shop.pack_small = 1;
  if (state.shop.pack_large === undefined) state.shop.pack_large = 1;
  if (state.unread === undefined) state.unread = 1;
  if (state.stamina === undefined) state.stamina = 100;
  if (!state.flags) state.flags = {};
}
function openComputer() {
  if (!gameStarted || !state || state.over) return 'early:' + gameStarted + ',' + !!state + ',' + (state && state.over);
  computerOpen = true;
  try { if (document.exitPointerLock) document.exitPointerLock(); } catch (e) {}
  $('computer').style.display = 'flex';
  $('fptip').style.display = 'none';
  $('crosshair').style.display = 'none';
  $('prompt').style.display = 'none';
  renderComputer('home');
  return 'opened:' + $('computer').style.display + ',' + computerOpen;
}
function closeComputer() {
  computerOpen = false;
  $('computer').style.display = 'none';
  if (mode === 'fp') {
    $('fptip').style.display = 'block';
    $('crosshair').style.display = 'block';
  }
}
function csHeader(title) {
  return `<div class="cs-head"><button data-cact="home">←</button><b>${title}</b></div>`;
}
function renderComputer(app) {
  const bar = `<div class="cs-bar"><span>CAMPUS-NET · 校园网</span><span>DAY ${dayOf(state.slot)} ${clockOf(state.slot)} · 线路不稳定</span></div>`;
  let body = '';
  if (app === 'news') {
    body = csHeader('校园公告') + `
      <div class="mail"><b>【紧急通知】11月16日 02:17</b><small>应急管理局</small><p>本市多区发生不明原因群体伤人事件。请全体学生留在室内，锁好门窗，不要靠近行为异常人员。</p></div>
      <div class="mail"><b>【封校通知】48 小时后只出不进</b><small>校办</small><p>校门将于 48 小时后封闭，只出不进。请带好证件、水和食物。</p></div>
      <div class="cs-note">校园网只剩公告页，论坛和选课系统已离线。</div>`;
  } else if (app === 'mail') {
    body = csHeader('邮箱') + `
      <div class="mail"><b>辅导员：不要恐慌</b><small>今天 06:40</small><p>48 小时后统一封校，校门只出不进。不要走夜路。</p></div>
      <div class="mail"><b>阿哲：食堂后门</b><small>今天 07:12</small><p>食堂后门还能进，别走大路。我在 3 号楼。</p></div>
      <div class="mail"><b>校园网：图书馆旧收音机</b><small>昨天 23:50</small><p>图书馆二楼有一台旧收音机，还能收到广播。</p></div>`;
  } else if (app === 'cam') {
    body = csHeader('监控') + `
      <div class="mail"><b>CAM-01 宿舍走廊</b><small>正常 · 无移动</small></div>
      <div class="mail"><b>CAM-02 食堂后门</b><small>3 个身影 · 静止</small></div>
      <div class="mail"><b>CAM-03 校门</b><small>封锁 · 无车辆</small></div>
      <div class="mail"><b>CAM-04 图书馆</b><small>信号丢失</small></div>
      <div class="cs-note">只读。没有回放权限。</div>`;
  } else {
    body = `<div class="cs-grid">
      <div class="cs-app" data-cact="news"><div class="ci">告</div>校园公告</div>
      <div class="cs-app" data-cact="mail"><div class="ci">邮</div>邮箱</div>
      <div class="cs-app" data-cact="cam"><div class="ci">监</div>监控</div>
      <div class="cs-app" data-cact="off"><div class="ci">关</div>关机</div>
    </div><div class="cs-note">E 离开电脑 · Esc 关闭</div>`;
  }
  $('computerScreen').innerHTML = bar + body;
}
$('computerScreen').addEventListener('click', (e) => {
  const el = e.target.closest('[data-cact]');
  if (!el) return;
  const act = el.dataset.cact;
  if (act === 'off') closeComputer();
  else renderComputer(act);
});
function phoneHeader(title, back) {
  return `<div class="phone-header"><button data-act="${back}">←</button><b>${title}</b></div>`;
}
function renderHome() {
  $('phoneTime').textContent = clockOf();
  const apps = [
    ['chat', '消息', '#4a9ac0', '信'],
    ['shop', '校园购', '#e8802a', '购'],
    ['map', '地图', '#5c8f4c', '图'],
    ['bbs', '校园墙', '#c8a050', '墙'],
    ['contacts', '联系人', '#5a6a7a', '人'],
    ['rep', '口碑', '#8a6a4a', '评'],
    ['jobs', '兼职', '#5a7a4a', '工'],
    ['upgrades', '加固', '#6a5a4a', '固'],
    ['settings', '设置', '#7a776c', '设'],
  ];
  if (state.phase === 'normal' && state.story && state.story.video) apps.push(['video', '视频', '#8a4a7a', '▶']);
  if (state.flags && state.flags.leaderContact) apps.push(['leader', '领袖', '#5a6a7a', '领']);
  $('phoneScreen').innerHTML = `
    <div class="phone-clock">${clockOf()}</div>
    <div class="phone-date">DAY ${state.day} · ${periodOf(state.minute)} · 校园网 5G</div>
    <div class="app-grid">
      ${apps.map(a => `<div class="app" data-act="app" data-app="${a[0]}"><div class="app-icon" style="background:${a[2]}">${a[3]}</div><span>${a[1]}</span></div>`).join('')}
    </div>
    <div class="phone-note">P 关闭手机 · 手机打开时世界暂停<br>余额 ¥${state.money} · 未读 ${state.unread}</div>`;
}
function renderLock() {
  const date = state.phase === 'normal' ? '12月 · 期末周' : (dayOf(state.slot) === 1 ? '11月16日 星期一' : '11月17日 星期二');
  $('phoneScreen').innerHTML = `
    <div class="lock-top"><span>无服务</span><span>23% ▮</span></div>
    <div class="lock-date">${date}</div>
    <div class="lock-time">${clockOf(state.slot)}</div>
    <div class="alert-card"><span class="ai">!</span><div><b>紧急预警</b>【重要】如遇攻击，请勿与其近距离接触……<small>现在</small></div></div>
    <div class="alert-card"><span class="ai">!</span><div><b>城市广播</b>【紧急通知】地铁、公交已全线停运。请保持通讯畅通，等待进一步通知。<small>现在</small></div></div>
    <div class="alert-card"><span class="ai">!</span><div><b>应急管理局</b>【切勿外出】请全体市民留在室内，切勿外出，不要靠近任何行为异常人员。<small>现在</small></div></div>
    <div class="alert-card"><span class="ai">!</span><div><b>紧急避险</b>【紧急避险】本市多区发生不明原因群体伤人事件，请立即就近躲避，锁好门窗。<small>现在</small></div></div>
    <button class="unlock" data-act="unlock">上滑解锁</button>`;
}
function unlockPhone() {
  phoneLocked = false;
  renderHome();
}
function renderApp(app) {
  if (app === 'chat') return renderChats();
  if (app === 'shop') return renderShop();
  if (app === 'map') return renderMap();
  if (app === 'bbs') return renderBBS();
  if (app === 'leader') return renderLeader();
  if (app === 'contacts') return renderContacts();
  if (app === 'jobs') return renderJobs();
  if (app === 'rep') return renderReputation();
  if (app === 'upgrades') return renderUpgrades();
  if (app === 'settings') return renderSettings();
  if (app === 'video') return renderVideo();
}
function renderVideo() {
  $('phoneScreen').innerHTML = phoneHeader('视频', 'home') + `
    <div class="post"><b>车站监控 · 48 小时</b><small>捡到的手机 · 未命名视频</small></div>
    <p>画面里，站前广场被黄色隔离带围住。广播在循环：<br>“48 小时后，全城封锁。列车可能成为感染源。”</p>
    <p>视频最后，拍摄者把镜头转向学校方向：<br>“别去车站。回学校，等天亮。”</p>
    <div class="phone-note">48:00 倒计时 · 视频已保存</div>`;
}
function renderChats() {
  const source = state.phase === 'normal' ? NORMAL_THREADS : THREADS;
  const rows = Object.entries(source).map(([id, t]) => {
    const last = t.msgs[t.msgs.length - 1];
    return `<div class="chat-row" data-act="thread" data-id="${id}"><div><b>${t.name}</b><small>${last ? last.text : ''}</small></div><span>›</span></div>`;
  }).join('');
  $('phoneScreen').innerHTML = phoneHeader('信息', 'home') + rows + '<div class="phone-note">已读消息不会改变时间。</div>';
}
function renderThread(id) {
  const t = (state.phase === 'normal' ? NORMAL_THREADS : THREADS)[id];
  if (!t) return renderChats();
  const msgs = t.msgs.map(m => `<div class="bubble ${m.me ? 'me' : ''}">${m.text}</div>`).join('');
  const choices = (!t.replied && t.choices && t.choices.length)
    ? t.choices.map((c, i) => `<button class="choice" data-act="reply" data-id="${id}" data-i="${i}">▸ ${c.text}</button>`).join('')
    : '<div class="phone-note">没有更多回复。</div>';
  $('phoneScreen').innerHTML = phoneHeader(t.name, 'chat') + `<div class="thread">${msgs}</div>` + choices;
}
function renderShop() {
  if (state.phase !== 'normal') { $('phoneScreen').innerHTML = phoneHeadSafe('校园购') + '<div class="phone-note">校园购已关闭。钱已经没用了，只剩下以物易物。</div>'; return; }
  const rows = PHONE_ITEMS.map(item => {
    const stock = state.shop[item.id] || 0;
    const can = state.money >= item.price && stock > 0;
    return `<div class="shop-row"><div><b>${item.name}</b><small>${item.desc} · 库存 ${stock}</small></div><button class="buy" data-act="buy" data-id="${item.id}" ${can ? '' : 'disabled'}>¥${item.price}</button></div>`;
  }).join('');
  $('phoneScreen').innerHTML = phoneHeader('校园购', 'home') + `<div class="money">校园卡余额 ¥${state.money}</div>` + rows + '<div class="phone-note">校内自提，下单后立刻进背包。</div>';
}
function renderMap() {
  const rows = POI_DEFS.map(p => `<div class="map-row"><span class="dot" style="background:#${p.color.toString(16).padStart(6,'0')}"></span><span>${p.name}</span></div>`).join('');
  $('phoneScreen').innerHTML = phoneHeadSafe('地图') + rows + '<div class="phone-note">' + (state.phase === 'normal' ? '期末周 · 车站方向拥堵。' : '目标：收音机 + 水 + 食物，Day 2 从校门离开。') + '</div>';
}
function phoneHeadSafe(title) { return phoneHeader(title, 'home'); }
function renderBBS() {
  if (state.phase === 'normal') {
    $('phoneScreen').innerHTML = phoneHeader('校园墙', 'home') + `
      <div class="post"><b>#期末 图书馆通宵座位还有吗？</b><small>匿名 · 5 分钟前</small></div>
      <div class="post"><b>#车站 站前广场有人拍到救护车，不知道真假。</b><small>匿名 · 1 小时前</small></div>
      <div class="post"><b>#寒假 今年还能正常回家吗？</b><small>匿名 · 3 小时前</small></div>
      <div class="phone-note">校园墙只能看，不能发帖。</div>`;
    return;
  }
  $('phoneScreen').innerHTML = phoneHeader('校园墙', 'home') + `
    <div class="post"><b>#求助 图书馆二楼有一台旧收音机，还能收到广播。</b><small>匿名 · 12 分钟前</small></div>
    <div class="post"><b>#提醒 食堂后门有人蹲着，别一个人去。</b><small>匿名 · 1 小时前</small></div>
    <div class="post"><b>#谣言 校门已经封了？求证实。</b><small>匿名 · 3 小时前</small></div>
    <div class="phone-note">校园墙只能看，不能发帖。</div>`;
}
function extortCandidate() {
  for (const id of ['water', 'food', 'meds', 'battery', 'radio']) if (directCount(id) > 0) return id;
  return null;
}
function triggerExtortion() {
  if (!state || state.over || extortOpen) return;
  extortOpen = true;
  extortPhase = 'demand';
  extortDemand = extortCandidate();
  if ($('extort')) $('extort').classList.add('on');
  renderExtort();
}
function renderExtort() {
  if (!state) return;
  const name = extortDemand && ITEM_DEFS[extortDemand] ? ITEM_DEFS[extortDemand].name : '东西';
  if ($('extortTitle')) $('extortTitle').textContent = extortPhase === 'jail' ? '被关在仓库里' : '你被绑走了';
  if (extortPhase === 'jail') {
    if ($('extortText')) $('extortText').textContent = '门从外面锁着。你被关在一间堆着杂物的仓库里。\n他们还没拿到想要的东西。';
    if ($('extortChoices')) $('extortChoices').innerHTML = '<button data-eact="jpay">' + (extortDemand ? '交出一份' + name + '换自由' : '给点东西换自由') + '</button><button data-eact="wait">等他们睡着（4 小时）</button><button data-eact="ram">撞门（会受伤）</button>';
    return;
  }
  const reasonLine = state.flags && state.flags.extortReason === 'fame'
    ? '“听说你现在在校园里很有名，手里肯定有不少东西。把' + name + '交出来。\n钱？现在谁还要钱。”'
    : '“听说你有海港的消息，还囤了不少东西。把' + name + '交出来。\n钱？现在谁还要钱。”';
  if ($('extortText')) $('extortText').textContent = '你被人从背后套住了头。醒来时，你在一间堆着杂物的仓库里。\n' + reasonLine;
  if ($('extortChoices')) $('extortChoices').innerHTML = '<button data-eact="pay">' + (extortDemand ? '交出一份' + name : '让他们搜身') + '</button><button data-eact="bargain">讨价还价</button><button data-eact="refuse">拒绝</button>';
}
function endExtort(msg) {
  extortOpen = false;
  extortPhase = 'demand';
  if ($('extort')) $('extort').classList.remove('on');
  log(msg); save(); updateHUD();
  if (state.hp <= 0) { state.hp = 0; end(false, '你被绑走后，没能撑过去。'); }
}
function extortAct(act) {
  if (!extortOpen) return;
  const demand = extortDemand;
  const name = demand && ITEM_DEFS[demand] ? ITEM_DEFS[demand].name : '东西';
  if (extortPhase === 'jail') {
    if (act === 'jpay') {
      if (demand) removeItem(demand, 1);
      addClock(120);
      endExtort('他们拿走了东西，把你从仓库里放了出来。');
    } else if (act === 'wait') {
      if (!(state.upgrades && state.upgrades.stash) && demand) removeItem(demand, 1);
      state.hp = Math.max(0, state.hp - 8);
      addClock(240);
      endExtort((state.upgrades && state.upgrades.stash) ? '你等到他们睡着，溜了出来。储物点里的东西还在。' : '你等到他们睡着，溜了出来，但东西还是被搜走了。');
    } else if (act === 'ram') {
      if (!(state.upgrades && state.upgrades.stash) && demand) removeItem(demand, 1);
      state.hp = Math.max(0, state.hp - 20);
      addClock(60);
      endExtort((state.upgrades && state.upgrades.stash) ? '你撞开门冲了出去，挨了几下。储物点里的东西还在。' : '你撞开门冲了出去，挨了几下，东西还是被搜走了。');
    }
    return;
  }
  if (act === 'pay') {
    if (demand) removeItem(demand, 1); else state.hp = Math.max(0, state.hp - 10);
    addClock(120);
    endExtort(demand ? '你交出一份' + name + '，他们把你放了。' : '他们搜了你一顿，把你放了。');
    return;
  }
  if (act === 'bargain') {
    const chance = Math.min(0.9, 0.35 + Math.max(0, state.reputation || 0) * 0.04 + (state.upgrades && state.upgrades.door ? 0.15 : 0));
    state.hp = Math.max(0, state.hp - 5);
    if (Math.random() < chance) {
      addClock(60);
      endExtort('你讨价还价，他们骂了一句，把你放了。');
    } else {
      extortPhase = 'jail';
      renderExtort();
      log('谈崩了。他们把你锁进了仓库。');
    }
    return;
  }
  if (act === 'refuse') {
    extortPhase = 'jail';
    renderExtort();
    log('你拒绝了。他们把你锁进了仓库。');
  }
}
function changeStat(kind, delta, reason) {
  if (!state) return;
  if (kind === 'fame') state.fame = Math.max(0, Math.min(100, (state.fame || 0) + delta));
  else state.reputation = Math.max(-10, Math.min(10, (state.reputation || 0) + delta));
  state.statLog = state.statLog || [];
  state.statLog.unshift({ day: state.day, clock: clockOf(), kind, delta, reason });
  state.statLog = state.statLog.slice(0, 30);
  save(); updateClockUI(); updateHUD();
  log(reason + ' ' + (kind === 'fame' ? '名气' : '口碑') + (delta >= 0 ? ' +' : ' ') + delta);
}
function leaderActState() {
  const f = state.flags || {};
  if (f.leaderEntrusted) return 'entrusted';
  if (f.leaderDead) return 'dead';
  if (f.leaderMissing) return 'missing';
  if (f.leaderLured) return 'lured';
  if (f.leaderSpared) return 'spared';
  if (f.leaderStationTrap) return 'trap';
  if (f.leaderHelped) return state.day >= 5 ? 'trust' : 'helped';
  return 'help';
}
function renderLeader() {
  const f = state.flags || {};
  const st = leaderActState();
  let text = '', buttons = '';
  if (st === 'help') {
    text = '领袖：我是学生会那边的人。\n别乱跑，晚上锁好门。我这儿有盒药，你要就来拿。';
    buttons = '<button class="buy" data-act="leader" data-id="help">去拿药（+1 药，口碑+1）</button><button class="buy" data-act="leader" data-id="close">先不了</button>';
  } else if (st === 'helped') {
    text = '领袖：药拿到了吧。这两天别乱跑，晚上锁门。\n过几天我再跟你说下一步。';
    buttons = '<button class="buy" data-act="leader" data-id="close">关闭</button>';
  } else if (st === 'trust') {
    text = '领袖：做得好。校园里还有愿意听我的人。\n对了——南门外的车站 23:00 还有一班车。往南走，能出去。别告诉别人。';
    buttons = '<button class="buy" data-act="leader" data-id="go">去车站（23:00）</button><button class="buy" data-act="leader" data-id="close">我考虑一下</button>';
  } else if (st === 'spared') {
    text = '你没有把车站的事告诉他。\n领袖还活着，继续组织校园里的人。';
    buttons = '<button class="buy" data-act="leader" data-id="close">关闭</button>';
  } else if (st === 'trap') {
    text = '你从车站回来了。站台已经塌了，铁轨上全是感染者。\n你差点死在那里。\n\n领袖的消息是假的。你可以选择告诉他，或者不说。';
    buttons = '<button class="buy" data-act="leader" data-id="tell">告诉他：车站 23:00 还有一班车，你去吧</button><button class="buy" data-act="leader" data-id="spare">算了，不说了</button>';
  } else if (st === 'lured') {
    text = '领袖：……好。我去车站看看。\n他没再回消息。';
    buttons = '<button class="buy" data-act="leader" data-id="close">关闭</button>';
  } else if (st === 'missing') {
    text = '领袖已经一天没露面了。\n有人说他昨晚独自去了车站。';
    buttons = '<button class="buy" data-act="leader" data-id="ask">去打听他的下落</button>';
  } else if (st === 'dead') {
    text = '你打听到：领袖独自去了车站，被感染者围住了。\n他死在了站台上。\n\n他的宿舍里还留着东西。';
    buttons = '<button class="buy" data-act="leader" data-id="relic">整理他的遗物</button><button class="buy" data-act="leader" data-id="close">不去</button>';
  } else if (st === 'entrusted') {
    text = '你整理了领袖的遗物。\n在一本旧笔记本里，夹着一张纸条：\n\n“都一样。”\n\n你没看懂，但把它收了起来。\n口碑和名气已经到了能带人走的门槛。';
    buttons = '<button class="buy" data-act="leader" data-id="close">关闭</button>';
  }
  $('phoneScreen').innerHTML = phoneHeader('领袖', 'home') + `<div class="post"><b>${st === 'entrusted' ? '托孤' : '校园联络人'}</b><small>${st === 'help' ? 'DAY 2 起联系' : '消息'}</small>${text}</div>` + buttons;
}
function leaderAct(id) {
  if (!state || state.over) return;
  const f = state.flags = state.flags || {};
  if (id === 'close') { closePhone(); return; }
  if (id === 'help') {
    if (f.leaderHelped) return;
    f.leaderHelped = true;
    if (grantItem('meds', 1)) log('你拿到了药。');
    changeStat('reputation', 1, '领袖给了你药');
    renderLeader();
    return;
  }
  if (id === 'go') {
    if (f.leaderStationTrap) return;
    f.leaderStationTrap = true;
    f.stationTrapDay = state.day;
    closePhone();
    if (state.minute < 23 * 60) addClock(23 * 60 - state.minute); else addClock(120);
    state.hp = Math.max(0, state.hp - 45);
    flash();
    log('你去了车站。站台已经塌了，铁轨上全是感染者——你差点死在那里。');
    showToast('你差点死在那里');
    if (state.hp <= 0) { end(false, '你死在了车站。'); return; }
    save(); updateHUD();
    return;
  }
  if (id === 'tell') {
    if (!f.leaderStationTrap || f.leaderLured) return;
    f.leaderLured = true;
    f.leaderLureDay = state.day;
    log('领袖：……好。我去车站看看。');
    renderLeader();
    return;
  }
  if (id === 'spare') {
    f.leaderSpared = true;
    log('你把话咽了回去。');
    closePhone();
    return;
  }
  if (id === 'ask') {
    if (!f.leaderMissing) return;
    f.leaderDead = true;
    log('你打听到：领袖独自去了车站，被感染者围住了。');
    renderLeader();
    return;
  }
  if (id === 'relic') {
    if (!f.leaderDead || f.leaderEntrusted) return;
    f.leaderEntrusted = true;
    state.reputation = Math.max(GROUP_REP, state.reputation || 0);
    state.fame = Math.max(GROUP_FAME, state.fame || 0);
    updateHUD(); save();
    showToast('纸条：都一样');
    renderLeader();
    return;
  }
}
function renderContacts() {
  const r = state.relations || {};
  let rows = '';
  if (r.girlfriend) rows += '<div class="shop-row"><div><b>女友</b><small>在宿舍等你。公开课之后一直没见到她。</small></div></div>';
  if (r.bestfriend) rows += '<div class="shop-row"><div><b>发小</b><small>在食堂后门附近。你们从小一起长大。</small></div></div>';
  $('phoneScreen').innerHTML = phoneHeader('联系人', 'home') + (rows || '<div class="post">没有特别想联系的人。</div>') + '<div class="phone-note">D15 港口会按你的回答决定谁能上船。</div>';
}
function renderReputation() {
  const rows = (state.statLog || []).map(e => `<div class="map-row"><span>DAY ${e.day} ${e.clock}</span><span style="margin-left:auto;text-align:right">${e.reason} ${e.kind === 'fame' ? '名气' : '口碑'}${e.delta >= 0 ? '+' : ''}${e.delta}</span></div>`).join('');
  $('phoneScreen').innerHTML = phoneHeader('口碑 · 名气', 'home') + `<div class="money">口碑 ${state.reputation} / 10 · 名气 ${state.fame} / 100</div>` + (rows || '<div class="post">还没有人议论你。</div>') + '<div class="phone-note">名气=暴露：名气高、口碑低会被人盯上；口碑高时，小林和阿哲才肯帮你、跟你走。带所有人上船仍需口碑 6 / 名气 60（或托孤）。</div>';
}
function renderJobs() {
  const jobs = [['canteen', '食堂帮工', 120, 15], ['errand', '帮人跑腿', 60, 9]];
  const rows = jobs.map(([id, name, mins, pay]) => {
    const done = state.phase !== 'normal' || (state.flags && state.flags.jobs && state.flags.jobs[state.day + ':' + id]);
    return `<div class="shop-row"><div><b>${name}</b><small>${mins / 60} 小时 · 报酬 ¥${pay}${state.phase !== 'normal' ? ' · 已关闭' : done ? ' · 今天做过' : ''}</small></div><button class="buy" data-act="job" data-id="${id}" ${done ? 'disabled' : ''}>接活</button></div>`;
  }).join('');
  $('phoneScreen').innerHTML = phoneHeader('校园兼职', 'home') + rows + '<div class="phone-note">只能在秩序崩塌前赚钱；D3 之后钱不再有用。</div>';
}
function renderUpgrades() {
  const ups = [['door', '加固宿舍门', 10, 60, '被堵时讨价还价更容易成功（+15%）'], ['windows', '封窗', 12, 60, '夜晚谣言带来的名气更少（15 而非 20）'], ['stash', '储物点', 15, 60, '被关押时，储物点物资不会被搜走']];
  const rows = ups.map(([id, name, cost, mins, desc]) => {
    const owned = state.upgrades && state.upgrades[id];
    const closed = state.phase !== 'normal';
    return `<div class="shop-row"><div><b>${name}</b><small>${desc} · ¥${cost} · ${mins / 60} 小时${closed ? ' · 五金店已关' : ''}</small></div><button class="buy" data-act="upgrade" data-id="${id}" ${(owned || closed) ? 'disabled' : ''}>${owned ? '已加固' : '加固'}</button></div>`;
  }).join('');
  $('phoneScreen').innerHTML = phoneHeader('416 加固', 'home') + rows + '<div class="phone-note">加固只影响夜晚事件和留守结算，不改 3D 场景。</div>';
}
function doJob(id) {
  if (!state || state.over) return;
  if (state.phase !== 'normal') { log('店铺都关门了。钱已经没用，也赚不到钱了。'); return; }
  const jobs = { canteen: { name:'食堂帮工', mins:120, pay:15 }, errand: { name:'帮人跑腿', mins:60, pay:9 } };
  const job = jobs[id]; if (!job) return;
  state.flags = state.flags || {}; state.flags.jobs = state.flags.jobs || {};
  const key = state.day + ':' + id;
  if (state.flags.jobs[key]) { log('今天已经做过这份活了。'); return; }
  state.flags.jobs[key] = true;
  state.money = (state.money || 0) + job.pay;
  if (id === 'canteen') changeStat('reputation', 1, '你在食堂帮了工');
  closePhone();
  advance(job.name + '，拿到 ¥' + job.pay + '。', job.mins);
}
function doUpgrade(id) {
  if (!state || state.over) return;
  if (state.phase !== 'normal') { log('五金店已经关门了。'); return; }
  const ups = { door: { name:'加固宿舍门', cost:10 }, windows: { name:'封窗', cost:12 }, stash: { name:'储物点', cost:15 } };
  const up = ups[id]; if (!up) return;
  if (state.upgrades[id]) { log('已经加固过了。'); return; }
  if ((state.money || 0) < up.cost) { log('钱不够。'); return; }
  state.money -= up.cost;
  state.upgrades[id] = true;
  closePhone();
  advance('你把' + up.name + '做好了。', 60);
}
function renderSettings() {
  $('phoneScreen').innerHTML = phoneHeader('设置', 'home') + `
    <div class="map-row"><span>设备</span><span style="margin-left:auto">校园定制机</span></div>
    <div class="map-row"><span>机主</span><span style="margin-left:auto">你</span></div>
    <div class="map-row"><span>电量</span><span style="margin-left:auto">100%</span></div>
    <button class="choice" data-act="close">关闭手机</button>`;
}
function buyItem(id) {
  const item = PHONE_ITEMS.find(x => x.id === id);
  if (!item) return;
  ensureBag();
  if (state.phase !== 'normal') { log('校园购已经关闭。钱已经没用了。'); return; }
  const stock = state.shop[id] || 0;
  if (stock <= 0) { log('校园购：' + item.name + ' 已售罄。'); return; }
  if (state.money < item.price) { log('校园购：余额不足。'); return; }
  let added = addItem(id, 1);
  if (!added && ITEM_DEFS[id] && ITEM_DEFS[id].equip) {
    const old = state.equipment.backpack;
    if (!old || ITEM_DEFS[old].bonus < ITEM_DEFS[id].bonus) {
      state.equipment.backpack = id;
      while (state.bag.length < bagCap()) state.bag.push(null);
      if (old) addItem(old, 1);
      syncLegacyFromBag();
      added = true;
      log('背包满了，你直接把 ' + item.name + ' 背上了。');
    }
  }
  if (!added) { log('背包满了，装不下 ' + item.name + '。'); return; }
  state.money -= item.price;
  state.shop[id] = stock - 1;
  save(); updateHUD(); renderShop();
  log('校园购：' + item.name + ' -¥' + item.price + '。');
}
function replyThread(id, i) {
  const t = THREADS[id];
  if (!t || t.replied || !t.choices || !t.choices[i]) return;
  const c = t.choices[i];
  t.replied = true;
  t.msgs.push({ me:true, text:c.text });
  t.msgs.push({ me:false, text:c.reply });
  if (c.fn) c.fn();
  save(); updateHUD(); renderThread(id);
}
function openPhone() {
  if (!gameStarted || !state || state.over) return;
  if (bagOpen) toggleBag(false);
  phoneOpen = true;
  try { if (document.exitPointerLock) document.exitPointerLock(); } catch (e) {}
  $('phone').style.display = 'flex';
  $('phoneBtn').style.display = 'none';
  $('fptip').style.display = 'none';
  $('crosshair').style.display = 'none';
  $('prompt').style.display = 'none';
  state.unread = 0;
  sfx('phone');
  save(); updateHUD(); phoneLocked = true; renderLock();
}
function closePhone() {
  if (prologueActive) { setTimeout(() => triggerDisaster(), 120); }
  phoneOpen = false;
  phoneLocked = true;
  computerOpen = false;
  hallFloor = 1;
  inCab = false;
  cabTraveling = false;
  if ($('cabFade')) $('cabFade').classList.remove('on');
  elevatorFloor = 1;
  elevatorDoorsOpen = true;
  elevatorDoorTarget = 1;
  elevatorMoving = false;
  if (elevatorDoorL) elevatorDoorL.position.x = -1.12;
  if (elevatorDoorR) elevatorDoorR.position.x = 1.12;
  $('floorInfo').style.display = 'none';
  $('phone').style.display = 'none';
  $('computer').style.display = 'none';
  $('phoneBtn').style.display = 'block';
  if (mode === 'fp' || mode === 'hall' || mode === 'elevator') {
    $('fptip').style.display = 'block';
    $('crosshair').style.display = 'block';
  }
}
function togglePhone() { if (phoneOpen) closePhone(); else openPhone(); }

$('phoneScreen').addEventListener('click', (e) => {
  const el = e.target.closest('[data-act]');
  if (!el) return;
  const act = el.dataset.act;
  if (act === 'unlock') unlockPhone();
  else if (act === 'app') renderApp(el.dataset.app);
  else if (act === 'home') renderHome();
  else if (act === 'chat') renderChats();
  else if (act === 'thread') renderThread(el.dataset.id);
  else if (act === 'reply') replyThread(el.dataset.id, Number(el.dataset.i));
  else if (act === 'buy') buyItem(el.dataset.id);
  else if (act === 'leader') leaderAct(el.dataset.id);
  else if (act === 'job') doJob(el.dataset.id);
  else if (act === 'upgrade') doUpgrade(el.dataset.id);
  else if (act === 'close') closePhone();
});
$('phoneHome').addEventListener('click', () => renderHome());
$('phoneBtn').addEventListener('click', () => openPhone());

let lastNightState = null;
function applyTime() {
  const m = state ? state.minute : 480;
  const night = m < 6 * 60 || m >= 20 * 60;
  postMat.uniforms.uNight.value = night ? 0.75 : 0.0;
  scene.background = new THREE.Color(night ? 0x2a3a4a : 0xf7f4ee);
  sun.intensity = night ? 0.7 : 2.4;
  hemi.intensity = night ? 0.5 : 1.15;
  lastNightState = night;
}
function end(won, msg, title) {
  state.over = true; state.won = won;
  save();
  const ov = $('overlay');
  ov.style.display = 'flex';
  ov.innerHTML = `<h1>${title || (won ? '逃 出 去 了' : '时 间 到 了')}</h1>
    <p>${msg}</p>
    <p class="hint">DAY ${state.day} ${clockOf()} · HP ${Math.max(0, Math.round(state.hp))} · 水 ${state.water} 食物 ${state.food} 药 ${state.meds} 收音机 ${state.radio ? '✓' : '✗'}</p>
    <button id="again">再来一次</button>`;
  $('again').onclick = () => { startGame(newState()); };
}
function beginWaitOutbreak() {
  if (!state || state.phase !== 'normal') return;
  state.phase = 'survival';
  state.alert = 0;
  roomPhase = 'after';
  spawn1FZombies();
  log('DAY 3 · 08:00，秩序崩塌了。校园里的灯一盏盏灭掉。');
  save();
  updateHUD();
}
function runEveningEvent() {
  if (!state) return;
  const f = state.flags = state.flags || {};
  const kind = ['rumor', 'supply', 'breakin', 'quiet'][(state.day - 1) % 4];
  if (kind === 'rumor') {
    changeStat('fame', state.upgrades && state.upgrades.windows ? 15 : 20, '有谣言说你有很多物资');
  } else if (kind === 'supply') {
    if (grantItem('food', 1)) log('你在楼梯间捡到一份食物。');
    else log('楼梯间有半盒东西，但你的背包满了。');
  } else if (kind === 'breakin') {
    if (state.upgrades && state.upgrades.door) {
      log('有人半夜撬门，门锁撑住了。');
    } else if (directCount('food') > 0) {
      removeItem('food', 1);
      log('有人摸进宿舍，偷走了一份食物。');
    } else {
      state.hp = Math.max(0, state.hp - 8);
      flash();
      log('有人摸进宿舍，你挨了一下。');
      if (state.hp <= 0) end(false, '你在夜里没撑过去。');
    }
  } else {
    log('今晚安静得出奇。');
  }
  save(); updateHUD();
}
function checkClockEvents() {
  if (!state || state.over) return;
  // Day 1 14:00 public class
  if (state.phase === 'normal' && state.day === 1 && state.minute >= 14 * 60 && !(state.flags && state.flags.classDone) && !classOpen && !phoneEvent) {
    startClassEvent();
    return;
  }
  // Day 3 08:00 order collapses
  if (state.phase === 'normal' && (state.day > 3 || (state.day === 3 && state.minute >= 8 * 60))) {
    beginWaitOutbreak();
  }
  // Leader contact appears on Day 2; lured leader goes missing next day
  if (state.day >= 2 && state.minute >= 8 * 60 && (!state.flags || !state.flags.leaderContact)) {
    state.flags = state.flags || {};
    state.flags.leaderContact = true;
    log('一个自称学生领袖的人发来消息。');
    showToast('新联系人：领袖');
  }
  if (state.flags && state.flags.leaderLured && !state.flags.leaderMissing && state.day > (state.flags.leaderLureDay || state.day)) {
    state.flags.leaderMissing = true;
    log('领袖已经一天没露面了。');
    showToast('领袖不见了');
  }
  // Relation check-in message at Day 2 morning
  if (state.day >= 2 && state.minute >= 8 * 60 && (!state.flags || !state.flags.relationPing) && state.relations) {
    state.flags = state.flags || {};
    state.flags.relationPing = true;
    if (state.relations.girlfriend) { log('女友发来消息：我在宿舍，别乱跑。'); showToast('女友：我在宿舍'); }
    if (state.relations.bestfriend) { log('发小发来消息：我在食堂后门，活着。'); showToast('发小：我在食堂后门'); }
  }
  // 海港消息泄露且名气/口碑不够，或名气高但口碑低（树大招风）-> 被盯上
  const portLeaked = !!(state.story && state.story.portLeaked);
  const leakThreat = portLeaked && ((state.fame || 0) < GROUP_FAME || (state.reputation || 0) < GROUP_REP);
  const fameThreat = !portLeaked && (state.fame || 0) >= FAME_EXTORT && (state.reputation || 0) < FAME_EXTORT_REP;
  if (state.minute >= 20 * 60 && (leakThreat || fameThreat) && (!state.flags || state.flags.extortDay !== state.day) && !extortOpen && state.day < 15) {
    state.flags = state.flags || {};
    state.flags.extortDay = state.day;
    state.flags.eveningDay = state.day;
    state.flags.extortReason = portLeaked ? 'leak' : 'fame';
    triggerExtortion();
    return;
  }
  // Evening event deck: one event per day
  if (state.minute >= 20 * 60 && (!state.flags || state.flags.eveningDay !== state.day) && state.day < 15) {
    state.flags = state.flags || {};
    state.flags.eveningDay = state.day;
    runEveningEvent();
  }
  // Day 15 ship window
  if (state.day === 15 && state.minute >= 20 * 60 && state.minute < 22 * 60 && !(state.flags && state.flags.shipHere)) {
    state.flags = state.flags || {};
    state.flags.shipHere = true;
    log('南门方向传来汽笛声。船到了。');
    showToast('船到了：DAY 15 · 南门');
    save();
  }
  if (state.day === 15 && state.minute >= 22 * 60) {
    if (!state.over) end(false, '船已经离港。你错过了基金会的船，只能留在学校。', '留 守');
    return;
  }
  if (state.day > 15) {
    if (!state.over) end(false, '船已经离港。你只能留在学校。', '留 守');
  }
}
function addClock(mins) {
  if (!state) return;
  state.minute += mins;
  while (state.minute >= 1440) { state.minute -= 1440; state.day++; }
  checkClockEvents();
  updateClockUI();
}
function tickClock(dt) {
  if (!gameStarted || !state || state.over) return;
  if (mode === 'class' || classOpen || phoneEvent || extortOpen || portOpen) return;
  if (!isFinite(dt) || dt <= 0) return;
  addClock(dt * 1); // 1 real second = 1 game minute
  const night = state.minute < 6 * 60 || state.minute >= 20 * 60;
  if (night !== lastNightState) applyTime();
}
function advance(reason, minutes = 60) {
  if (!state || state.over) return;
  addClock(minutes);
  if (state.over) return;
  const label = minutes >= 60 ? (Math.round(minutes / 6) / 10) + ' 小时' : minutes + ' 分钟';
  log((reason || '时间过去了。') + '（+' + label + '）');
  applyTime(); updatePOIStates(); updateHUD(); save();
}
function groupReady() {
  return !!state && ((state.fame >= GROUP_FAME && state.reputation >= GROUP_REP) || !!(state.flags && state.flags.leaderEntrusted));
}
function openPort() {
  if (!state || state.over) return;
  portOpen = true;
  if ($('port')) $('port').classList.add('on');
  renderPort();
}
function renderPort() {
  if (!state) return;
  const r = state.relations || {};
  const group = groupReady();
  let h = '';
  if (group) h += '<button data-port="group">带所有幸存者上船（多人撤离）</button>';
  if (r.girlfriend && r.bestfriend) {
    h += '<button data-port="girlfriend">带女友上船</button><button data-port="bestfriend">带发小上船</button>';
  } else if (r.girlfriend) h += '<button data-port="girlfriend">带女友上船</button>';
  else if (r.bestfriend) h += '<button data-port="bestfriend">带发小上船</button>';
  else if (!group) h += '<button data-port="solo">独自上船</button>';
  if (group && !r.girlfriend && !r.bestfriend) h += '<button data-port="solo">独自上船</button>';
  h += '<button data-port="wait">先不上船</button>';
  $('portText').textContent = '船停在南门外的接驳点。守卫在看手机里的港口通行证。\n' + (group ? '你的口碑和名气足够让守卫相信你。' : '你只够带一个人。') + '\n现在是 ' + clockOf() + '，船 22:00 离港。';
  $('portChoices').innerHTML = h;
}
function portChoose(kind) {
  if (!portOpen || !state) return;
  portOpen = false;
  if ($('port')) $('port').classList.remove('on');
  if (kind === 'wait') { log('你退回了接驳点外。'); save(); return; }
  const r = state.relations || {};
  if (kind === 'group') {
    end(true, '你带着所有愿意走的人上了船。船开动时，学校在身后越来越小。', '上 船 了');
    return;
  }
  if (kind === 'girlfriend' && r.girlfriend) {
    end(true, '你带着女友上了船。她攥着你的手，船开动时，学校在身后越来越小。', '上 船 了');
    return;
  }
  if (kind === 'bestfriend' && r.bestfriend) {
    end(true, '你带着发小上了船。你们从小一起长大，这次也一起活下来了。', '上 船 了');
    return;
  }
  if (kind === 'solo') end(true, '你独自上了船。船开动时，学校在身后越来越小。你活下来了。', '上 船 了');
}
function handleSouthGate() {
  if (!state || state.over) return;
  if (state.day === 15) {
    if (state.minute >= 20 * 60 && state.minute < 22 * 60) {
      if (state.story && state.story.phone && state.story.portPass) {
        openPort();
      } else {
        log('守卫要看手机里的通行证。你现在拿不出来。');
      }
      return;
    }
    if (state.minute >= 22 * 60) {
      if (!state.over) end(false, '船已经离港。你错过了基金会的船，只能留在学校。', '留 守');
      return;
    }
    log('船期：DAY 15 · 20:00。现在 ' + clockOf() + '，船还没到。');
    return;
  }
  log('南门外的接驳点已经空了。基金会下一班船在 DAY 15。');
}
function sleepUntilMorning() {
  if (!state || state.over) return;
  if (state.day === 1 && !(state.flags && state.flags.classDone)) { log('下午还有公开课，先别睡过头。'); return; }
  const target = 7 * 60;
  const mins = state.minute < target ? target - state.minute : (1440 - state.minute) + target;
  addClock(mins);
  if (state.over) return;
  state.hp = Math.min(100, state.hp + 8);
  state.stamina = Math.min(100, (state.stamina ?? 100) + 30);
  save(); updateHUD();
  log('你睡到第二天 07:00。');
}
function interact() {
  if (!gameStarted || !player || state.over) return;
  if (phoneOpen || computerOpen || dialogueOpen || stationOpen || extortOpen || portOpen) return;
  if (mode === 'hall') { hallInteract(); return; }
  if (mode === 'elevator') { elevatorInteract(); return; }
  if (mode === 'fp') { fpInteract(); return; }
  if (mode === 'class') return;
  if (state.phase === 'normal' && phoneDrop && Math.hypot(player.position.x - phoneDrop.x, player.position.z - phoneDrop.z) < 2.4) { pickPhone(); return; }
  const poi = nearestPOI();
  if (!poi) return;
  if (poi.kind === 'escape') { handleSouthGate(); return; }
  if (state.phase === 'normal') {
    if (poi.kind === 'interior') { enterInterior(); return; }
    if (poi.kind === 'escape') {
      if (state.story && state.story.video) openStation('gate');
      else log('校门还开着。车站方向已经有人拖着行李跑了。');
      return;
    }
    if (poi.kind === 'food') { if (!grantItem('food', 1)) return; state.hp = Math.min(100, state.hp + 6); advance('食堂开饭。你吃了一顿正常的晚饭。'); return; }
    if (poi.kind === 'meds') { if (!grantItem('meds', 1)) return; state.hp = Math.min(100, state.hp + 8); advance('卫生所还在正常值班。你拿了点感冒药。'); return; }
    if (poi.kind === 'radio') { state.flags = state.flags || {}; state.flags.studied = true; advance('你在图书馆复习到闭馆。手机里那段视频还在。'); return; }
    if (poi.kind === 'water') { if (!grantItem('water', 1)) return; advance('水塘边很安静，像普通的傍晚。'); return; }
    if (poi.kind === 'rest') { state.hp = Math.min(100, state.hp + 8); state.stamina = Math.min(100, state.stamina + 20); advance('你在广场坐了一会儿，听见有人议论车站。'); return; }
  }
  if (poi.kind === 'interior') {
    enterInterior();
    return;
  }
  if (poi.kind === 'food') {
    if (state.used.canteen >= 1) { log('食堂已经被搜空了。'); return; }
    if (!grantItem('food', 1)) return; state.used.canteen = 1; state.hp = Math.min(100, state.hp + 5);
    advance('你在食堂找到一份食物。'); return;
  }
  if (poi.kind === 'meds') {
    if (state.used.health >= 1) { log('卫生所的药已经拿过了。'); return; }
    if (!grantItem('meds', 1)) return; state.used.health = 1; state.hp = Math.min(100, state.hp + 20);
    advance('你在卫生所找到药，处理了伤口。'); return;
  }
  if (poi.kind === 'radio') {
    if (state.used.library >= 1) { log('收音机已经在你手里了。'); return; }
    if (!grantItem('radio', 1)) return; state.used.library = 1;
    advance('图书馆的旧收音机还能用：48 小时后封校，校门是唯一出口。'); return;
  }
  if (poi.kind === 'water') {
    if (state.used.pond >= 2) { log('水塘边能装的水已经装完了。'); return; }
    if (!grantItem('water', 1)) return; state.used.pond += 1;
    advance('你在水塘装了一瓶水。'); return;
  }
  if (poi.kind === 'rest') {
    state.hp = Math.min(100, state.hp + 15); state.alert = Math.min(100, state.alert + 6);
    advance('你在中心广场的长椅上喘了口气。'); return;
  }
  if (poi.kind === 'escape') {
    if (state.phase === 'normal') { log('校门还开着，但现在离开，就错过了这 48 小时。'); return; }
    if (dayOf(state.slot) < 2) {
      log('校门还封着：广播说，明天才开放。');
      return;
    }
    if (state.radio && state.water >= 1 && state.food >= 1) {
      end(true, '你带着收音机、水和食物，从校门离开了校园。48 小时，刚好够。');
    } else {
      log('校门被封锁了：需要 收音机 + 水 + 食物。');
    }
  }
}
function nearestPOI() {
  if (!player) return null;
  let best=null, bd=3.4;
  for (const p of POI_DEFS) {
    const dx=player.position.x-p.x, dz=player.position.z-p.z;
    const d=Math.sqrt(dx*dx+dz*dz);
    if (d<bd) { bd=d; best=p; }
  }
  return best;
}

function placeCamera() {
  if (!player) return;
  camFocusX = player.position.x; camFocusZ = player.position.z; camHeight = 14; camDist = 20;
  camLastPX = player.position.x; camLastPZ = player.position.z;
  camera.position.set(
    player.position.x + Math.sin(camYaw) * camDist,
    14,
    player.position.z + Math.cos(camYaw) * camDist
  );
  camera.lookAt(player.position.x, 1, player.position.z);
}

// ---------------------------------------------------------------- first-person functions
function resetFP() {
  for (const k in fpUsed) fpUsed[k] = false;
  for (const k in fpMarkers) fpMarkers[k].visible = true;
  fpPlayer.yaw = 0; fpPlayer.pitch = 0; fpPlayer.battery = 100; fpPlayer.flash = true;
  fpCamera.position.set(0, 1.55, 2.2);
  fpCamera.rotation.set(0, 0, 0, 'YXZ');
  silhouette.visible = true; silhouette.position.set(0, 0, -2.2);
}
function enterInterior() {
  enterHall();
}
function exitInterior() {
  if (mode !== 'fp') return;
  mode = 'iso';
  try { if (document.exitPointerLock) document.exitPointerLock(); } catch (e) {}
  $('minimap').style.display = 'none';
  $('fptip').style.display = 'none';
  $('crosshair').style.display = 'none';
  placeCamera();
  applyTime();
  advance('你在宿舍里搜了一会儿，回到楼下。');
}
function fpInteract() {
  if (prologueActive) { triggerDisaster(); return; }
  const px = fpCamera.position.x, pz = fpCamera.position.z;
  const targets = [
    { id: 'door', x: 0, z: -2.75, r: 1.2 },
    { id: 'desk', x: -3.15, z: 0.8, r: 1.25 },
    { id: 'bed', x: 2.5, z: 1.15, r: 1.35 },
    { id: 'computer', x: -3.15, z: -1.05, r: 1.0 },
  ];
  if (roomPhase === 'after') targets.push({ id:'huddle', x:0.9, z:1.75, r:1.3 });
  let best = null, bd = 1e9;
  for (const t of targets) {
    const d = Math.hypot(px - t.x, pz - t.z);
    if (d < t.r && d < bd) { bd = d; best = t; }
  }
  if (!best) { log('这里没什么可搜的。'); return; }
  if (best.id === 'door') { exitRoom(); return; }
  if (best.id === 'huddle') { toggleRoomSit(); return; }
  if (best.id === 'locker') {
    if (!fpUsed.locker) { if (!grantItem('food', 1)) return; fpUsed.locker = true; fpMarkers.locker.visible = false; updateHUD(); log('柜子里有一包压缩饼干。食物 +1。'); }
    else log('柜子已经空了。');
    return;
  }
  if (best.id === 'desk') {
    if (!fpUsed.desk) { if (!grantItem('meds', 1)) return; fpUsed.desk = true; fpMarkers.desk.visible = false; updateHUD(); log('桌上有半盒药。药 +1。'); }
    else log('桌子已经翻过了。');
    return;
  }
  if (best.id === 'computer') { openComputer(); return; }
  if (best.id === 'bed') { sleepUntilMorning(); return; }
}
function fpPromptText() {
  if (prologueActive) { $('prompt').style.display='block'; $('prompt').textContent='[E] 结束这一晚'; return; }
  const px = fpCamera.position.x, pz = fpCamera.position.z;
  const targets = [
    { id:'door', x:0, z:-2.75, r:1.2 },
    { id:'desk', x:-3.15, z:0.8, r:1.25 },
    { id:'bed', x:2.5, z:1.15, r:1.35 },
    { id:'computer', x:-3.15, z:-1.05, r:1.0 },
  ];
  if (roomPhase === 'after') targets.push({ id:'huddle', x:0.9, z:1.75, r:1.3 });
  let best = null, bd = 1e9;
  for (const t of targets) {
    const d = Math.hypot(px - t.x, pz - t.z);
    if (d < t.r && d < bd) { bd = d; best = t; }
  }
  if (!best) { $('prompt').style.display = 'none'; return; }
  const texts = { door:'[E] 回走廊', locker:'[E] 搜柜子', desk:'[E] 翻桌子', bed:'[E] 睡到明早 07:00', computer:'[E] 打开电脑', huddle: roomSitting ? '[E] 起身' : '[E] 蜷缩进毯子' };
  $('prompt').style.display = 'block';
  $('prompt').textContent = texts[best.id] || '[E] 互动';
}
function updateFP(dt) {
  if (roomSitting) { fpCamera.position.y = 0.82; return; }
  const sprinting = (keys.has('ShiftLeft') || keys.has('ShiftRight')) && state.stamina > 0;
  const speed = sprinting ? 4.2 : 2.5;
  state.stamina = sprinting ? Math.max(0, state.stamina - dt * 18) : Math.min(100, state.stamina + dt * 8);
  const f = new THREE.Vector3(-Math.sin(fpPlayer.yaw), 0, -Math.cos(fpPlayer.yaw));
  const r = new THREE.Vector3(Math.cos(fpPlayer.yaw), 0, -Math.sin(fpPlayer.yaw));
  const m = new THREE.Vector3();
  if (keys.has('KeyW') || keys.has('ArrowUp')) m.add(f);
  if (keys.has('KeyS') || keys.has('ArrowDown')) m.sub(f);
  if (keys.has('KeyD') || keys.has('ArrowRight')) m.add(r);
  if (keys.has('KeyA') || keys.has('ArrowLeft')) m.sub(r);
  const fpMoving = m.lengthSq() > 0.001;
  if (fpMoving) {
    m.normalize();
    fpCamera.position.x = Math.max(-3.55, Math.min(3.55, fpCamera.position.x + m.x * speed * dt));
    fpCamera.position.z = Math.max(-2.55, Math.min(2.55, fpCamera.position.z + m.z * speed * dt));
  }
  if (fpMoving) {
    const stepLen = sprinting ? 0.85 : 0.65;
    fpStepPhase += speed * dt / stepLen;
    if (fpStepPhase >= 1) { fpStepPhase -= 1; sfx('step'); }
    bobPhase = fpStepPhase * Math.PI * 2;
  }
  fpCamera.position.y = 1.55 + (fpMoving ? Math.sin(bobPhase) * 0.065 : 0);
  fpCamera.rotation.set(fpPlayer.pitch, fpPlayer.yaw, 0, 'YXZ');
  if (fpMoving) fpCamera.rotation.z += Math.sin(bobPhase * 0.5) * 0.012;
  if (fpPlayer.flash && fpPlayer.battery > 0) {
    fpPlayer.battery = Math.max(0, fpPlayer.battery - dt * 0.75);
    if (fpPlayer.battery <= 0) fpPlayer.flash = false;
  }
  fpFlash.intensity = fpPlayer.flash ? 10 : 0;
  fpCeil.intensity = 1.1 + Math.sin(performance.now() / 220) * 0.18;
  if (fpPlayer.flash) {
    silhouette.visible = false;
  } else if (Math.random() < 0.004) {
    silhouette.visible = true;
  }
  if (silhouette.visible) silhouette.position.x = Math.sin(performance.now() / 1800) * 0.9;
  fpPromptText();
}

// ---------------------------------------------------------------- elevator logic
function updateElevatorDisplay() {
  if (!elevatorDisplayCtx) return;
  elevatorDisplayCtx.fillStyle = '#0c1210';
  elevatorDisplayCtx.fillRect(0, 0, 128, 64);
  elevatorDisplayCtx.strokeStyle = '#c8a050';
  elevatorDisplayCtx.strokeRect(6, 6, 116, 52);
  elevatorDisplayCtx.fillStyle = '#f0e0b0';
  elevatorDisplayCtx.font = 'bold 38px "Courier New", monospace';
  elevatorDisplayCtx.textAlign = 'center';
  elevatorDisplayCtx.textBaseline = 'middle';
  elevatorDisplayCtx.fillText(elevatorFloor + 'F', 64, 34);
  if (elevatorDisplayTex) elevatorDisplayTex.needsUpdate = true;
}
function enterElevator() {
  if (!gameStarted || state.over || mode !== 'hall') return;
  $('minimap').style.display = 'none';
  mode = 'elevator';
  hallElevOpen = false;
  hallElevPending = false;
  elevatorFloor = hallFloor;
  elevatorPlayer.yaw = 0;
  elevatorPlayer.pitch = 0;
  elevatorCamera.position.set(0, 1.55, 0.9);
  elevatorCamera.rotation.set(0, 0, 0, 'YXZ');
  elevatorDoorsOpen = true;
  elevatorDoorTarget = 1;
  elevatorMoving = false;
  updateElevatorDisplay();
  $('fptip').style.display = 'block';
  $('fptip').textContent = '1–4 选层 · E 出门 · 鼠标看右侧按钮';
  $('crosshair').style.display = 'block';
  $('prompt').style.display = 'none';
  setFloorInfo('电梯 · ' + elevatorFloor + 'F');
  try { const p = canvas.requestPointerLock && canvas.requestPointerLock(); if (p && p.catch) p.catch(() => {}); } catch (e) {}
  log('你进了电梯。右侧是四个楼层按钮。');
}
function exitElevator() {
  if (mode !== 'elevator' || elevatorMoving || !elevatorDoorsOpen) return;
  mode = 'hall';
  hallFloor = elevatorFloor;
  hallElevOpen = true;
  hallPlayer.yaw = -Math.PI / 2;
  hallPlayer.pitch = 0;
  hallCamera.position.set(7.8, (hallFloor - 1) * HALL_FLOOR_H + 1.55, 0);
  hallCamera.rotation.set(0, hallPlayer.yaw, 0, 'YXZ');
  $('fptip').style.display = 'block';
  $('fptip').textContent = '点击画面锁定鼠标 · WASD 移动 · E 门/电梯 · 左键攻击 · H 用药';
  $('crosshair').style.display = 'block';
  setFloorInfo(hallFloor + 'F · 走廊');
  if (hallFloor === 2) {
    log('2F 隔离层：找到同学，拿药，再回电梯。');
    if (state.flags && state.flags.q2fCleared && !state.flags.q2fLeft) {
      state.flags.q2fLeft = true;
      showToast('2F 隔离层完成');
      log('你带着 2F 的补给活着回到了电梯。');
      save();
    }
  }
  updateHUD();
  log('你从电梯出来。');
}
function elevatorSelect(n) {
  if (mode !== 'elevator' || elevatorMoving || n < 1 || n > 4) return;
  if (state.phase === 'normal' && n === 2) { log('2F 在维修，电梯不停。'); return; }
  if (n === elevatorFloor) {
    elevatorDoorsOpen = true;
    elevatorDoorTarget = 1;
    setFloorInfo('电梯 · ' + elevatorFloor + 'F');
    return;
  }
  elevatorMoving = true;
  elevatorDoorsOpen = false;
  elevatorDoorTarget = 0;
  sfx('creak');
  setFloorInfo('电梯 · 运行中');
  const startFloor = elevatorFloor;
  const dir = n > startFloor ? 1 : -1;
  let cur = startFloor;
  const timer = setInterval(() => {
    if (mode !== 'elevator') { clearInterval(timer); return; }
    cur += dir;
    elevatorFloor = cur;
    updateElevatorDisplay();
    if (cur === n) {
      clearInterval(timer);
      elevatorDoorsOpen = true;
      elevatorDoorTarget = 1;
      elevatorMoving = false;
      sfx('ding');
      setFloorInfo('电梯 · ' + elevatorFloor + 'F');
      log('电梯到了 ' + elevatorFloor + 'F。');
    }
  }, 380);
}
function elevatorInteract() {
  if (elevatorDoorsOpen && !elevatorMoving) exitElevator();
  else log('电梯运行中。');
}
function updateElevator(dt) {
  const speed = 1.9;
  const f = new THREE.Vector3(-Math.sin(elevatorPlayer.yaw), 0, -Math.cos(elevatorPlayer.yaw));
  const r = new THREE.Vector3(Math.cos(elevatorPlayer.yaw), 0, -Math.sin(elevatorPlayer.yaw));
  const m = new THREE.Vector3();
  if (keys.has('KeyW') || keys.has('ArrowUp')) m.add(f);
  if (keys.has('KeyS') || keys.has('ArrowDown')) m.sub(f);
  if (keys.has('KeyD') || keys.has('ArrowRight')) m.add(r);
  if (keys.has('KeyA') || keys.has('ArrowLeft')) m.sub(r);
  if (m.lengthSq() > 0.001) {
    m.normalize();
    elevatorCamera.position.x = Math.max(-0.9, Math.min(0.9, elevatorCamera.position.x + m.x * speed * dt));
    elevatorCamera.position.z = Math.max(-0.9, Math.min(0.9, elevatorCamera.position.z + m.z * speed * dt));
  }
  elevatorCamera.position.y = 1.55;
  elevatorCamera.rotation.set(elevatorPlayer.pitch, elevatorPlayer.yaw, 0, 'YXZ');
  const targetX = elevatorDoorsOpen ? 1.12 : 0.58;
  const k = Math.min(1, dt * 5);
  if (elevatorDoorL) elevatorDoorL.position.x += (-targetX - elevatorDoorL.position.x) * k;
  if (elevatorDoorR) elevatorDoorR.position.x += (targetX - elevatorDoorR.position.x) * k;
  if (elevatorMoving) $('prompt').textContent = '电梯运行中…';
  else if (elevatorDoorsOpen) $('prompt').textContent = '[1–4] 选层 · [E] 出门';
  else $('prompt').textContent = '[1–4] 选层';
  $('prompt').style.display = 'block';
}

// ---------------------------------------------------------------- hall logic// ---------------------------------------------------------------- hall logic
function setFloorInfo(text) {
  const e = $('floorInfo');
  e.style.display = 'block';
  e.textContent = text;
}
function hallNearest() {
  if (inCab) return { kind:'elevator' };
  const x = hallCamera.position.x, z = hallCamera.position.z;
  if (hallFloor === 1 && z < -0.45 && Math.hypot(x + 7.5, z + 0.9) < 0.95) return { kind:'room101' };
  if (hallFloor === 2 && Math.hypot(x + 7.5, z + 1.0) < 1.2) return { kind:'room201' };
  if (hallFloor === 2) {
    for (const a of hallActors) {
      if (a.userData.kind === 'classmate' && Math.hypot(x - a.position.x, z - a.position.z) < 1.6) return { kind:'classmate', actor:a };
    }
  }
  if (Math.hypot(x - 8.5, z) < 1.5) return { kind:'elevator' };
  if (hallFloor === 1 && x < -8.3 && Math.abs(z) < 1.0) return { kind:'exit' };
  let best = null, bd = 1.2;
  for (const side of [-1, 1]) {
    for (const dx of doorXs) {
      const d = Math.hypot(x - dx, z - side * 1.2);
      if (d < bd) { bd = d; best = { kind:'door' }; }
    }
  }
  return best;
}
function useMed() {
  if (!state || state.over) return;
  if (directCount('meds') <= 0) { log('没有药。'); return; }
  if (state.hp >= 100) { log('HP 已满。'); return; }
  removeItem('meds', 1);
  state.hp = Math.min(100, state.hp + 30);
  save(); updateHUD();
  log('你用了药，HP +30。');
}
function showHitmark() {
  const h = $('hitmark');
  if (!h) return;
  h.classList.add('on');
  clearTimeout(hitmarkTimer);
  hitmarkTimer = setTimeout(() => h.classList.remove('on'), 350);
}
function cloneSkinned(source) {
  const sourceLookup = new Map();
  const cloneLookup = new Map();
  const clone = source.clone();
  const parallel = (a, b) => { sourceLookup.set(b, a); cloneLookup.set(a, b); for (let i = 0; i < a.children.length; i++) parallel(a.children[i], b.children[i]); };
  parallel(source, clone);
  clone.traverse(node => {
    if (!node.isSkinnedMesh) return;
    const src = sourceLookup.get(node);
    node.skeleton = src.skeleton.clone();
    node.bindMatrix.copy(src.bindMatrix);
    node.skeleton.bones = src.skeleton.bones.map(b => cloneLookup.get(b) || b);
    node.bind(node.skeleton, node.bindMatrix);
  });
  return clone;
}
function playZombieAnim(u, name, once = false) {
  if (!u || !u.mixer || !u.actions || !u.actions[name]) return;
  if (u.animName === name) return;
  const next = u.actions[name];
  u.animName = name;
  if (u.currentAction && u.currentAction !== next) u.currentAction.fadeOut(0.12);
  next.reset();
  next.setLoop(once ? THREE.LoopOnce : THREE.LoopRepeat, once ? 1 : Infinity);
  next.clampWhenFinished = once;
  next.fadeIn(0.12).play();
  u.currentAction = next;
}
function dressZombie(a) {
  if (!a || a.userData.kind !== 'zombie' || a.userData.zombieModel) return;
  if (!zombieProto) { if (!pendingZombieDress.includes(a)) pendingZombieDress.push(a); return; }
  a.traverse(o => { if (o.isMesh) o.visible = false; });
  const model = cloneSkinned(zombieProto);
  model.position.set(0, 0, 0);
  const variant = a.userData.variant || 'normal';
  model.scale.setScalar(variant === 'fast' ? 0.86 : variant === 'brute' ? 1.06 : 0.95);
  model.traverse(o => {
    if (!o.isMesh) return;
    o.material = o.material.clone();
    if (variant === 'fast') o.material.color.setHex(0xffd0c0);
    else if (variant === 'brute') o.material.color.setHex(0xc8b8a0);
  });
  a.add(model);
  const mixer = new THREE.AnimationMixer(model);
  const actions = {};
  for (const clip of zombieClips) actions[clip.name] = mixer.clipAction(clip);
  a.userData.mixer = mixer; a.userData.actions = actions; a.userData.zombieModel = model;
  a.userData.animName = ''; a.userData.currentAction = null;
  mixer.timeScale = variant === 'brute' ? 0.8 : (variant === 'fast' ? 1.15 : 1);
  if (a.userData.dead) { a.rotation.z = 0; playZombieAnim(a.userData, 'Death', true); }
  else playZombieAnim(a.userData, 'Idle');
}
function spawn1FZombies() {
  if (!state || state.flags && state.flags.f1Zombies && hallZombies1F.length) return;
  state.flags = state.flags || {};
  state.flags.f1Zombies = true;
  if (hallZombies1F.length) return;
  const a = makeActor(3.6, 0.25, 'zombie', '感染者', 0x5a4a3a, 1); a.userData.speed = 1.15;
  const b = makeActor(1.8, -0.35, 'zombie', '感染者', 0x4a5a3a, 1); b.userData.speed = 1.0;
  dressZombie(a); dressZombie(b);
  save();
}
function saveZombieState() {
  if (!state) return;
  state.flags = state.flags || {};
  state.flags.zombieStates = hallZombies.map(z => ({ hp: Math.max(0, z.userData.hp), dead: !!z.userData.dead }));
  state.flags.zombieStates1F = hallZombies1F.map(z => ({ hp: Math.max(0, z.userData.hp), dead: !!z.userData.dead }));
  save();
}
function applyZombieState() {
  if (!state || !state.flags) return;
  const applyList = (list, saved) => { if (!saved) return; list.forEach((z, i) => {
    const d = saved[i]; if (!d) return; z.userData.hp = d.hp; z.userData.dead = !!d.dead;
    if (d.dead) { if (z.userData.mixer) { z.rotation.z = 0; playZombieAnim(z.userData, 'Death', true); } else z.rotation.z = Math.PI / 2; if (z.userData.label) z.userData.label.visible = false; }
  }); };
  applyList(hallZombies, state.flags.zombieStates);
  applyList(hallZombies1F, state.flags.zombieStates1F);
}
function applyZombieStateLegacy() {
  hallZombies.forEach((z, i) => {
    const d = state.flags.zombieStates[i];
    if (!d) return;
    z.userData.hp = d.hp;
    z.userData.dead = !!d.dead;
    if (d.dead) {
      z.rotation.z = Math.PI / 2;
      if (z.userData.label) z.userData.label.visible = false;
    }
  });
}
function syncActorState() {
  if (!state || !state.flags) return;
  for (const a of hallActors) {
    if (a.userData.kind !== 'classmate') continue;
    if ((a.userData.name === '小林' && state.flags.talkedLin) || (a.userData.name === '阿哲' && state.flags.talkedZhe)) a.userData.talked = true;
  }
  applyZombieState();
}
function playerAttack() {
  if (mode !== 'hall' || (hallFloor !== 1 && hallFloor !== 2) || state.over) return;
  if (weaponSwing > 0.06) return;
  if (state.stamina < 10) { log('体力不够，挥不动钢管。'); return; }
  state.stamina = Math.max(0, state.stamina - 10);
  weaponSwing = 0.28;
  hitShake = Math.max(hitShake, 0.10);
  const dir = new THREE.Vector3();
  hallCamera.getWorldDirection(dir); dir.y = 0; dir.normalize();
  let best = null, bd = 2.2;
  const targets = hallFloor === 1 ? hallZombies1F : hallZombies;
  for (const z of targets) {
    if (z.userData.dead) continue;
    const dx = z.position.x - hallCamera.position.x;
    const dz = z.position.z - hallCamera.position.z;
    const d = Math.hypot(dx, dz) || 1;
    const dot = (dx * dir.x + dz * dir.z) / d;
    if (d < bd && dot > 0.1) { bd = d; best = z; }
  }
  if (!best) { sfx('swing'); log('你挥空了。'); return; }
  best.userData.hp -= 45;
  best.userData.stagger = 0.45;
  best.userData.windup = 0;
  best.userData.attackCd = Math.max(best.userData.attackCd, 0.5);
  const kx = best.position.x - hallCamera.position.x;
  const kz = best.position.z - hallCamera.position.z;
  const kd = Math.hypot(kx, kz) || 1;
  best.position.x = Math.max(-8.3, Math.min(8.3, best.position.x + kx / kd * 0.45));
  best.position.z = Math.max(-1.05, Math.min(1.05, best.position.z + kz / kd * 0.45));
  sfx('hit');
  updateHUD();
  saveZombieState();
  showHitmark();
  if (best.userData.hp <= 0) {
    best.userData.dead = true;
    if (best.userData.label) best.userData.label.visible = false;
    log('感染者倒下了。');
  } else {
    log('你打中了感染者。它还在动。');
  }
}
function playerDodge() {
  if (mode !== 'hall' || state.over || dodgeCd > 0) return;
  if (state.stamina < 20) { log('体力不够，后撤不了。'); return; }
  const f = new THREE.Vector3(); hallCamera.getWorldDirection(f); f.y = 0;
  if (f.lengthSq() < 1e-6) f.set(0, 0, -1); f.normalize();
  const nx = Math.max(-8.6, Math.min(9.7, hallCamera.position.x - f.x * 1.5));
  const nz = Math.max(-1.05, Math.min(1.05, hallCamera.position.z - f.z * 1.5));
  if (!hallBlocked(nx, hallCamera.position.z)) hallCamera.position.x = nx;
  if (!hallBlocked(hallCamera.position.x, nz)) hallCamera.position.z = nz;
  state.stamina = Math.max(0, state.stamina - 20);
  dodgeCd = 0.9; hitShake = Math.max(hitShake, 0.25);
  sfx('step'); updateHUD(); log('你向后撤了一步。');
}
function updateActors(dt) {
  weaponSwing = Math.max(0, weaponSwing - dt);
  hallWeapon.rotation.x = 0.1 - weaponSwing * 2.2;
  if (state.over || (hallFloor !== 1 && hallFloor !== 2)) return;
  const floorY = (hallFloor - 1) * HALL_FLOOR_H;
  for (const a of hallActors) {
    const u = a.userData;
    if ((u.floor || 2) !== hallFloor) continue;
    if (u.freeze) continue;
    if (u.mixer) u.mixer.update(dt);
    if (u.label) u.label.position.set(a.position.x, floorY + 2.15, a.position.z);
    if (u.kind === 'zombie') {
      if (u.dead) {
        if (u.mixer) playZombieAnim(u, 'Death', true);
        else a.rotation.z = Math.min(Math.PI / 2, a.rotation.z + dt * 3);
        continue;
      }
      u.attackCd = Math.max(0, u.attackCd - dt);
      u.stagger = Math.max(0, u.stagger - dt);
      const dx = hallCamera.position.x - a.position.x;
      const dz = hallCamera.position.z - a.position.z;
      const dist = Math.hypot(dx, dz) || 1;
      u.growlCd = Math.max(0, (u.growlCd || 0) - dt);
      if (u.growlCd <= 0 && dist < 7) { u.growlCd = 3.5 + Math.random() * 2; sfx('growl'); }
      if (u.stagger > 0) {
        if (u.mixer) playZombieAnim(u, 'Hit', true);
        a.rotation.z = 0.22;
        continue;
      }
      a.rotation.z = 0;
      if (u.windup > 0) {
        if (u.mixer) playZombieAnim(u, 'Attack', true);
        u.windup -= dt;
        u.armL.rotation.x = -2.0;
        u.armR.rotation.x = -2.0;
        if (u.windup <= 0) {
          u.windup = 0;
          const dx2 = hallCamera.position.x - a.position.x;
          const dz2 = hallCamera.position.z - a.position.z;
          const dist2 = Math.hypot(dx2, dz2) || 1;
          u.armL.rotation.x = -1.2;
          u.armR.rotation.x = -1.2;
          if (dist2 < 1.5 && !state.over) {
            const dmg = u.dmg || 8;
            state.hp -= dmg;
            hitShake = Math.max(hitShake, 0.35);
            sfx('hurt');
            flash(); updateHUD();
            log('感染者抓中了你，HP -' + dmg + '。');
            if (state.hp <= 0) { state.hp = 0; updateHUD(); end(false, '你被感染者按倒在 2F 走廊。'); return; }
          }
        }
        continue;
      }
      const sprint = keys.has('ShiftLeft') || keys.has('ShiftRight');
      const notice = dist < 7 || (sprint && dist < 10);
      if (u.mixer) playZombieAnim(u, notice ? (u.variant === 'fast' ? 'Run' : 'Walk') : 'Walk');
      if (notice) {
        if (dist > 1.0) {
          a.position.x = Math.max(-8.3, Math.min(8.3, a.position.x + dx / dist * (u.speed || 1.25) * dt));
          a.position.z = Math.max(-1.05, Math.min(1.05, a.position.z + dz / dist * (u.speed || 1.25) * dt));
        }
        a.rotation.y = Math.atan2(dx, dz);
        const sw = Math.sin(performance.now() / 120) * 0.45;
        u.legL.rotation.x = sw; u.legR.rotation.x = -sw;
        u.armL.rotation.x = -1.2 + sw * 0.3; u.armR.rotation.x = -1.2 - sw * 0.3;
      } else {
        a.position.x += u.patrolDir * 0.45 * dt;
        if (a.position.x > u.homeX + 2) u.patrolDir = -1;
        if (a.position.x < u.homeX - 2) u.patrolDir = 1;
        a.rotation.y = u.patrolDir > 0 ? Math.PI / 2 : -Math.PI / 2;
        const sw = Math.sin(performance.now() / 180) * 0.35;
        u.legL.rotation.x = sw; u.legR.rotation.x = -sw;
        u.armL.rotation.x = -1.2 + sw * 0.2; u.armR.rotation.x = -1.2 - sw * 0.2;
      }
      if (dist < 1.25 && u.attackCd <= 0) {
        u.windup = 0.45;
        u.attackCd = 1.9;
        log('感染者抬起了手……');
      }
    } else {
      const follows = !!state.flags && ((u.name === '小林' && state.flags.linFollow) || (u.name === '阿哲' && state.flags.zheFollow));
      if (follows) {
        const dx = hallCamera.position.x - a.position.x;
        const dz = hallCamera.position.z - a.position.z;
        const dist = Math.hypot(dx, dz) || 1;
        if (dist > 1.6) {
          a.position.x = Math.max(-8.3, Math.min(8.3, a.position.x + dx / dist * 2.2 * dt));
          a.position.z = Math.max(-1.05, Math.min(1.05, a.position.z + dz / dist * 2.2 * dt));
          a.rotation.y = Math.atan2(dx, dz);
          const sw = Math.sin(performance.now() / 130) * 0.4;
          u.legL.rotation.x = sw; u.legR.rotation.x = -sw;
        } else {
          u.legL.rotation.x = 0; u.legR.rotation.x = 0;
        }
      }
      a.position.y = HALL_FLOOR_H + Math.sin(performance.now() / 700) * 0.012;
    }
  }
  if (!state.over && hallFloor === 2 && hallZombies.length && hallZombies.every(z => z.userData.dead) && !(state.flags || {}).q2fCleared) {
    state.flags = state.flags || {};
    state.flags.q2fCleared = true;
    state.hp = Math.min(100, state.hp + 15);
    grantItem('meds', 1);
    log('2F 的感染者清空了。你喘了口气：HP +15，药 +1。');
    showToast('2F 清空 · HP +15 · 药 +1');
    updateQuestUI(); save();
  }
}
function closeDialogue() {
  dialogueOpen = false;
  dialogueActor = null;
  dialogueMode = 'first';
  $('dialogue').style.display = 'none';
  if (mode === 'hall') {
    $('fptip').style.display = 'block';
    $('crosshair').style.display = 'block';
  }
  updateHUD();
}
function repeatIntro(a) {
  const name = a.userData.name;
  const rep = state.reputation || 0, fame = state.fame || 0;
  let awareness;
  if (fame >= GROUP_FAME && rep >= GROUP_REP) awareness = '楼里都在传：跟着你也许真能走成。';
  else if (fame >= 40) awareness = rep < 4 ? '你的名字传得很快，但大家还在观望。' : '你的名字传得很快，已经有人开始信你。';
  else if (fame >= 20) awareness = '有人开始打听你的名字。';
  else awareness = '还没什么人注意你。';
  let mood;
  if (rep < 0) mood = name + '明显往后退了半步。';
  else if (rep >= 5) mood = name + '看见你，神色松了一些。';
  else mood = name + '正靠在墙边。';
  return mood + '\n' + awareness;
}
function repeatButtons(a) {
  const name = a.userData.name;
  const f = state.flags || {};
  let h = '';
  if (name === '小林') {
    h += '<button data-dlg="info">学校现在怎么样？</button>';
    h += '<button data-dlg="help">能帮我一把吗？（口碑≥4）</button>';
    h += '<button data-dlg="word">帮我在楼里说句话（口碑≥4，每天一次）</button>';
    if (!f.linFollow) h += '<button data-dlg="follow">跟我一起走（口碑≥3）</button>';
  } else {
    h += '<button data-dlg="info">食堂后门还能进吗？</button>';
    h += '<button data-dlg="trade">用一份食物换电池</button>';
    h += '<button data-dlg="help">帮我给手电充电（名气≥30、口碑≥3）</button>';
    h += '<button data-dlg="word">帮我在楼里说句话（口碑≥4，每天一次）</button>';
    if (!f.zheFollow) h += '<button data-dlg="follow">跟我一起走（口碑≥4、名气≥20）</button>';
  }
  h += '<button data-dlg="leave">离开</button>';
  return h;
}
function renderRepeatDialogue(a, note) {
  $('dlgName').textContent = a.userData.name;
  $('dlgText').textContent = note || repeatIntro(a);
  $('dlgChoices').innerHTML = repeatButtons(a);
}
function chooseRepeatDialogue(a, act) {
  const name = a.userData.name;
  const f = state.flags = state.flags || {};
  const rep = state.reputation || 0, fame = state.fame || 0;
  if (act === 'leave') { closeDialogue(); return; }
  let note = '';
  if (act === 'info') {
    const fameTail = fame >= 40 ? ' 现在楼里都在传你的事。' : fame >= 20 ? ' 最近有人打听你。' : '';
    if (name === '小林') {
      note = rep < 0
        ? '小林往后退了半步：你的事我听说了。3F 别去，南门那边……你自己小心。'
        : '小林：3F 的灯还亮着，别上去。2F 的感染者清掉一些了。南门那边有船，但不是什么人都能上。' + fameTail;
    } else {
      note = rep < 0
        ? '阿哲低着头：食堂后门还能进，别走大路。别的……我不太敢跟你说。'
        : '阿哲：食堂后门还能进，但别走大路。3F 的灯还亮着，别上去。' + (state.day >= 3 ? '现在这层楼越来越不安全。' : '') + fameTail;
    }
  } else if (act === 'help') {
    if (name === '小林') {
      if (rep < 4) {
        note = '小林摇摇头：' + (fame >= 30 ? '你名气大，可我还不知道能不能信你。等大家真的信你再说。' : '我们还没熟到那份上。');
      } else if (f.linGiftDay !== undefined && state.day - f.linGiftDay < 2) {
        note = '小林：刚给过你了，我手里也只剩一点。过两天再说。';
      } else {
        const id = state.hp < 50 ? 'meds' : 'food';
        if (grantItem(id, 1)) {
          f.linGiftDay = state.day;
          note = '小林把' + (id === 'meds' ? '一盒药' : '一份食物') + '塞给你：我留着也没用，你比我更需要。';
          log('小林给了你' + (id === 'meds' ? '一盒药' : '一份食物') + '。');
        } else {
          note = '小林想塞给你点东西，但你的背包满了。';
        }
      }
    } else {
      if (fame < 30) note = '阿哲：你？我还真没听过你的名字。';
      else if (rep < 3) note = '阿哲：你名气不小，可我还不知道能不能信你。';
      else if (f.zheGiftDay !== undefined && state.day - f.zheGiftDay < 2) note = '阿哲：手电不是刚给你充过吗？过两天再说。';
      else {
        f.zheGiftDay = state.day;
        fpPlayer.battery = 100;
        fpPlayer.flash = true;
        note = '阿哲接过手电鼓捣了一会儿：好了，电量满了。';
        log('阿哲帮你把手电充满了。');
      }
    }
  } else if (act === 'word') {
    if (rep < 4) {
      note = name === '小林' ? '小林摇摇头：我在楼里说话也没人听。' : '阿哲摆摆手：谁听我的？';
    } else if (f.wordDay === state.day) {
      note = '今天已经帮你说过一次了。';
    } else {
      f.wordDay = state.day;
      changeStat('fame', 5, name + '替你在楼里说了句话');
      note = name === '小林'
        ? '小林点点头：我会跟他们说，你不是那种只顾自己的人。'
        : '阿哲咧嘴笑了笑：行，我帮你传。';
      log(name + '替你在楼里说了句话。');
    }
  } else if (act === 'follow') {
    if (name === '小林') {
      if (f.linFollow) note = '小林：我不是已经跟着你了吗？';
      else if (rep < 3) note = '小林：我们还没熟到能一起走的地步。';
      else {
        f.linFollow = true;
        changeStat('reputation', 1, '小林愿意跟着你');
        note = '小林把钥匙卡攥紧：好，我跟你走。';
        log('小林：我跟你走。');
      }
    } else {
      if (f.zheFollow) note = '阿哲：我不是已经跟着你了吗？';
      else if (fame < 20) note = '阿哲：你还没什么名气，我为什么要跟你走？';
      else if (rep < 4) note = '阿哲：你名气不小，可我还不敢把命交给你。';
      else {
        f.zheFollow = true;
        changeStat('reputation', 1, '阿哲愿意跟着你');
        note = '阿哲拎起手电：行，我跟你走。';
        log('阿哲：行，我跟你走。');
      }
    }
  } else if (act === 'trade' && name === '阿哲') {
    if (rep < 0) note = '阿哲往后缩了缩：你的事我听过。我不太敢跟你换东西。';
    else if (f.zheTradeDay === state.day) note = '阿哲：今天已经换过一次了。';
    else if (directCount('food') <= 0) note = '阿哲看了看你的包：你也没吃的可换。';
    else {
      removeItem('food', 1);
      fpPlayer.battery = 100;
      fpPlayer.flash = true;
      f.zheTradeDay = state.day;
      note = '阿哲用一块电池换了你的食物。手电电量已满。';
      log('阿哲用一块电池换了你的食物。手电电量已满。');
    }
  } else {
    note = '……';
  }
  save();
  renderRepeatDialogue(a, note);
}
function chooseDialogue(i) {
  const a = dialogueActor;
  if (!dialogueOpen || !a) return;
  if (dialogueMode === 'repeat') {
    let act = String(i);
    // 兼容旧测试钩子：重复对话里仍可用数字按当前按钮顺序选择。
    if (/^\d+$/.test(act)) {
      const btns = $('dlgChoices') ? Array.from($('dlgChoices').querySelectorAll('button')) : [];
      if (btns[Number(act)]) act = btns[Number(act)].dataset.dlg;
    }
    chooseRepeatDialogue(a, act);
    return;
  }
  const n = Number(i);
  const name = a.userData.name;
  a.userData.talked = true;
  state.flags = state.flags || {};
  if (name === '小林') {
    state.flags.talkedLin = true;
    state.flags.key201 = true;
    if (n === 0) {
      if (state.flags.linFollow) {
        log('小林：我不是已经跟着你了吗？');
      } else {
        state.flags.linFollow = true;
        changeStat('reputation', 2, '小林愿意跟着你');
        log('小林：我跟你走。这是 201 的钥匙卡。');
      }
    } else if (n === 2 && hasKeyItem('phone') && !(state.story && state.story.wechat)) {
      state.story = state.story || {};
      state.story.wechat = true;
      log('小林：她叫王雨桐，微信号是 wwwwyt070913。我推给你。她今天下午公开课应该会来。');
      showToast('已添加微信：王雨桐');
    } else if (n === 3 && state.story && state.story.phone && !state.story.portLeaked) {
      state.story.portLeaked = true;
      changeStat('fame', 15, '你把海港的船期告诉了小林');
      log('小林：……你为什么要告诉我？');
      showToast('海港消息已经暴露');
    } else {
      if (state.flags.linMedsGiven) log('小林：药已经给过你了，我手里也只剩这些。');
      else if (grantItem('meds', 1)) { state.flags.linMedsGiven = true; log('小林：药给你，我留在这里。201 的钥匙卡也拿去。药 +1。'); }
      else log('小林：药给你，但你的背包满了。');
    }
  } else {
    state.flags.talkedZhe = true;
    if (n === 0) {
      state.flags.canteenHint = true;
      log('阿哲：食堂后门还能进，但别走大路。');
    } else if (n === 1) {
      log('阿哲：3F 的灯还亮着，别上去。');
    } else if (n === 2 && directCount('food') > 0) {
      if (state.flags.zheTraded) log('阿哲：电池已经换给你了，我手里也就这一块。');
      else {
        removeItem('food', 1);
        fpPlayer.battery = 100;
        fpPlayer.flash = true;
        state.flags.zheTraded = true;
        state.flags.zheTradeDay = state.day;
        changeStat('reputation', 1, '你把食物换给了阿哲');
        log('阿哲用一块电池换了你的食物。手电电量已满。');
      }
    }
  }
  save();
  closeDialogue();
}
function openDialogue(a, mode = 'first') {
  if (!a || dialogueOpen) return;
  dialogueMode = mode === 'repeat' ? 'repeat' : 'first';
  dialogueOpen = true;
  dialogueActor = a;
  try { if (document.exitPointerLock) document.exitPointerLock(); } catch (e) {}
  $('dialogue').style.display = 'block';
  $('dlgName').textContent = a.userData.name;
  $('fptip').style.display = 'none';
  $('crosshair').style.display = 'none';
  $('prompt').style.display = 'none';
  if (dialogueMode === 'repeat') { renderRepeatDialogue(a); return; }
  if (a.userData.name === '小林') {
    const lead = hasKeyItem('phone') && !(state.story && state.story.wechat);
    $('dlgText').textContent = lead ? '你没事吧？你手里那部手机……锁屏壁纸上的人，我好像认识。' : '你没事吧？3F 有动静。我这里有盒药，你打算怎么办？';
    const portTell = state.story && state.story.phone && !state.story.portLeaked;
    $('dlgChoices').innerHTML = '<button data-dlg="0">跟我走</button><button data-dlg="1">把药给我，你留下</button>' + (lead ? '<button data-dlg="2">壁纸上的人是谁？</button>' : '') + (portTell ? '<button data-dlg="3">海港的事，我只告诉你</button>' : '');
  } else {
    state.flags = state.flags || {};
    $('dlgText').textContent = '食堂后门还能进，但别走大路。你要我带路吗？';
    $('dlgChoices').innerHTML = '<button data-dlg="0">带我去食堂后门</button><button data-dlg="1">3F 有什么？</button>' + (state.food > 0 ? '<button data-dlg="2">用一份食物换电池</button>' : '');
  }
}
function talkActor(a) {
  if (!a || a.userData.kind !== 'classmate') return;
  const f = state.flags || {};
  const name = a.userData.name;
  const phoneLead = name === '小林' && hasKeyItem('phone') && !(state.story && state.story.wechat);
  const portTell = name === '小林' && state.story && state.story.phone && !state.story.portLeaked;
  const talked = a.userData.talked || (name === '小林' && f.talkedLin) || (name === '阿哲' && f.talkedZhe);
  if (phoneLead || portTell || !talked) { openDialogue(a, 'first'); return; }
  openDialogue(a, 'repeat');
}
$('dlgChoices').addEventListener('click', (e) => {
  const b = e.target.closest('[data-dlg]');
  if (!b) return;
  chooseDialogue(b.dataset.dlg);
});

function openRoom201() {
  if (!state.flags) state.flags = {};
  if (!state.flags.key201) { log('201 门锁着：需要钥匙卡。'); return; }
  if (state.flags.room201Opened) { log('201 的补给已经拿过了。'); return; }
  state.flags.room201Opened = true;
  const gotMed = grantItem('meds', 1);
  const gotFood = grantItem('food', 1);
  room201Reader.color.setHex(0x4a8a5a);
  room201Reader.emissive.setHex(0x1a4a2a);
  room201Door.rotation.y = -1.2;
  save(); updateHUD();
  log('你用钥匙卡打开 201：' + (gotMed ? '药 +1，' : '药没装下，') + (gotFood ? '食物 +1。' : '食物没装下。'));
  showToast('201 补给');
}
function drawMinimap() {
  const c = $('minimap');
  if (!c) return;
  if (mode !== 'hall' || hallFloor !== 2) { c.style.display = 'none'; return; }
  c.style.display = 'block';
  const g = c.getContext('2d');
  g.clearRect(0, 0, 180, 70);
  g.fillStyle = '#0c1611'; g.fillRect(0, 0, 180, 70);
  g.strokeStyle = '#2a3a30'; g.strokeRect(2, 2, 176, 66);
  const mx = x => 90 + x * 7.2;
  const mz = z => 35 + z * 14;
  g.fillStyle = '#1a2a20'; g.fillRect(mx(-9), mz(-1.45), mx(9) - mx(-9), mz(1.45) - mz(-1.45));
  g.fillStyle = '#6a5a48';
  for (const dx of doorXs) {
    g.fillRect(mx(dx) - 2, mz(-1.45) - 2, 4, 3);
    g.fillRect(mx(dx) - 2, mz(1.45) - 1, 4, 3);
  }
  g.fillStyle = '#c8a050';
  g.fillRect(mx(-7.5) - 3, mz(-1.0) - 2, 6, 4);
  g.fillRect(mx(8.5) - 3, mz(0) - 3, 6, 6);
  for (const a of hallActors) {
    g.fillStyle = a.userData.kind === 'zombie' ? '#c84a3a' : '#7ab060';
    g.fillRect(mx(a.position.x) - 2, mz(a.position.z) - 2, 4, 4);
  }
  g.fillStyle = '#ffd050';
  g.fillRect(mx(hallCamera.position.x) - 2, mz(hallCamera.position.z) - 2, 4, 4);
  g.fillStyle = '#8ab890'; g.font = '10px monospace'; g.fillText('2F', 6, 13);
}
function updateHall(dt) {
  const sprinting = (keys.has('ShiftLeft') || keys.has('ShiftRight')) && state.stamina > 0;
  const speed = sprinting ? 4.2 : 2.5;
  state.stamina = sprinting ? Math.max(0, state.stamina - dt * 18) : Math.min(100, state.stamina + dt * 8);
  const f = new THREE.Vector3(-Math.sin(hallPlayer.yaw), 0, -Math.cos(hallPlayer.yaw));
  const r = new THREE.Vector3(Math.cos(hallPlayer.yaw), 0, -Math.sin(hallPlayer.yaw));
  const m = new THREE.Vector3();
  if (keys.has('KeyW') || keys.has('ArrowUp')) m.add(f);
  if (keys.has('KeyS') || keys.has('ArrowDown')) m.sub(f);
  if (keys.has('KeyD') || keys.has('ArrowRight')) m.add(r);
  if (keys.has('KeyA') || keys.has('ArrowLeft')) m.sub(r);
  const hallMoving = m.lengthSq() > 0.001;
  if (hallMoving) {
    m.normalize();
    const minX = inCab ? (hallElevOpen ? 8.8 : 9.2) : -8.6;
    const maxX = inCab ? 11.2 : 9.7;
    const nx = Math.max(minX, Math.min(maxX, hallCamera.position.x + m.x * speed * dt));
    const nz = Math.max(-1.05, Math.min(1.05, hallCamera.position.z + m.z * speed * dt));
    if (!hallBlocked(nx, hallCamera.position.z)) hallCamera.position.x = nx;
    if (!hallBlocked(hallCamera.position.x, nz)) hallCamera.position.z = nz;
    const stepLen = sprinting ? 0.95 : 0.72;
    hallStepPhase += speed * dt / stepLen;
    if (hallStepPhase >= 1) { hallStepPhase -= 1; sfx('step'); }
  }
  if (hallMoving) bobPhase = hallStepPhase * Math.PI * 2;
  hallCamera.position.y = (hallFloor - 1) * HALL_FLOOR_H + 1.55 + (hallMoving ? Math.sin(bobPhase) * 0.055 : 0);
  hallCamera.rotation.set(hallPlayer.pitch, hallPlayer.yaw, 0, 'YXZ');
  hallWeapon.visible = !state.over && (hallFloor === 2 || (hallFloor === 1 && hallZombies1F.length > 0));
  if (hallMoving) hallCamera.rotation.z += Math.sin(bobPhase * 0.5) * 0.012;
  dodgeCd = Math.max(0, dodgeCd - dt);
  hitShake = Math.max(0, hitShake - dt);
  if (hitShake > 0) {
    hallCamera.rotation.x += Math.sin(performance.now() / 22) * 0.02 * (hitShake / 0.35);
    hallCamera.rotation.z += Math.cos(performance.now() / 18) * 0.015 * (hitShake / 0.35);
  }
  for (const d of hallElevDoors) {
    const isOpen = hallElevOpen && d.f === hallFloor - 1;
    const target = isOpen ? 1.06 : 0.46;
    d.l.position.z += (-target - d.l.position.z) * Math.min(1, dt * 7);
    d.r.position.z += (target - d.r.position.z) * Math.min(1, dt * 7);
  }
  for (const fd of hallFacadeDoors) {
    if (fd.floor !== hallFloor - 1) continue;
    for (const d of fd.doors) {
      const target = d.sign * (hallElevOpen ? 0.86 : 0.29);
      d.obj.position.z += (target - d.obj.position.z) * Math.min(1, dt * 7);
    }
  }
  for (const sd of hallStageDoors) {
    if (sd.f !== hallFloor - 1) continue;
    const target = sd.side * (hallElevOpen ? 0.88 : 0.29);
    sd.mesh.position.z += (target - sd.mesh.position.z) * Math.min(1, dt * 8);
  }
  if (!inCab && hallElevOpen && !cabTraveling && hallCamera.position.x > 9.15 && Math.abs(hallCamera.position.z) < 1.05) {
    inCab = true; hallElevOpen = true;
    log('你走进了电梯。可以选层，也可以向后退出去。');
  }
  if (inCab && hallElevOpen && hallCamera.position.x < 9.05) {
    inCab = false; hallElevOpen = false;
    log('你走出了电梯。');
  }
  const dark = hallFloor === 2;
  hallAmbient.intensity = dark ? 0.46 : 1.5;
  for (let i = 0; i < hallLights.length; i++) hallLights[i].intensity = dark ? (i === 1 ? 0.28 : 0.14) : 3.4;
  for (let i = 0; i < hall2FPools.length; i++) hall2FPools[i].visible = dark;
  for (let i = 0; i < hall2FLights.length; i++) {
    const flick = i === 2 ? (0.82 + Math.sin(performance.now() / 90) * 0.12) : 1;
    hall2FLights[i].intensity = dark ? (i === 1 ? 5.4 : 3.4) * flick : 0;
  }
  if (fpPlayer.flash && fpPlayer.battery > 0) {
    fpPlayer.battery = Math.max(0, fpPlayer.battery - dt * 0.75);
    if (fpPlayer.battery <= 0) fpPlayer.flash = false;
  }
  const nearElev = hallCamera.position.x > 7.0;
  hallFlash.intensity = fpPlayer.flash ? (nearElev ? 1.5 : (hallFloor === 2 ? 2.6 : 9)) : 0;
  updateActors(dt);
  emergencyLight.intensity = hallFloor === 2 ? 1.1 + Math.sin(performance.now() / 170) * 0.45 : 0;
  if (questMarker.visible) {
    questMarker.rotation.y += dt * 2;
    questMarker.position.y = HALL_FLOOR_H + 2.35 + Math.sin(performance.now() / 500) * 0.07;
  }
  const n = hallNearest();
  if (n) {
    let fx = 0, fz = 0;
    if (n.kind === 'classmate') { fx = n.actor.position.x; fz = n.actor.position.z; }
    else if (n.kind === 'room201') { fx = -7.5; fz = -1.0; }
    else if (n.kind === 'elevator') { fx = 8.5; fz = 0; }
    else if (n.kind === 'exit') { fx = -8.6; fz = 0; }
    else { fx = hallCamera.position.x; fz = hallCamera.position.z; }
    hallFocus.visible = true;
    hallFocus.position.set(fx, HALL_FLOOR_H + 0.03, fz);
    $('crosshair').classList.add('active');
    $('prompt').style.display = 'block';
    if (n.kind === 'exit') $('prompt').textContent = '[E] 走出宿舍楼';
    else if (n.kind === 'elevator') $('prompt').textContent = inCab ? '[1-4 / 左键] 选层 · [E] 出去' : (hallElevPending ? '门关着 · 电梯正在下来…' : (cabTraveling ? '门关着 · 电梯运行中…' : (hallElevOpen ? '门开着 · [E] 走进电梯' : '门关着 · [E] 呼叫电梯')));
    else if (n.kind === 'classmate') $('prompt').textContent = '[E] 和 ' + n.actor.userData.name + ' 说话';
    else if (n.kind === 'room201') $('prompt').textContent = '[E] 201 门禁';
    else if (n.kind === 'room101') $('prompt').textContent = '[E] 进入 101 寝室';
    else $('prompt').textContent = '[E] 门锁着';
  } else { $('prompt').style.display = 'none'; hallFocus.visible = false; $('crosshair').classList.remove('active'); }
  updateQuestUI();
  drawMinimap();
}
function changeFloor(delta) {
  const nf = hallFloor + delta;
  if (nf < 1 || nf > HALL_FLOORS) { log(delta > 0 ? '已经是顶层。' : '已经是一楼。'); return; }
  hallFloor = nf;
  hallPlayer.yaw = -Math.PI / 2;
  hallPlayer.pitch = 0;
  hallCamera.position.set(-6, (hallFloor - 1) * HALL_FLOOR_H + 1.55, 0);
  setFloorInfo(hallFloor + 'F · 走廊');
  log('你' + (delta > 0 ? '上' : '下') + '到 ' + hallFloor + 'F。');
}
function cabSelect(n) {
  if (!inCab || cabTraveling || n < 1 || n > 4) return;
  if (state.phase === 'normal' && n === 2) { log('2F 在维修，电梯不停。'); return; }
  if (n === hallFloor) { hallElevOpen = true; return; }
  cabTraveling = true;
  hallElevOpen = false;
  sfx('creak');
  $('cabFade').classList.add('on');
  setTimeout(() => {
    hallFloor = n;
    elevatorFloor = n;
    hallCamera.position.set(10.3, (n - 1) * HALL_FLOOR_H + 1.55, 0);
    hallPlayer.pitch = 0;
    updateHUD();
  }, 650);
  setTimeout(() => {
    cabTraveling = false;
    hallElevOpen = true;
    $('cabFade').classList.remove('on');
    sfx('ding');
    setFloorInfo(n + 'F · 电梯已到');
    log('电梯到了 ' + n + 'F。');
  }, 1500);
}
function callElevator() {
  if (hallElevOpen || hallElevPending) return;
  hallElevPending = true;
  sfx('creak');
  showToast('电梯正在下来…');
  log('电梯正在下来……');
  setTimeout(() => {
    if (mode !== 'hall') { hallElevPending = false; return; }
    hallElevPending = false;
    hallElevOpen = true;
    sfx('ding');
    showToast('电梯到了 ' + hallFloor + 'F');
    log('电梯门打开了。');
    setFloorInfo(hallFloor + 'F · 电梯已到');
  }, 1400);
}
function hallInteract() {
  const n = hallNearest();
  if (!n) return;
  if (n.kind === 'exit') exitHall();
  else if (n.kind === 'elevator') {
    if (inCab) {
      if (cabTraveling) { log('电梯运行中。'); return; }
      inCab = false; hallElevOpen = true; hallCamera.position.x = 8.4;
      log('你走出了电梯。');
      return;
    }
    if (hallElevPending) { log('电梯正在下来……'); return; }
    if (hallElevOpen) { inCab = true; hallElevOpen = false; log('你走进了电梯。'); }
    else callElevator();
  }
  else if (n.kind === 'classmate') talkActor(n.actor);
  else if (n.kind === 'room201') openRoom201();
  else if (n.kind === 'room101') enterRoom();
  else log('门锁着。');
}
function enterHall() {
  if (!gameStarted || state.over) return;
  mode = 'hall';
  syncActorState();
  hallFloor = 1;
  hallPlayer.yaw = -Math.PI / 2;
  hallPlayer.pitch = 0;
  hallCamera.position.set(-6, 1.55, 0);
  hallCamera.rotation.set(0, hallPlayer.yaw, 0, 'YXZ');
  $('fptip').style.display = 'block';
  $('fptip').textContent = '点击画面锁定鼠标 · WASD 移动 · E 门/电梯 · 左键攻击 · H 用药';
  $('crosshair').style.display = 'block';
  $('prompt').style.display = 'none';
  setFloorInfo('1F · 宿舍楼走廊');
  $('fpinfo').style.display = 'block';
  try { const p = canvas.requestPointerLock && canvas.requestPointerLock(); if (p && p.catch) p.catch(() => {}); } catch (e) {}
  log('你进了宿舍楼。左右各 6 间寝室，尽头是楼梯。');
}
function exitHall() {
  mode = 'iso';
  try { if (document.exitPointerLock) document.exitPointerLock(); } catch (e) {}
  $('minimap').style.display = 'none';
  $('fptip').style.display = 'none';
  $('crosshair').style.display = 'none';
  $('floorInfo').style.display = 'none';
  $('fpinfo').style.display = 'none';
  $('prompt').style.display = 'none';
  placeCamera();
  log('你从宿舍楼出来。');
}
let roomPhase = 'before';
let roomSitting = false;
function setRoomPhase(p) {
  roomPhase = p;
  const after = p === 'after';
  roommateMeshes.forEach(m => { m.visible = !after; });
  roomAfter.visible = after;
  roomWindow.material.emissiveIntensity = after ? 0.08 : 1.2;
  roomWindow.material.color.setHex(after ? 0x1a2024 : 0x9fc8d8);
  roomWindow.material.emissive.setHex(after ? 0x1a2024 : 0x9fc8d8);
  fpAmbient.color.setHex(after ? 0x6a7a80 : 0xffe0c0);
  fpAmbient.intensity = after ? 0.26 : 1.10;
  fpCeil.intensity = after ? 0.20 : 2.4;
  fpFill.intensity = after ? 0.14 : 1.2;
  fpHemi.intensity = after ? 0.16 : 1.15;
  roomSun.intensity = after ? 0.04 : 1.0;
  coolFill.intensity = after ? 0.38 : 0;
  renderer.toneMappingExposure = after ? 0.86 : 1.0;
  fpLamp.material.emissiveIntensity = after ? 0.45 : 1.5;
  fpCrt.intensity = after ? 0.75 : 0.18;
  crtScreens.forEach(c => { c.mesh.material.map = after ? c.after : c.before; c.mesh.material.needsUpdate = true; });
  deskLamp.intensity = after ? 0.45 : 0.14;
  windowLight.intensity = after ? 0.05 : 1.5;
  roomLantern.intensity = after ? 0.38 : 0;
  fpPlayer.flash = false;
  fpFlash.intensity = 0;
  silhouette.visible = after;
  if ($('roomFx')) $('roomFx').style.display = after ? 'block' : 'none';
  roomSitting = false;
}
function toggleRoomSit() {
  roomSitting = !roomSitting;
  if (roomSitting) {
    fpCamera.position.set(0.9, 0.82, 1.75);
    fpPlayer.yaw = 0; fpPlayer.pitch = -0.08;
    log('你把自己裹进毯子里。房间很闷，只有 CRT 的电流声。');
  } else {
    fpCamera.position.set(0.9, 1.55, 1.05);
    log('你扶着床沿站起来。');
  }
}
let prologueActive = false;
let prologueTimer = 0;
function triggerDisaster() {
  if (!prologueActive) return;
  prologueActive = false;
  clearTimeout(prologueTimer);
  const c = $('cutscene');
  c.style.display = 'flex';
  c.className = '';
  $('cutDate').textContent = '11月15日 22:47 · 416 宿舍';
  $('cutText').textContent = '明天没课。\n先打两把，再睡。';
  $('cutSub').textContent = '暖气很足，窗外还有人在打球。';
  sfx('creak');
  setTimeout(() => {
    c.className = 'red';
    $('cutDate').textContent = '11月16日 03:17';
    $('cutText').textContent = '应急广播：生活区发生不明感染。\n请所有学生留在宿舍，锁好门窗。';
    $('cutSub').textContent = '不要开门。不要回应敲门声。';
    sfx('alarm');
  }, 1900);
  setTimeout(() => {
    c.className = 'dark';
    $('cutText').textContent = '';
    $('cutSub').textContent = '你把自己缩进床角。';
  }, 4200);
  setTimeout(() => {
    c.style.display = 'none';
    setRoomPhase('after');
    state.flags = state.flags || {};
    state.flags.aftermath = true;
    $('hud').style.display = '';
    $('phoneBtn').style.display = 'block';
    $('prologueBar').style.display = 'none';
    $('fptip').style.display = 'block';
    $('fptip').textContent = '点击画面锁定鼠标 · WASD 移动 · F 手电 · E 互动 · 门边 E 回走廊';
    updateHUD(); save();
    log('不知道过了多久。天亮了，走廊里有拖拽声。');
    showToast('DAY 1 · 08:00');
  }, 5400);
}
function startPrologue() {
  prologueActive = true;
  roomPhase = 'before';
  setRoomPhase('before');
  $('hud').style.display = 'none';
  $('phoneBtn').style.display = 'none';
  $('prologueBar').style.display = 'block';
  $('prologueBar').textContent = '11月15日 22:47 · 416 宿舍';
  $('fptip').style.display = 'block';
  $('fptip').textContent = '点击画面锁定鼠标 · 环顾宿舍 · E 结束这一晚';
  $('log').innerHTML = '';
  log('明天没课。室友还在打游戏。');
  clearTimeout(prologueTimer);
  prologueTimer = setTimeout(() => triggerDisaster(), 22000);
}
function enterRoom() {
  $('minimap').style.display = 'none';
  mode = 'fp';
  fpCamera.position.set(0, 1.55, 2.2);
  fpPlayer.yaw = 0; fpPlayer.pitch = 0; fpPlayer.flash = false;
  $('fptip').style.display = 'block';
  $('fptip').textContent = '点击画面锁定鼠标 · WASD 移动 · F 手电 · E 互动 · H 用药 · 门边 E 回走廊';
  $('crosshair').style.display = 'block';
  setFloorInfo('1F · 101 寝室');
  try { const p = canvas.requestPointerLock && canvas.requestPointerLock(); if (p && p.catch) p.catch(() => {}); } catch (e) {}
  setRoomPhase(roomPhase);
  log('你进了 101 寝室。书桌上有台电脑。');
}
function exitRoom() {
  mode = 'hall';
  syncActorState();
  hallFloor = 1;
  hallPlayer.yaw = -Math.PI / 2;
  hallPlayer.pitch = 0;
  hallCamera.position.set(-7.5, 1.55, -0.8);
  hallCamera.rotation.set(0, hallPlayer.yaw, 0, 'YXZ');
  $('fptip').style.display = 'block';
  $('fptip').textContent = '点击画面锁定鼠标 · WASD 移动 · E 门/电梯 · 左键攻击 · H 用药';
  $('crosshair').style.display = 'block';
  setFloorInfo('1F · 走廊');
  log('你回到走廊。');
}

// ---------------------------------------------------------------- load model
const loading = $('loading');
const overlay = $('overlay');
const loader = new GLTFLoader();
window.__READY__ = false;

loader.load('../exports/campus.glb?v=road1', (gltf) => {
  const model = gltf.scene;
  model.traverse((o) => {
    if (!o.isMesh) return;
    if (o.name === 'SHADOW' || o.name.indexOf('FX_Mist') === 0) { o.visible = false; return; }
    o.castShadow = true; o.receiveShadow = true;
    const mats = Array.isArray(o.material) ? o.material : [o.material];
    for (const m of mats) {
      if (!m) continue;
      if (m.map) m.map.anisotropy = 1;
      // glTF BLEND foliage (grass cards / leaves) -> stable alpha cutout
      if (m.transparent) {
        m.transparent = false;
        m.alphaTest = 0.32;
        m.depthWrite = true;
        m.needsUpdate = true;
      }
      // flat ground overlays are very close; bias them to kill z-fighting
      if (['MAT_Road', 'MAT_Lane', 'MAT_Sidewalk', 'MAT_Grass', 'MAT_GrassD', 'MAT_Water'].includes(m.name)) {
        m.polygonOffset = true;
        m.polygonOffsetFactor = -1;
        m.polygonOffsetUnits = -1;
        m.needsUpdate = true;
      }
    }
  });
  scene.add(model);

  // Blender room kit: replace code chairs with the modeled GLB chair
  const roomKitLoader = new GLTFLoader();
  roomKitLoader.load('../assets/room_kit.glb?v=tex2', (kitGltf) => {
    const kit = kitGltf.scene;
    const chairProto = kit.getObjectByName('CHAIR');
    if (!chairProto) { console.warn('room kit: CHAIR missing'); return; }
    codeChairGroups.forEach(g => { g.visible = false; });
    const positions = [[-2.55,-1.6,0.12],[-2.55,-0.2,-0.08],[-2.55,1.1,0.16],[-2.55,2.2,-0.05]];
    for (const [x,z,rot] of positions) {
      const c = chairProto.clone(true);
      c.position.set(x, 0, z);
      c.rotation.y = rot;
      fpScene.add(c);
    }
    console.log('room kit loaded: GLB chairs');
    const crtProto = kit.getObjectByName('CRT');
    if (crtProto) {
      // hide the old code-built monitor, then place the modeled CRT on the desk
      fpScene.traverse(o => {
        if (!o.isMesh) return;
        if (Math.abs(o.position.x + 3.22) < 0.02 && Math.abs(o.position.z + 1.05) < 0.02) o.visible = false;
      });
      const crt = crtProto.clone(true);
      crt.position.set(-3.05, 0.78, -1.05);
      fpScene.add(crt);
      console.log('room kit loaded: GLB CRT');
    }
    const deskProto = kit.getObjectByName('DESK');
    if (deskProto) {
      // hide the old long desk top; the Blender desk replaces it in 3 segments
      fpScene.traverse(o => {
        if (!o.isMesh) return;
        if (Math.abs(o.position.x + 3.25) < 0.02 && Math.abs(o.position.y - 0.78) < 0.02 && Math.abs(o.position.z) < 0.02) o.visible = false;
      });
      for (const z of [-1.7, 0, 1.7]) {
        const d = deskProto.clone(true);
        d.position.set(-3.26, 0.03, z);
        d.rotation.y = Math.PI / 2;
        fpScene.add(d);
      }
      console.log('room kit loaded: GLB desk x3');
    }
  }, undefined, (err) => console.warn('room kit failed', err));

  // Blender high-poly elevator cab, one per floor
  const cabLoader = new GLTFLoader();
  cabLoader.load('../assets/elevator_kit.glb?v=cab2', (cabGltf) => {
    const cabProto = cabGltf.scene.getObjectByName('CAB') || cabGltf.scene;
    const facProto = cabGltf.scene.getObjectByName('FACADE');
    const wp = new THREE.Vector3();
    hallScene.traverse(o => {
      if (!o.isMesh) return;
      o.getWorldPosition(wp);
      if (wp.x > 9.18 && wp.x < 11.5 && Math.abs(wp.z) < 1.2) o.visible = false;
      if (!o.userData.keep && wp.x > 8.9 && wp.x < 9.26 && Math.abs(wp.z) < 1.25) o.visible = false;
    });
    for (let f = 0; f < HALL_FLOORS; f++) {
      const c = cabProto.clone(true);
      c.position.set(10.35, f * HALL_FLOOR_H, 0);
      c.traverse(o => { if (o.isMesh && /cab_front/.test(o.name)) o.visible = false; });
      hallScene.add(c);
      if (facProto) {
        const fac = facProto.clone(true);
        fac.position.set(9.15, f * HALL_FLOOR_H, 0);
        hallScene.add(fac);
        const doors = [];
        fac.traverse(o => {
          if (o.isMesh && /DOOR_[LR]_panel/.test(o.name)) {
            o.material = o.material.clone();
            o.material.color.setHex(0x6f7476);
            o.material.metalness = 0.18;
            o.material.roughness = 0.72;
          }
          if (o.name === 'DOOR_L' || o.name === 'DOOR_R') doors.push({ obj:o, sign: Math.sign(o.position.z) || 1 });
        });
        hallFacadeDoors.push({ floor:f, doors });
      }
    }
    console.log('elevator kit loaded');
  }, undefined, (err) => console.warn('elevator kit failed', err));

  // low-poly zombie reference
  const zombieLoader = new GLTFLoader();
  zombieLoader.load('../assets/zombie_kit.glb?v=2', (zg) => {
    zombieProto = zg.scene;
    zombieClips = zg.animations || [];
    console.log('zombie kit loaded', zombieClips.map(c => c.name).join(','));
    pendingZombieDress.splice(0).forEach(dressZombie);
    hallZombies.forEach(dressZombie);
  }, undefined, (err) => console.warn('zombie kit failed', err));

  // POIs
  for (const p of POI_DEFS) {
    const color = p.color;
    const ringGeo = new THREE.RingGeometry(0.9, 1.15, 28);
    const ringMat = new THREE.MeshBasicMaterial({ color, transparent:true, opacity:0.85, side:THREE.DoubleSide });
    const r = new THREE.Mesh(ringGeo, ringMat);
    r.rotation.x = -Math.PI/2; r.position.set(p.x, 0.22, p.z); scene.add(r);
    const pole = new THREE.Mesh(new THREE.CylinderGeometry(0.06,0.06,2.2,6), new THREE.MeshBasicMaterial({ color }));
    pole.position.set(p.x, 1.3, p.z); scene.add(pole);
    const label = makeLabel(p.name, '#243234');
    label.position.set(p.x, 2.9, p.z); scene.add(label);
    p._ring = r;
  }

  player = makePlayer();
  player.position.set(0, 0.16, 14);
  scene.add(player);
  ring = new THREE.Mesh(new THREE.RingGeometry(0.46,0.62,28), new THREE.MeshBasicMaterial({ color:0xffd050, transparent:true, opacity:0.9, side:THREE.DoubleSide }));
  ring.rotation.x = -Math.PI/2; ring.position.y = 0.2; scene.add(ring);
  blob = new THREE.Mesh(new THREE.CircleGeometry(0.55,24), new THREE.MeshBasicMaterial({ color:0x000000, transparent:true, opacity:0.22, depthWrite:false }));
  blob.rotation.x = -Math.PI/2; blob.position.y = 0.17; scene.add(blob);

  placeCamera();

  window.__READY__ = true;
  loading.remove();
  overlay.style.display = 'flex';
  const saved = load();
  $('continue').disabled = !saved || saved.over;
  if (saved) { $('continue').textContent = '继续（DAY ' + dayOf(saved.slot) + ' ' + clockOf(saved.slot) + '）'; }
}, undefined, (err) => {
  loading.textContent = '模型加载失败：' + (err && err.message ? err.message : err);
});

function updateUnlockDots() {
  const dots = $('unlockDots');
  if (!dots) return;
  const kids = dots.querySelectorAll('i');
  kids.forEach((k, i) => k.classList.toggle('on', i < unlockBuffer.length));
}
function openUnlock() {
  if (!state || !hasKeyItem('phone')) { log('你还没有那部手机。'); return; }
  if (bagOpen) toggleBag(false);
  unlockActive = true; unlockBuffer = '';
  const u = $('unlock');
  u.classList.add('on');
  $('unlockMsg').textContent = '';
  const clue = $('unlockClue');
  if (state.story && state.story.phone) clue.innerHTML = '已解锁。';
  else if (phoneCanSolve()) clue.innerHTML = '微信号里有 <b>0913</b>……倒过来试试？';
  else if (state.story && state.story.classAttended) clue.innerHTML = '你还没问到她的微信。先去问问小林。';
  else clue.innerHTML = '锁屏需要 4 位密码。还没头绪。';
  const un = $('unlockNotify');
  if (un) { un.style.display = (state.story && state.story.message) ? 'block' : 'none'; const ut = $('unlockNotifyText'); if (ut) ut.textContent = phoneNotifyText(); }
  updateUnlockDots();
}
function hideUnlock() {
  unlockActive = false;
  const u = $('unlock'); if (u) u.classList.remove('on');
}
function pressUnlock(key) {
  if (!unlockActive) return;
  if (key === 'clear') { unlockBuffer = ''; $('unlockMsg').textContent = ''; }
  else if (key === 'del') { unlockBuffer = unlockBuffer.slice(0, -1); $('unlockMsg').textContent = ''; }
  else if (key === 'ok') { submitUnlock(); return; }
  else if (/^[0-9]$/.test(key) && unlockBuffer.length < 4) {
    unlockBuffer += key; $('unlockMsg').textContent = '';
  }
  updateUnlockDots();
  if (unlockBuffer.length === 4) setTimeout(() => { if (unlockActive && unlockBuffer.length === 4 && $('unlockMsg').textContent !== '密码错误') submitUnlock(); }, 180);
}
function submitUnlock() {
  if (!unlockActive) return;
  if (!phoneCanSolve()) {
    $('unlockMsg').textContent = (state.story && state.story.classAttended) ? '还没问到她的微信。' : '锁屏没有反应。还没有头绪。';
    unlockBuffer = ''; updateUnlockDots(); sfx('hurt');
    return;
  }
  if (unlockBuffer !== MISSING.password) {
    $('unlockMsg').textContent = '密码错误';
    unlockBuffer = '';
    updateUnlockDots();
    sfx('hurt');
    return;
  }
  unlockBuffer = '';
  updateUnlockDots();
  hideUnlock();
  state.story = state.story || {};
  state.story.phone = true; state.story.portPass = true;
  showPhoneNotify();
  showToast('船期：DAY 15 · 20:00，南门接驳');
  save();
  const c = $('cutscene');
  c.style.display = 'flex'; c.className = '';
  $('cutDate').textContent = '车站监控 · 00:48';
  $('cutText').textContent = '视频里，站前广场被黄色隔离带围住。广播在循环：\n48 小时后全城封锁，列车可能成为感染源。';
  $('cutSub').textContent = '拍摄者最后把镜头转向学校：“别去车站。回学校，等天亮。”';
  sfx('phone');
  setTimeout(() => {
    c.style.display = 'none';
    state.story.video = true;
    state.story.countdown = true;
    updateHUD(); save();
    log('视频里是车站：48 小时后全城封锁。车可能已经不安全了。');
  }, 5200);
}
function renderStation() {
  const b = $('stationBody');
  if (!b) return;
  const sub = $('stationSub');
  const slot = state.slot;
  let html = '';
  if (stationStage === 'gate') {
    sub.textContent = '校门 · 车站方向';
    html = `<p>校门只出不进。车站离学校四十多分钟，站前广场已经排起长队。</p>
      <p class="station-note">手机里的录像说：48 小时后全城封锁，列车可能成为感染源。</p>`;
    b.innerHTML = html + stationButtons([['goStation','去车站（步行约 40 分钟）'],['close','回学校']]);
    return;
  }
  if (stationStage === 'hall') {
    sub.textContent = '站前广场 · 售票厅 · 站台';
    html = `<p>${stationMsg || '站前广场挤满了拖着行李的人。广播在循环播放停运通知。'}</p>`;
    b.innerHTML = html + stationButtons([['platform','去站台'],['ticket','去售票厅'],['close','回学校']]);
    return;
  }
  if (stationStage === 'ticket') {
    sub.textContent = '售票厅';
    html = `<p>售票窗口只出不进。玻璃后的人说：今天的票早就没了，明天也不一定有。</p>
      <p>墙上贴着通知：<b>接上级通知，本站实行只出不进管理。</b></p>`;
    b.innerHTML = html + stationButtons([['hall','回站前广场'],['close','回学校']]);
    return;
  }
  if (stationStage === 'platform') {
    sub.textContent = '站台 · 南下列车';
    if (state.phase !== 'normal') {
      html = `<p>站台已经空了。最后一班车在 48 小时前开走，铁轨上只剩风。</p>`;
      b.innerHTML = html + stationButtons([['close','离开车站']]);
      return;
    }
    if (slot < 4) {
      html = `<p>一列南下列车停在站台，车灯还亮着。广播说：<b>24:00 发车，之后本站封闭。</b></p>
        <p>现在上车，你能在爆发前离开。但学校里的室友、手机里的录像、还有那 48 小时，都会被你留在身后。</p>`;
      b.innerHTML = html + stationButtons([['board','上车，提前离开'],['wait','在站台等一等（推进 6 小时）'],['hall','回站前广场']]);
    } else if (slot < 8) {
      html = `<p>最后一班车的车门还开着。车厢里很安静，安静得不正常。</p>
        <p>列车员站在门边，口罩上方的眼睛一直看着你：<b>“走不走？”</b></p>
        <p class="station-warn">48 小时已经过半。没人知道这列车会在哪一站出事。</p>`;
      b.innerHTML = html + stationButtons([['board','上车（高风险）','danger'],['wait','再等一班（推进 6 小时）'],['hall','回站前广场']]);
    } else {
      html = `<p>站台已经空了。</p>`;
      b.innerHTML = html + stationButtons([['close','离开车站']]);
    }
    return;
  }
  b.innerHTML = '<p>车站空着。</p>' + stationButtons([['close','离开车站']]);
}
function stationButtons(rows) {
  return '<div class="station-btns">' + rows.map(r =>
    `<button class="station-btn ${r[2] || ''}" data-sact="${r[0]}">${r[1]}</button>`
  ).join('') + '</div>';
}
function openStation(stage = 'gate') {
  stationStage = stage;
  stationMsg = '';
  stationOpen = true;
  $('station').classList.add('on');
  document.exitPointerLock && document.exitPointerLock();
  renderStation();
}
function closeStation() {
  stationOpen = false;
  const el = $('station'); if (el) el.classList.remove('on');
}
function stationAct(act) {
  if (act === 'close') { closeStation(); log('你离开了车站。'); return; }
  if (act === 'goStation') { stationStage = 'hall'; stationMsg = ''; renderStation(); return; }
  if (act === 'hall') { stationStage = 'hall'; stationMsg = ''; renderStation(); return; }
  if (act === 'ticket') { stationStage = 'ticket'; renderStation(); return; }
  if (act === 'platform') { stationStage = 'platform'; renderStation(); return; }
  if (act === 'wait') {
    closeStation();
    advance('你在站台上等下一班车。时间又过去了 6 小时。');
    return;
  }
  if (act === 'board') {
    closeStation();
    if (state.phase === 'normal' && state.slot < 4) {
      end(true, '你赶在 24 小时前上了南下列车。车开动时，学校在窗外越来越小。你活下来了，但不知道后来发生了什么。');
    } else {
      end(false, '列车驶入隧道后，车厢里有人开始咳血。灯一盏盏灭掉。你没能在车上撑到下一站。');
    }
    return;
  }
}
function clearPhoneEvent() {
  if (phoneEvent) {
    if (phoneEvent.student && phoneEvent.student.parent) phoneEvent.student.parent.remove(phoneEvent.student);
    if (phoneEvent.ex && phoneEvent.ex.parent) phoneEvent.ex.parent.remove(phoneEvent.ex);
    phoneEvent = null;
  }
  if (phoneDrop) {
    if (phoneDrop.group && phoneDrop.group.parent) phoneDrop.group.parent.remove(phoneDrop.group);
    phoneDrop = null;
  }
  if (southCar) southCar.visible = false;
  eventFocus = null;
}
function makeExclaim() {
  const c = document.createElement('canvas'); c.width = 64; c.height = 64;
  const g = c.getContext('2d');
  g.fillStyle = '#ffd050'; g.beginPath(); g.arc(32,32,28,0,Math.PI*2); g.fill();
  g.fillStyle = '#a82820'; g.font = 'bold 50px Arial'; g.textAlign = 'center'; g.textBaseline = 'middle'; g.fillText('!',32,35);
  const tex = new THREE.CanvasTexture(c);
  const sp = new THREE.Sprite(new THREE.SpriteMaterial({ map:tex, transparent:true, depthTest:false }));
  sp.scale.set(1.35,1.35,1);
  return sp;
}
function getSouthCar() {
  if (southCar) return southCar;
  const g = new THREE.Group();
  const paint = new THREE.MeshStandardMaterial({ color:0x2f3a40, roughness:0.5, metalness:0.3 });
  const body = new THREE.Mesh(new THREE.BoxGeometry(4.2, 0.82, 1.8), paint); body.position.y = 0.78; g.add(body);
  const cab = new THREE.Mesh(new THREE.BoxGeometry(2.2, 0.68, 1.62), new THREE.MeshStandardMaterial({ color:0x1d262b, roughness:0.45 })); cab.position.set(-0.2, 1.42, 0); g.add(cab);
  const glass = new THREE.Mesh(new THREE.BoxGeometry(1.7, 0.38, 1.64), new THREE.MeshStandardMaterial({ color:0x5a7078, roughness:0.2, metalness:0.6 })); glass.position.set(-0.15, 1.48, 0); g.add(glass);
  const tire = new THREE.MeshStandardMaterial({ color:0x141414, roughness:0.8 });
  for (const wx of [-1.35, 1.35]) for (const wz of [-0.9, 0.9]) {
    const wh = new THREE.Mesh(new THREE.CylinderGeometry(0.36, 0.36, 0.22, 10), tire); wh.rotation.x = Math.PI / 2; wh.position.set(wx, 0.4, wz); g.add(wh);
  }
  const tail = new THREE.Mesh(new THREE.BoxGeometry(0.08, 0.16, 1.2), new THREE.MeshBasicMaterial({ color:0xd0503a })); tail.position.set(2.12, 0.82, 0); g.add(tail);
  const head = new THREE.Mesh(new THREE.BoxGeometry(0.08, 0.16, 1.2), new THREE.MeshBasicMaterial({ color:0xffe8a0 })); head.position.set(-2.12, 0.82, 0); g.add(head);
  g.position.set(-39.2, 0.16, 9.3); g.visible = false; scene.add(g); southCar = g; return g;
}
function dropPhoneAt(x, z) {
  if (phoneDrop) { if (phoneDrop.group.parent) phoneDrop.group.parent.remove(phoneDrop.group); phoneDrop = null; }
  const g = new THREE.Group();
  const body = new THREE.Mesh(new THREE.BoxGeometry(0.24, 0.06, 0.38), new THREE.MeshStandardMaterial({ color:0x22262a, roughness:0.4, metalness:0.4 }));
  body.position.y = 0.06; g.add(body);
  const screen = new THREE.Mesh(new THREE.PlaneGeometry(0.18, 0.30), new THREE.MeshBasicMaterial({ color:0x8fe0d0 }));
  screen.rotation.x = -Math.PI / 2; screen.position.set(0, 0.095, 0); g.add(screen);
  const ring = new THREE.Mesh(new THREE.RingGeometry(0.34, 0.44, 24), new THREE.MeshBasicMaterial({ color:0xffd050, transparent:true, opacity:0.8, side:THREE.DoubleSide }));
  ring.rotation.x = -Math.PI / 2; ring.position.y = 0.03; g.add(ring);
  g.position.set(x, 0.17, z); scene.add(g);
  phoneDrop = { x, z, group:g };
  eventFocus = { x, z, until: performance.now() + 700 };
  log('手机掉在地上，屏幕还亮着。');
  showToast('手机掉了');
}
function pickPhone(auto) {
  if (!phoneDrop) return;
  if (phoneDrop.group && phoneDrop.group.parent) phoneDrop.group.parent.remove(phoneDrop.group);
  phoneDrop = null;
  ensureKeyItems();
  if (!state.keyItems.includes('phone')) state.keyItems.push('phone');
  state.story = state.story || {};
  state.story.phoneTaken = true; state.story.countdownStarted = true;
  save(); updateHUD(); if (bagOpen) renderBag();
  if (auto) log('你抓起手机，朝南门追了上去。');
  else log('你把手机收了起来。锁屏还亮着——得问问这是谁。');
  showToast('获得：捡到的手机');
}
function receivePhoneMessage() {
  if (!state || !state.story || state.story.message) return;
  state.story.message = true;
  showPhoneNotify();
  log('手机在口袋里震了一下。未知号码发来一条消息。');
  save();
}
function updatePhoneEvent(dt) {
  const e = phoneEvent;
  if (!e) return;
  e.t += dt;
  const st = e.student;
  const t = e.t;
  const gate = e.gate;
  const start = e.start;
  const stop = { x: gate.x + 4.0, z: gate.z + 0.4 };
  // she runs to the south gate, where a car is waiting
  if (t < 4.4) {
    const p = Math.min(1, t / 4.4);
    st.position.x = start.student.x + (gate.x - start.student.x) * p;
    st.position.z = start.student.z + (gate.z - start.student.z) * p;
    st.rotation.y = Math.atan2(gate.x - start.student.x, gate.z - start.student.z);
    const sw = Math.sin(performance.now() / 62) * 0.95;
    st.userData.legL.rotation.x = sw; st.userData.legR.rotation.x = -sw;
    st.userData.armL.rotation.x = -sw; st.userData.armR.rotation.x = sw;
    st.position.y = 0.16 + Math.abs(Math.sin(performance.now() / 62)) * 0.07;
  } else {
    st.visible = false;
    if (e.ex) e.ex.visible = false;
    if (!e.carShown) {
      e.carShown = true;
      const car = getSouthCar(); car.visible = true; e.car = car;
      if (e.ex && e.ex.parent) e.ex.parent.remove(e.ex);
    }
    if (e.car) {
      const cp = Math.max(0, Math.min(1, (t - 4.55) / 1.15));
      e.car.position.x = -39.2 - cp * 13;
      e.car.position.z = 9.3 + cp * 0.5;
      if (cp >= 1) e.car.visible = false;
    }
  }
  // phone drops, then the player grabs it and runs after her
  if (!e.dropped && t >= 0.45) {
    e.dropped = true;
    dropPhoneAt(e.drop.x, e.drop.z);
  }
  if (e.dropped && !e.picked && t >= 0.95) {
    e.picked = true;
    pickPhone(true);
  }
  if (t >= 0.45 && t < 0.95) {
    const p = (t - 0.45) / 0.5;
    const dx = e.drop.x - start.player.x, dz = e.drop.z - start.player.z;
    player.position.x = start.player.x + dx * p;
    player.position.z = start.player.z + dz * p;
  } else if (t >= 1.0) {
    const p = Math.min(1, (t - 1.0) / 5.0);
    player.position.x = e.drop.x + (stop.x - e.drop.x) * p;
    player.position.z = e.drop.z + (stop.z - e.drop.z) * p;
    player.rotation.y = Math.atan2(stop.x - e.drop.x, stop.z - e.drop.z);
    const sw = Math.sin(performance.now() / 62) * 0.9;
    player.userData.legL.rotation.x = sw; player.userData.legR.rotation.x = -sw;
    player.userData.armL.rotation.x = -sw; player.userData.armR.rotation.x = sw;
    player.position.y = 0.16 + Math.abs(Math.sin(performance.now() / 62)) * 0.06;
  }
  if (t < 0.45) eventFocus = { x: st.position.x, z: st.position.z, until: performance.now() + 400 };
  else if (t < 0.95) { /* camera on the dropped phone */ }
  else if (t < 4.4) eventFocus = { x: st.position.x, z: st.position.z, until: performance.now() + 400 };
  else eventFocus = { x: -41.5, z: 9.4, until: performance.now() + 400 };
  if (t >= 6.0 && !e.arrivedMsg) {
    e.arrivedMsg = true;
    receivePhoneMessage();
    log('南门那辆车把她接走了。你追不上。');
  }
  if (t >= 6.35) {
    if (st.parent) st.parent.remove(st);
    if (e.ex && e.ex.parent) e.ex.parent.remove(e.ex);
    if (e.car) e.car.visible = false;
    eventFocus = null;
    phoneEvent = null;
  }
}
function startPhoneEvent() {
  if (!state || state.phase !== 'normal' || (state.story && (state.story.phone || state.story.phoneTaken))) return;
  if (phoneEvent || phoneDrop) return;
  state.story = state.story || {};
  state.story.phone = false; state.story.video = false; state.story.countdown = false; state.story.phoneTaken = false; state.story.message = false;
  clearPhoneEvent();
  const start = { player:{ x:player.position.x, z:player.position.z }, student:{ x:player.position.x + 4.4, z:player.position.z - 3.2 } };
  const st = makePlayer();
  st.traverse(o => {
    if (o.isMesh && o.material && o.material.color && o.material.color.getHex() === 0xe8802a) {
      o.material = o.material.clone(); o.material.color.setHex(0x4a6a9a);
    }
  });
  st.position.set(start.student.x, 0.16, start.student.z);
  scene.add(st);
  const ex = makeExclaim(); ex.position.set(start.student.x, 2.72, start.student.z); scene.add(ex);
  const gate = { x:-36, z:9.0 };
  const car = getSouthCar(); car.visible = true; car.position.set(-39.2, 0.16, 9.3);
  phoneEvent = { student:st, ex, t:0, dropped:false, picked:false, arrivedMsg:false, carShown:false, car, start, drop:{ x:start.player.x + 1.5, z:start.player.z - 1.2 }, gate };
  eventFocus = { x:start.student.x, z:start.student.z, until: performance.now() + 500 };
  log('她撞到你，手机滑落，转身往南门跑。');
  save();
}

function classFigure(color) {
  const g = new THREE.Group();
  const body = new THREE.Mesh(new THREE.BoxGeometry(0.48, 0.62, 0.28), new THREE.MeshStandardMaterial({ color, roughness:0.85 })); body.position.y = 0.98; g.add(body);
  const head = new THREE.Mesh(new THREE.SphereGeometry(0.18, 12, 8), new THREE.MeshStandardMaterial({ color:0xd8b89a, roughness:0.9 })); head.position.y = 1.48; g.add(head);
  const hair = new THREE.Mesh(new THREE.SphereGeometry(0.183, 12, 6), new THREE.MeshStandardMaterial({ color:0x1c1c1c, roughness:0.9 })); hair.scale.set(1, 0.56, 1); hair.position.set(0, 1.57, -0.02); g.add(hair);
  const legs = new THREE.Mesh(new THREE.BoxGeometry(0.36, 0.58, 0.24), new THREE.MeshStandardMaterial({ color:0x2d3036, roughness:0.9 })); legs.position.y = 0.47; g.add(legs);
  return g;
}
function buildClassroom() {
  if (classGroup) return;
  const g = new THREE.Group(); g.position.set(300, 0, 300); scene.add(g); classGroup = g;
  const add = (geo, mat, x, y, z, ry = 0) => { const m = new THREE.Mesh(geo, mat); m.position.set(x, y, z); m.rotation.y = ry; g.add(m); return m; };
  const floor = new THREE.MeshStandardMaterial({ color:0x6a5e4e, roughness:0.95 });
  const wall = new THREE.MeshStandardMaterial({ color:0x8f958c, roughness:0.95 });
  const wood = new THREE.MeshStandardMaterial({ color:0x5b4530, roughness:0.8 });
  const dark = new THREE.MeshStandardMaterial({ color:0x252b2b, roughness:0.85 });
  add(new THREE.BoxGeometry(16.4, 0.16, 12.4), floor, 0, -0.08, 0);
  add(new THREE.BoxGeometry(16.4, 3.4, 0.24), wall, 0, 1.7, -6.1);
  add(new THREE.BoxGeometry(16.4, 3.4, 0.24), wall, 0, 1.7, 6.1);
  add(new THREE.BoxGeometry(0.24, 3.4, 12.4), wall, -8.1, 1.7, 0);
  add(new THREE.BoxGeometry(0.24, 3.4, 12.4), wall, 8.1, 1.7, 0);
  add(new THREE.BoxGeometry(16.4, 0.18, 12.4), new THREE.MeshStandardMaterial({ color:0x4c4a42, roughness:0.95 }), 0, 3.35, 0);
  // blackboard
  const bc = document.createElement('canvas'); bc.width = 768; bc.height = 230;
  const bg = bc.getContext('2d'); bg.fillStyle = '#1e2a25'; bg.fillRect(0,0,768,230);
  bg.strokeStyle = '#9a8a60'; bg.lineWidth = 7; bg.strokeRect(7,7,754,216);
  bg.fillStyle = '#e8dcc0'; bg.font = 'bold 46px "Microsoft YaHei","SimHei",sans-serif'; bg.fillText('期末公开课 · 寒假前最后一堂', 40, 78);
  bg.font = '30px "Microsoft YaHei","SimHei",sans-serif'; bg.fillStyle = '#cfc4a8'; bg.fillText('点名：王雨桐 ——', 48, 140);
  bg.fillStyle = '#a8b89c'; bg.font = '22px Consolas,monospace'; bg.fillText('FRI 14:00  ·  请保持安静', 48, 192);
  const btex = new THREE.CanvasTexture(bc);
  const board = new THREE.Mesh(new THREE.PlaneGeometry(7.2, 2.15), new THREE.MeshBasicMaterial({ map:btex })); board.position.set(0, 2.05, -5.93); g.add(board);
  // teacher
  const teacher = classFigure(0x6a3f3a); teacher.position.set(0, 0, -5.1); teacher.scale.setScalar(1.05); g.add(teacher);
  add(new THREE.BoxGeometry(2.2, 0.9, 0.8), wood, 0, 0.45, -5.1);
  // desks & students
  const colors = [0x6d7b8a, 0x7a5a4a, 0x5f6f5a, 0x8a6a5a, 0x4f6272, 0x7d6a4a, 0x5a6570, 0x735a6a, 0x626b52, 0x80645a, 0x556b7a];
  let si = 0;
  const empty = { x:4.5, z:-0.4 };
  for (const dx of [-4.5, -1.5, 1.5, 4.5]) {
    for (const dz of [-3.1, -0.4, 2.3]) {
      add(new THREE.BoxGeometry(1.35, 0.08, 0.62), wood, dx, 0.80, dz);
      add(new THREE.BoxGeometry(0.08, 0.76, 0.56), dark, dx - 0.58, 0.42, dz);
      add(new THREE.BoxGeometry(0.08, 0.76, 0.56), dark, dx + 0.58, 0.42, dz);
      if (dx === empty.x && dz === empty.z) continue;
      const st = classFigure(colors[si % colors.length]); st.position.set(dx, 0.02, dz - 0.12); st.scale.setScalar(0.82); g.add(st); si++;
    }
  }
  // empty desk: name card
  add(new THREE.BoxGeometry(0.52, 0.03, 0.26), new THREE.MeshStandardMaterial({ color:0xe8e0d0, roughness:0.9 }), empty.x, 0.85, empty.z, 0.06);
  const card = makeLabel('王雨桐', '#8a3a30'); card.position.set(empty.x, 1.42, empty.z); card.scale.set(2.1, 0.52, 1); g.add(card);
  // windows (emissive)
  const win = new THREE.MeshBasicMaterial({ color:0x9fb8c4 });
  for (const wz of [-2.6, 0.4, 3.2]) add(new THREE.PlaneGeometry(1.8, 1.5), win, 8.02, 1.9, wz, -Math.PI / 2);
  const lightA = new THREE.PointLight(0xfff0d0, 2.8, 18); lightA.position.set(0, 3.1, 2); g.add(lightA);
  const lightB = new THREE.PointLight(0xfff0d0, 2.0, 15); lightB.position.set(0, 2.8, -4); g.add(lightB);
  classCamera = new THREE.PerspectiveCamera(52, 16 / 9, 0.1, 120);
  classCamera.position.set(300, 2.9, 305.35);
  classCamera.lookAt(300, 1.25, 297.2);
}
function renderClassUI(view) {
  const text = $('classText'), choices = $('classChoices');
  if (!text || !choices) return;
  if (view === 'seat') {
    text.textContent = '最后一排靠窗的座位空着。桌上压着一张学生卡：王雨桐。\n' + (state.story.wechat ? '你想起早上加的微信——头像和手机锁屏壁纸是同一个人。' : '你还不认识她。早上该问问同学，这手机壁纸上的人是谁。');
    classCamera.lookAt(300 + 4.5, 1.05, 300 - 0.4);
  } else {
    text.textContent = '老师翻到名单最后一行。\n“王雨桐——”\n没有人应。最后一排靠窗的座位空着。';
    classCamera.lookAt(300, 1.25, 297.2);
  }
  let h = '<button data-cact="seat">看向空座位</button>';
  if (state.story.wechat) h += '<button data-cact="wechat">打开微信资料</button>';
  if (hasKeyItem('phone')) h += '<button data-cact="phone">拿出捡到的手机</button>';
  h += '<button data-cact="end">继续上课</button>';
  choices.innerHTML = h;
}
function classAct(act) {
  if (!classOpen) return;
  if (act === 'seat') { renderClassUI('seat'); return; }
  if (act === 'wechat') { openWechatProfile(); return; }
  if (act === 'phone') { openUnlock(); return; }
  if (act === 'end') { endClassEvent(); }
}
function startClassEvent() {
  if (!state || state.phase !== 'normal' || classOpen) return;
  if (phoneEvent) { setTimeout(startClassEvent, 700); return; }
  ensureKeyItems();
  state.story = state.story || {};
  state.story.classAttended = true; state.story.classDone = true;
  changeStat('reputation', 1, '你留下来上了最后一堂公开课');
  save();
  buildClassroom();
  classOpen = true;
  mode = 'class';
  try { if (document.exitPointerLock) document.exitPointerLock(); } catch (e) {}
  $('classUI').classList.add('on');
  $('prompt').style.display = 'none';
  renderClassUI('roll');
  updateHUD();
  log('下午 14:00，公开课。教室里坐满了返校的人。');
}
function endClassEvent() {
  classOpen = false;
  if ($('classUI')) $('classUI').classList.remove('on');
  mode = 'iso';
  camYaw = Math.PI * 0.75; camDist = 20; camHeight = 14;
  camFocusX = player.position.x; camFocusZ = player.position.z;
  placeCamera();
  save(); updateHUD();
  log('公开课结束了。点名时没人应的那个名字，还停在名单上。');
}

function startOutbreak() {
  if (!state || state.phase !== 'normal') return;
  state.phase = 'outbreak';
  state.flags = state.flags || {};
  state.flags.aftermath = true;
  const c = $('cutscene');
  c.style.display = 'flex';
  c.className = 'red';
  $('cutDate').textContent = '周日 08:00 · 48:00';
  $('cutText').textContent = '48 小时到顶。\n车站方向传来第一声尖叫，校园里的灯一盏盏灭掉。';
  $('cutSub').textContent = '前 24 小时正常，后 24 小时每小时恶化。';
  sfx('alarm');
  save();
  setTimeout(finishOutbreak, 5200);
}
function finishOutbreak() {
  if (!state || state.phase !== 'outbreak') return;
  state.phase = 'survival';
  state.slot = 0;
  state.alert = 0;
  state.hp = Math.max(25, state.hp);
  roomPhase = 'after';
  $('cutscene').style.display = 'none';
  mode = 'fp';
  enterRoom();
  spawn1FZombies();
  $('hud').style.display = '';
  $('phoneBtn').style.display = 'block';
  updateHUD(); save();
  log('不知道过了多久。天亮了，走廊里有拖拽声。');
}
function openDream() {
  if (gameStarted) return;
  dreamState = newState();
  dreamStep = 0;
  dreamOpen = true;
  if ($('dream')) $('dream').classList.add('on');
  renderDream();
}
function renderDream() {
  if (!dreamOpen) return;
  if (dreamStep === 0) {
    $('dreamText').textContent = '梦里有人问你：\n你有女朋友吗？';
    $('dreamChoices').innerHTML = '<button data-dream="1">有</button><button data-dream="0">没有</button>';
  } else {
    $('dreamText').textContent = '那人又问：\n你有发小吗？';
    $('dreamChoices').innerHTML = '<button data-dream="1">有</button><button data-dream="0">没有</button>';
  }
}
function dreamAnswer(has) {
  if (!dreamOpen || !dreamState) return;
  if (dreamStep === 0) dreamState.relations.girlfriend = !!has;
  else dreamState.relations.bestfriend = !!has;
  dreamStep++;
  if (dreamStep >= 2) {
    const s = dreamState;
    dreamOpen = false;
    if ($('dream')) $('dream').classList.remove('on');
    startGame(s, true);
    return;
  }
  renderDream();
}
function startGame(s, prologue = false) {
  ensureAudio();
  mode = 'iso'; $('fptip').style.display='none'; $('fpinfo').style.display='none'; document.exitPointerLock && document.exitPointerLock();
  resetFP();
  state = s || newState();
  if (!state.day) { state.day = 1; state.minute = 8 * 60; }
  if (state.minute === undefined) state.minute = 8 * 60;
  if (state.reputation === undefined) state.reputation = 0;
  if (state.fame === undefined) state.fame = 0;
  if (!Array.isArray(state.statLog)) state.statLog = [];
  if (state.story && state.story.portLeaked === undefined) state.story.portLeaked = false;
  if (!state.upgrades) state.upgrades = { door:false, windows:false, stash:false };
  if (!state.relations) state.relations = { girlfriend:false, bestfriend:false };
  if (state.story && state.story.countdownStarted === undefined) state.story.countdownStarted = !!state.story.phoneTaken;
  if (!state.phase) state.phase = (state.flags && state.flags.aftermath) ? 'survival' : 'normal';
  if (!state.used) state.used = { canteen:0, health:0, library:0, pond:0 };
  ensurePhoneState();
  ensureBag();
  bagOpen = false; bagSel = null; if ($('bag')) $('bag').classList.remove('on');
  if (state.phase === 'survival' && state.flags && state.flags.f1Zombies && !hallZombies1F.length) spawn1FZombies();
  syncActorState();
  phoneOpen = false;
  phoneLocked = true;
  computerOpen = false;
  hallFloor = 1;
  inCab = false;
  cabTraveling = false;
  if ($('cabFade')) $('cabFade').classList.remove('on');
  elevatorFloor = 1;
  elevatorDoorsOpen = true;
  elevatorDoorTarget = 1;
  elevatorMoving = false;
  if (elevatorDoorL) elevatorDoorL.position.x = -1.12;
  if (elevatorDoorR) elevatorDoorR.position.x = 1.12;
  $('floorInfo').style.display = 'none';
  $('phone').style.display = 'none';
  $('computer').style.display = 'none';
  $('phoneBtn').style.display = 'block';
  gameStarted = true;
  overlay.style.display = 'none';
  $('log').innerHTML = '';
  if (prologue) {
    state.phase = 'normal';
    state.day = 1; state.minute = 8 * 60; state.slot = 0;
    state.flags = state.flags || {};
    state.flags.aftermath = false;
    state.reputation = 0; state.fame = 0;
  }
  roomPhase = (state.flags && state.flags.aftermath) ? 'after' : 'before';
  player.position.set(0, 0.16, 14);
  player.rotation.y = 0;
  camYaw = Math.PI * 0.75; camDist = 20; camHeight = 14; camFocusX = 0; camFocusZ = 0; placeCamera();
  $('camTip').style.display = 'none';
  applyTime(); updatePOIStates(); updateHUD();
  clearPhoneEvent();
  if (state.phase === 'normal' && state.story && state.story.message && !state.story.phone) showPhoneNotify();
  if (state.phase === 'normal') {
    log('DAY 1 · 08:00，周五。期末周最后一个周末。');
    if (state.day === 1 && state.minute >= 14 * 60 && !(state.flags && state.flags.classDone)) setTimeout(startClassEvent, 900);
    if (prologue || !state.story || (!state.story.phone && !state.story.phoneTaken)) setTimeout(startPhoneEvent, 700);
  } else log('DAY 1 · 08:00，你被手机消息吵醒。');
}
window.__startNew = () => openDream();
const stationEl = document.getElementById('station');
if (stationEl) {
  stationEl.addEventListener('click', (e) => {
    if (e.target.id === 'stationClose') { closeStation(); return; }
    const b = e.target.closest && e.target.closest('[data-sact]');
    if (b) stationAct(b.dataset.sact);
  });
}
const bagEl = document.getElementById('bag');
if (bagEl) bagEl.addEventListener('click', (e) => {
  if (e.target.id === 'bagClose') { toggleBag(false); return; }
  const b = e.target.closest && e.target.closest('[data-bact]');
  if (!b) return;
  bagAct(b.dataset.bact, b.dataset.id, b.dataset.idx !== undefined ? Number(b.dataset.idx) : null);
});
if ($('bagBtn')) $('bagBtn').addEventListener('click', () => toggleBag());
const classEl = document.getElementById('classUI');
if (classEl) classEl.addEventListener('click', (e) => { const b = e.target.closest && e.target.closest('[data-cact]'); if (b) classAct(b.dataset.cact); });
if ($('notifyClose')) $('notifyClose').addEventListener('click', () => { $('notify').classList.remove('on'); });
if ($('notifyImg')) $('notifyImg').addEventListener('click', () => viewMessageImage());
if ($('unlockNotifyImg')) $('unlockNotifyImg').addEventListener('click', () => viewMessageImage());
if ($('imgLockClose')) $('imgLockClose').addEventListener('click', () => $('imgLock').classList.remove('on'));
if ($('imgLockGo')) $('imgLockGo').addEventListener('click', () => { $('imgLock').classList.remove('on'); openUnlock(); });
if ($('imgViewClose')) $('imgViewClose').addEventListener('click', () => $('imgView').classList.remove('on'));
if ($('wechatClose')) $('wechatClose').addEventListener('click', () => $('wechat').classList.remove('on'));
if ($('extort')) $('extort').addEventListener('click', (e) => { const b = e.target.closest && e.target.closest('[data-eact]'); if (b) extortAct(b.dataset.eact); });
if ($('dream')) $('dream').addEventListener('click', (e) => { const b = e.target.closest && e.target.closest('[data-dream]'); if (b) dreamAnswer(b.dataset.dream === '1'); });
if ($('port')) $('port').addEventListener('click', (e) => { const b = e.target.closest && e.target.closest('[data-port]'); if (b) portChoose(b.dataset.port); });
const unlockPad = document.getElementById('unlockPad');
if (unlockPad) unlockPad.addEventListener('click', (e) => {
  const b = e.target.closest && e.target.closest('button');
  if (b && b.dataset.key) pressUnlock(b.dataset.key);
});
document.addEventListener('click', (e) => { const el = e.target && e.target.closest && e.target.closest('#newgame'); if (el && !gameStarted) window.__startNew(); });
$('continue').onclick = () => { const s = load(); if (s) startGame(s, false); };

// ---------------------------------------------------------------- loop
let last = performance.now();
function animate() {
  const now = performance.now();
  const dt = Math.min(0.05, (now-last)/1000); last = now;
  updateFirstPersonHUD();
  if (phoneOpen || computerOpen || dialogueOpen || stationOpen || bagOpen || extortOpen || portOpen || unlockActive || ($('wechat') && $('wechat').classList.contains('on')) || ($('imgLock') && $('imgLock').classList.contains('on')) || ($('imgView') && $('imgView').classList.contains('on'))) {
    const rs = mode === 'fp' ? fpScene : (mode === 'hall' ? hallScene : (mode === 'elevator' ? elevatorScene : scene));
    const rc = mode === 'fp' ? fpCamera : (mode === 'hall' ? hallCamera : (mode === 'elevator' ? elevatorCamera : (mode === 'class' && classCamera ? classCamera : camera)));
    renderer.setRenderTarget(rt);
    renderer.render(rs, rc);
    renderer.setRenderTarget(null);
    renderer.render(postScene, postCam);
    requestAnimationFrame(animate);
    return;
  }
  if (gameStarted && state && !state.over && mode !== 'class' && !classOpen && !phoneEvent) tickClock(dt);
  if (mode === 'class') {
    renderer.setRenderTarget(rt);
    renderer.render(scene, classCamera);
    renderer.setRenderTarget(null);
    renderer.render(postScene, postCam);
    requestAnimationFrame(animate);
    return;
  }
  if (mode === 'hall') {
    updateHall(dt);
    renderer.setRenderTarget(rt);
    renderer.render(hallScene, hallCamera);
    renderer.setRenderTarget(null);
    renderer.render(postScene, postCam);
    requestAnimationFrame(animate);
    return;
  }
  if (mode === 'elevator') {
    updateElevator(dt);
    renderer.setRenderTarget(rt);
    renderer.render(elevatorScene, elevatorCamera);
    renderer.setRenderTarget(null);
    renderer.render(postScene, postCam);
    requestAnimationFrame(animate);
    return;
  }
  if (mode === 'fp') {
    updateFP(dt);
    renderer.setRenderTarget(rt);
    renderer.render(fpScene, fpCamera);
    renderer.setRenderTarget(null);
    renderer.render(postScene, postCam);
    requestAnimationFrame(animate);
    return;
  }
  let moving = false;
  if (player && gameStarted && !state.over) {
    const f = new THREE.Vector3();
    camera.getWorldDirection(f); f.y = 0;
    if (f.lengthSq() < 1e-6) f.set(0,0,-1); else f.normalize();
    const r = new THREE.Vector3().crossVectors(f, new THREE.Vector3(0,1,0)).normalize();
    const m = new THREE.Vector3();
    if (keys.has('KeyW')||keys.has('ArrowUp')) m.add(f);
    if (keys.has('KeyS')||keys.has('ArrowDown')) m.sub(f);
    if (keys.has('KeyD')||keys.has('ArrowRight')) m.add(r);
    if (keys.has('KeyA')||keys.has('ArrowLeft')) m.sub(r);
    if (m.lengthSq()>0.001) {
      moving = true; m.normalize();
      const speed = (keys.has('ShiftLeft')||keys.has('ShiftRight')) ? 7.5 : 4.5;
      const nx = player.position.x + m.x*speed*dt;
      const nz = player.position.z + m.z*speed*dt;
      if (nx>BOUND.x0 && nx<BOUND.x1) player.position.x = nx;
      if (nz>BOUND.z0 && nz<BOUND.z1) player.position.z = nz;
      if (insideBlock(player.position.x, player.position.z)) {
        player.position.x -= m.x*speed*dt;
        player.position.z -= m.z*speed*dt;
      }
      player.rotation.y = Math.atan2(m.x, m.z);
    }
    player.position.y = 0.16 + (moving ? Math.abs(Math.sin(now/100)) * 0.03 : 0);
    const sw = moving ? Math.sin(now/100)*0.55 : 0;
    player.userData.legL.rotation.x = sw; player.userData.legR.rotation.x = -sw;
    player.userData.armL.rotation.x = -sw*0.8; player.userData.armR.rotation.x = sw*0.8;
    ring.position.set(player.position.x, 0.2, player.position.z);
    blob.position.set(player.position.x, 0.17, player.position.z);
    const dropNear = state.phase === 'normal' && phoneDrop && Math.hypot(player.position.x - phoneDrop.x, player.position.z - phoneDrop.z) < 2.4;
    const poi = nearestPOI();
    if (dropNear) { $('prompt').style.display='block'; $('prompt').textContent = '[E] 捡起手机'; }
    else if (poi) {
      let label;
      if (poi.kind === 'escape') label = (state.day === 15 && state.minute >= 20 * 60 && state.minute < 22 * 60) ? '上船（D15 20:00）' : '查看南门（D15 船期）';
      else label = (poi.kind==='interior'?'进入宿舍':poi.kind==='food'?'进入食堂':poi.kind==='meds'?'进入卫生所':poi.kind==='radio'?'进入图书馆':poi.kind==='water'?'在水塘取水':poi.kind==='rest'?'在广场休息':'查看南门') + '（1h）';
      $('prompt').style.display='block'; $('prompt').textContent = '[E] ' + label;
    }
    else $('prompt').style.display='none';
    updatePhoneEvent(dt);
    // cinematic iso director: deadzone + look-ahead + POI framing + height cues
    const pois = POI_DEFS
      .map(p => ({ p, d: Math.hypot(player.position.x - p.x, player.position.z - p.z) }))
      .sort((a, b) => a.d - b.d);
    const p0 = pois[0], p1 = pois[1];
    let gx = player.position.x, gz = player.position.z;
    let goalDist = 21, goalHeight = 17;
    if (moving) { gx += m.x * 1.6; gz += m.z * 1.6; }
    if (p0 && p0.d < 12) {
      const shop = ['food','meds','radio','interior'].includes(p0.p.kind);
      gx += (p0.p.x - player.position.x) * 0.32;
      gz += (p0.p.z - player.position.z) * 0.32;
      goalDist = shop ? 13.5 : 16;
      goalHeight = shop ? 10.5 : 13;
    }
    if (p0 && p1 && p0.d < 11 && p1.d < 11) {
      gx = (player.position.x + p0.p.x + p1.p.x) / 3;
      gz = (player.position.z + p0.p.z + p1.p.z) / 3;
      goalDist += 4;
      goalHeight += 3;
    }
    if (!p0 || p0.d > 18) { goalDist = 22; goalHeight = 18; }
    const eventOn = eventFocus && performance.now() < eventFocus.until;
    if (eventOn) { gx = eventFocus.x; gz = eventFocus.z; goalDist = 11.5; goalHeight = 10.2; }
    const focusDist = Math.hypot(player.position.x - camFocusX, player.position.z - camFocusZ);
    if (eventOn || focusDist > 2.4 || (p0 && p0.d < 12)) {
      camFocusX += (gx - camFocusX) * Math.min(1, dt * 3.2);
      camFocusZ += (gz - camFocusZ) * Math.min(1, dt * 3.2);
    }
    camDist += (goalDist - camDist) * Math.min(1, dt * 2.2);
    camHeight += (goalHeight - camHeight) * Math.min(1, dt * 2.0);
    const tx = camFocusX + Math.sin(camYaw) * camDist;
    const tz = camFocusZ + Math.cos(camYaw) * camDist;
    camera.position.x += (tx - camera.position.x) * Math.min(1, dt*4.5);
    camera.position.z += (tz - camera.position.z) * Math.min(1, dt*4.5);
    camera.position.y += (camHeight - camera.position.y) * Math.min(1, dt*3.5);
    camera.lookAt(camFocusX, 1, camFocusZ);
  }
  renderer.setRenderTarget(rt);
  renderer.render(scene, camera);
  renderer.setRenderTarget(null);
  renderer.render(postScene, postCam);
  requestAnimationFrame(animate);
}
// ---------------------------------------------------------------- test hooks
window.__surv = {
  state: () => state ? { ...state } : null,
  ready: () => window.__READY__,
  start: () => { try { if (!state) startGame(newState()); return 'ok'; } catch (e) { return 'ERR ' + e.message; } },
  teleport: (x,z) => { if (player) { player.position.x=x; player.position.z=z; } },
  interact: () => interact(),
  advance: () => advance('测试'),
  poi: () => nearestPOI(),
  enterInterior: () => enterInterior(),
  exitInterior: () => exitInterior(),
  fpState: () => mode === 'fp' ? { ...fpPlayer, pos: [fpCamera.position.x, fpCamera.position.y, fpCamera.position.z] } : null,
  fpTeleport: (x, z) => { if (mode === 'fp') { fpCamera.position.x = x; fpCamera.position.z = z; } },
  fpLook: (y, p) => { fpPlayer.yaw = y; fpPlayer.pitch = p; },
  roomTeleport: (x, z, yaw = 1.57) => { if (mode === 'fp') { fpCamera.position.set(x, 1.55, z); fpPlayer.yaw = yaw; fpPlayer.pitch = 0; } },
  fpInteract: () => { if (mode === 'fp') fpInteract(); },
  openPhone: () => openPhone(),
  closePhone: () => closePhone(),
  phoneApp: (a) => { if (!phoneOpen) openPhone(); renderApp(a); },
  buy: (id) => buyItem(id),
  phoneState: () => ({ open: phoneOpen, money: state ? state.money : null, shop: state ? state.shop : null, unread: state ? state.unread : null }),
  shop: () => { if (!phoneOpen) openPhone(); renderApp('shop'); },
  chat: () => { if (!phoneOpen) openPhone(); renderApp('chat'); },
  thread: () => { if (!phoneOpen) openPhone(); renderThread('zhe'); },
  buyWater: () => buyItem('water'),
  buyMeds: () => buyItem('meds'),
  buyFood: () => buyItem('food'),
  openComputer: () => { try { return openComputer(); } catch (e) { return 'ERR:' + e.message; } },
  closeComputer: () => closeComputer(),
  unlockPhone: () => unlockPhone(),
  computer: (a) => { if (!computerOpen) openComputer(); renderComputer(a || 'home'); },
  enterHall: () => enterHall(),
  exitHall: () => exitHall(),
  enterRoom: () => enterRoom(),
  setRoomPhase: (p) => setRoomPhase(p),
  setRoomAfter: () => setRoomPhase('after'),
  newPrologue: () => startGame(newState(), true),
  unlockActive: () => unlockActive,
  stationOpen: () => stationOpen,
  stationStage: () => stationStage,
  openStation: (s) => openStation(s),
  startPhoneEvent: () => startPhoneEvent(),
  bagTest: () => { try { if (!state) startGame(newState()); const g = addItem('water', 2); if (g) { save(); updateHUD(); } return JSON.stringify({ g, cap:bagCap(), used:usedSlots(), bag:state.bag, eq:state.equipment }); } catch (e) { return 'ERR ' + e.message; } },
  bagDemo: () => { try { if (!state) startGame(newState()); addItem('water',2); addItem('food',1); addItem('pack_small',1); equipBackpack('pack_small'); addItem('meds',1); addItem('radio',1); save(); updateHUD(); if (!bagOpen) toggleBag(); return JSON.stringify({ cap:bagCap(), used:usedSlots(), bag:state.bag, eq:state.equipment }); } catch (e) { return 'ERR ' + e.message; } },
  shopTest: () => { try { if (!state) startGame(newState()); const before = state.money; buyItem('pack_small'); return JSON.stringify({ before, money:state.money, bag:state.bag, shop:state.shop }); } catch (e) { return 'ERR ' + e.message; } },
  openBag: () => toggleBag(),
  timeInfo: () => ({ day:state.day, minute:state.minute, clock:clockOf(), period:periodOf(state.minute), phase:state.phase, over:state.over, won:state.won, reputation:state.reputation, fame:state.fame, ship:!!(state.flags && state.flags.shipHere), classOpen, classDone:!!(state.flags && state.flags.classDone) }),
  setTime: (day, minute) => { state.day = day; state.minute = minute; checkClockEvents(); applyTime(); updateClockUI(); updateHUD(); save(); return clockOf(); },
  advanceTime: (minutes) => { addClock(minutes); applyTime(); updateHUD(); save(); return clockOf(); },
  statInfo: () => ({ reputation: state.reputation, fame: state.fame, log: state.statLog || [] }),
  setStats: (r, f) => { state.reputation = Math.max(-10, Math.min(10, Number(r) || 0)); state.fame = Math.max(0, Math.min(100, Number(f) || 0)); updateClockUI(); updateHUD(); save(); return { reputation: state.reputation, fame: state.fame }; },
  npcInfo: () => ({ linFollow: !!(state.flags && state.flags.linFollow), zheFollow: !!(state.flags && state.flags.zheFollow), linGiftDay: state.flags && state.flags.linGiftDay, zheGiftDay: state.flags && state.flags.zheGiftDay, zheTradeDay: state.flags && state.flags.zheTradeDay, wordDay: state.flags && state.flags.wordDay, extortReason: state.flags && state.flags.extortReason, extortDay: state.flags && state.flags.extortDay }),
  leaderInfo: () => ({ contact:!!(state.flags && state.flags.leaderContact), state: leaderActState(), flags: state.flags }),
  leaderAct: (id) => leaderAct(id),
  dreamAnswer: (v) => dreamAnswer(!!v),
  dreamInfo: () => ({ open: dreamOpen, step: dreamStep }),
  portInfo: () => ({ open: portOpen, relations: state.relations, group: groupReady(), fame: state.fame, reputation: state.reputation }),
  portChoose: (k) => portChoose(k),
  setRelations: (g, b) => { state.relations = { girlfriend: !!g, bestfriend: !!b }; updateHUD(); save(); return state.relations; },
  extortInfo: () => ({ open:extortOpen, phase:extortPhase, demand:extortDemand, hp:state.hp, money:state.money, bag:state.bag }),
  extortAct: (a) => extortAct(a),
  debugExtort: () => { triggerExtortion(); return true; },
  jobs: { doJob: (id) => doJob(id) },
  upgrade: (id) => doUpgrade(id),
  sleep: () => sleepUntilMorning(),
  southGate: () => handleSouthGate(),
  debugPort: () => { state.story = state.story || {}; state.story.phone = true; state.story.portPass = true; return true; },
  startClass: () => startClassEvent(),
  endClass: () => endClassEvent(),
  classInfo: () => ({ open:classOpen, mode, day:state && state.day, minute:state && state.minute, clock:state ? clockOf() : null, attended:state && state.story ? !!state.story.classAttended : false }),
  story: () => state && state.story ? state.story : null,
  bagInfo: () => ({ open:bagOpen, cap:state ? bagCap() : 0, used:state ? usedSlots() : 0, equip:state && state.equipment ? state.equipment.backpack : null, bag:state ? state.bag : null, legacy:{ water:state&&state.water, food:state&&state.food, meds:state&&state.meds, radio:state&&state.radio } }),
  giveItem: (id, n = 1) => { try { const ok = addItem(id, n); if (ok) { save(); updateHUD(); if (bagOpen) renderBag(); } return ok; } catch (e) { return 'ERR ' + e.message; } },
  equipPack: (id) => equipBackpack(id),
  unequipPack: () => unequipBackpack(),
  useBagItem: (id) => useItem(id),
  buyItem: (id) => buyItem(id),
  phoneEventInfo: () => ({ event: !!phoneEvent, drop: phoneDrop ? [phoneDrop.x, phoneDrop.z] : null, focus: eventFocus }),
  pickPhone: () => pickPhone(),
  stationAct: (a) => stationAct(a),
  unlockBuffer: () => unlockBuffer,
  unlockCode: (c) => { unlockBuffer = String(c); updateUnlockDots(); submitUnlock(); },
  openUnlock: () => openUnlock(),
  advance: (r) => advance(r),
  phaseInfo: () => ({ phase: state ? state.phase : null, day: state ? state.day : null, minute: state ? state.minute : null, clock: state ? clockOf() : null, aftermath: state && state.flags ? !!state.flags.aftermath : false }),
  finishOutbreak: () => finishOutbreak(),
  triggerDisaster: () => triggerDisaster(),
  roomPhaseInfo: () => ({ phase: roomPhase, sitting: roomSitting, roomFx: getComputedStyle($('roomFx')).display, ambient: fpAmbient.intensity, ceil: fpCeil.intensity, flash: fpPlayer.flash }),
  exitRoom: () => exitRoom(),
  hallTeleport: (x, z) => { if (mode === 'hall') { hallCamera.position.x = x; hallCamera.position.z = z; } },
  hallLook: (y, p) => { hallPlayer.yaw = y; hallPlayer.pitch = p; },
  hallInteract: () => { if (mode === 'hall') hallInteract(); },
  hallInfo: () => ({ mode, floor: hallFloor, pos: [hallCamera.position.x, hallCamera.position.z] }),
  setHallFloor: (n) => { if (mode === 'hall' || true) { hallFloor = n; mode = 'hall'; hallCamera.position.set(-6, (n - 1) * HALL_FLOOR_H + 1.55, 0); hallPlayer.yaw = -Math.PI / 2; setFloorInfo(n + 'F · 走廊'); updateHUD(); } },
  zombieInfo: () => hallZombies.map(z => ({ variant:z.userData.variant, hp:z.userData.hp, dead:z.userData.dead, windup:z.userData.windup, stagger:z.userData.stagger, x:z.position.x, z:z.position.z })),
  zombie1FInfo: () => hallZombies1F.map(z => ({ hp:z.userData.hp, dead:z.userData.dead, x:z.position.x, z:z.position.z })),
  spawn1FZombies: () => spawn1FZombies(),
  attack: () => playerAttack(),
  dodge: () => playerDodge(),
  combat: () => (state ? { stamina:state.stamina, hp:state.hp, dodgeCd, weaponSwing } : null),
  renderInfo: () => ({ calls: renderer.info.render.calls, triangles: renderer.info.render.triangles, geometries: renderer.info.memory.geometries, textures: renderer.info.memory.textures }),
  poseZombie: (name, t = 0) => { const z = hallZombies1F[0] || hallZombies[0]; if (!z || !z.userData.mixer) return 'no'; const u = z.userData; u.freeze = true; playZombieAnim(u, name, false); const a = u.actions[name]; if (a) { a.reset(); a.play(); a.stopFading(); a.setEffectiveWeight(1); a.time = t; u.mixer.update(0); } return name; },
  unfreezeZombies: () => { [...hallZombies, ...hallZombies1F].forEach(z => { z.userData.freeze = false; }); },
  zombieStats: () => { const all = [...hallZombies, ...hallZombies1F]; let skinned = 0, meshes = 0, tris = 0; const mats = new Set(); for (const z of all) { if (!z.userData.zombieModel) continue; z.userData.zombieModel.traverse(o => { if (!o.isMesh || !o.visible) return; meshes++; if (o.isSkinnedMesh) skinned++; const g = o.geometry; tris += Math.floor((g.index ? g.index.count : g.attributes.position.count) / 3); if (o.material) mats.add(o.material.uuid); }); } return { zombies:all.length, skinned, meshes, tris, materials:mats.size, dead:all.filter(z => z.userData.dead).length }; },
  killZombie: () => { const z = hallZombies[0]; if (!z) return null; z.userData.hp = 0; z.userData.dead = true; return z.userData.animName; },
  zombieBones: () => { const z = hallZombies[0]; if (!z || !z.userData.zombieModel) return null; const r = z.userData.zombieModel.getObjectByName('root'); const h = z.userData.zombieModel.getObjectByName('hips'); const u = z.userData; return { anim:u.animName, freeze:!!u.freeze, root:r && r.quaternion.toArray().map(v=>+v.toFixed(3)), hipsPos:h && h.position.toArray().map(v=>+v.toFixed(3)), mixerTime:u.mixer && +u.mixer.time.toFixed(2), actTime:u.currentAction && +u.currentAction.time.toFixed(2), weight:u.currentAction && +u.currentAction.getEffectiveWeight().toFixed(2) }; },
  zombieDebug: () => { const z = hallZombies[0]; if (!z) return null; const u = z.userData; const a = u.currentAction; const clip = a && a.getClip(); let sk = 0; if (u.zombieModel) u.zombieModel.traverse(o => { if (o.isSkinnedMesh) sk++; }); return { anim:u.animName, freeze:!!u.freeze, time:a && +a.time.toFixed(3), weight:a && +a.getEffectiveWeight().toFixed(2), running:a && a.isRunning(), paused:a && a.paused, dur:clip && +clip.duration.toFixed(2), tracks:clip && clip.tracks.slice(0,4).map(t => t.name), skinnedMeshes:sk, z:z.position.toArray(), cam:[+hallCamera.position.x.toFixed(2), +hallCamera.position.z.toFixed(2)] }; },
  actorInfo: () => hallActors.map(a => ({ name:a.userData.name, kind:a.userData.kind, x:a.position.x, z:a.position.z })),
  stepZombies: (dt) => updateActors(dt),
  clearZombies: () => { hallZombies.forEach(z => { z.userData.hp = 0; z.userData.dead = true; if (z.userData.label) z.userData.label.visible = false; z.rotation.z = Math.PI / 2; }); },
  hallBlocked: (x, z) => hallBlocked(x, z),
  hallElevatorInfo: () => ({ open: hallElevOpen, pending: hallElevPending, floor: hallFloor, inCab, cabTraveling }),
  cabSelect: (n) => cabSelect(n),
  flashInfo: () => ({ battery: fpPlayer.battery, flash: fpPlayer.flash }),
  audioInfo: () => ({ state: audioCtx ? audioCtx.state : 'none', muted }),
  openRoom201: () => openRoom201(),
  useMed: () => useMed(),
  attack: () => playerAttack(),
  dialogueInfo: () => dialogueOpen ? { name: dialogueActor && dialogueActor.userData.name, mode: dialogueMode, text: $('dlgText') ? $('dlgText').textContent : '', choices: $('dlgChoices') ? Array.from($('dlgChoices').querySelectorAll('button')).map(b => ({ id: b.dataset.dlg, label: b.textContent })) : [] } : null,
  dialogueChoose: (i) => chooseDialogue(i),
  talkZhe: () => { const a = hallActors.find(x => x.userData && x.userData.name === '阿哲'); if (a) { talkActor(a); return dialogueOpen; } return false; },
  talkLin: () => { const a = hallActors.find(x => x.userData && x.userData.name === '小林'); if (a) { talkActor(a); return dialogueOpen; } return false; },
  showWechat: () => openWechatProfile(),
  classAct: (a) => classAct(a),
  phoneState: () => ({ taken: !!hasKeyItem('phone'), message: !!(state && state.story && state.story.message), wechat: !!(state && state.story && state.story.wechat), classAttended: !!(state && state.story && state.story.classAttended), unlocked: !!(state && state.story && state.story.phone), msg: $('unlockMsg') ? $('unlockMsg').textContent : '', clue: $('unlockClue') ? $('unlockClue').textContent : '' }),
  enterElevator: () => enterElevator(),
  exitElevator: () => exitElevator(),
  elevatorSelect: (n) => elevatorSelect(n),
  elevatorButtonInfo: () => elevatorButtons.map(b => ({ floor:b.userData.floor, x:b.position.x, y:b.position.y, z:b.position.z })),
  elevatorLook: (y, p) => { elevatorPlayer.yaw = y; elevatorPlayer.pitch = p; },
  elevatorInfo: () => ({ mode, floor: elevatorFloor, open: elevatorDoorsOpen, moving: elevatorMoving }),
  replyZhe: () => { if (!phoneOpen) openPhone(); if (!THREADS.zhe.replied) { renderThread('zhe'); replyThread('zhe', 1); } },
  moveInfo: () => { const f = new THREE.Vector3(); camera.getWorldDirection(f); f.y = 0; f.normalize(); const r = new THREE.Vector3().crossVectors(f, new THREE.Vector3(0,1,0)).normalize(); return { f: [f.x, f.z], r: [r.x, r.z] }; },
  cameraInfo: () => ({ yaw: camYaw, dist: camDist, height: camera.position.y, focus: [camFocusX, camFocusZ] }),
};

if (!location.search.includes('noanim=1')) { try { animate(); } catch (e) { window.__ANIM_ERR = String(e && e.stack || e); document.title = 'ANIM ' + (e && e.message); } }

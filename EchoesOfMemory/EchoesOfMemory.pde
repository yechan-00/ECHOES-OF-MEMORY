// ECHOES OF MEMORY
// 파티클 초상화, 기준 배경 차분, 스프링 복원, 움직임 감지, 손 추적(관절 21개, 양손).
// 손동작 판별(펴기, 주먹, 가리키기, V 사인, 집기, 휘두르기, 양손 거리)과 파티클 효과(바람, 가르기와 궤적, 끌어모으기, 압축, 터뜨리기, 쓸어내기, 양손 흩뿌리기·모으기).
// 잔상과 네온은 아직 만들지 않는다.
// 프레임은 CameraManager.update()에서 한 번만 읽는다.

CameraManager camera;
ParticleSystem particles;
BackgroundMask backgroundMask;
MotionDetector motion;
HandTracker handTracker;
GestureRecognizer gestures;
HandEffects handEffects;
GlassSound glassSound;
// 입자가 움직일 때 유리 조각 소리. S 키로 켜고 끈다.
boolean ENABLE_SOUND = true;
boolean particleMode = false;
boolean maskDebug = false;
boolean spaceScatter = false;
boolean motionFailed = false;
// A: 둘 다 false. B: 감지만 true. C: 둘 다 true.
boolean ENABLE_MOTION_DETECTION = true;
boolean ENABLE_MOTION_FORCE = true;
// 손 추적. 모델을 불러오지 못하면 꺼진 채로 나머지는 그대로 동작한다.
boolean ENABLE_HAND_TRACKING = true;
boolean cameraBegun = false;
boolean startupFrameShown = false;
PFont startupFont;

void settings() {
  fullScreen();
  pixelDensity(displayDensity());
}

void setup() {
  frameRate(60);
  surface.setTitle("ECHOES OF MEMORY");

  try {
    camera = new CameraManager(this);
    particles = new ParticleSystem(this);
    backgroundMask = new BackgroundMask(this);
    if (ENABLE_MOTION_DETECTION) motion = new MotionDetector(this, camera);
  } catch (Throwable problem) {
    println("[INIT] setup failed: " + problem.getClass().getName() + ": " + problem.getMessage());
    problem.printStackTrace();
    if (problem instanceof RuntimeException) throw (RuntimeException) problem;
    if (problem instanceof Error) throw (Error) problem;
    throw new RuntimeException(problem);
  }

  if (ENABLE_SOUND) {
    glassSound = new GlassSound();
    glassSound.start();
    if (glassSound.failed) glassSound = null;
  }

  if (ENABLE_HAND_TRACKING) {
    try {
      handTracker = new HandTracker(this);
      handTracker.start();
      gestures = new GestureRecognizer(this);
      handEffects = new HandEffects(this);
    } catch (Throwable problem) {
      handTracker = null;
      println("[INIT] hand tracking disabled: " + problem.getClass().getName() + ": " + problem.getMessage());
    }
  }
}

void draw() {
  background(8, 13, 24);

  // 카메라 연결보다 먼저 한 프레임을 화면에 올린다.
  if (!startupFrameShown) {
    startupFrameShown = true;
    drawStartup();
    return;
  }
  if (!cameraBegun) {
    cameraBegun = true;
    try {
      camera.begin();
    } catch (Throwable problem) {
      println("[INIT] camera initialization failed: " + problem.getClass().getName() + ": " + problem.getMessage());
      problem.printStackTrace();
    }
  }

  camera.update();
  backgroundMask.update(camera);
  if (ENABLE_MOTION_DETECTION) updateMotion();
  if (handTracker != null) handTracker.submit(camera);
  if (gestures != null) gestures.update(handTracker.hands());

  boolean showParticles = particleMode && camera.pixelsReady();
  if (showParticles) {
    particles.setScatterHeld(spaceScatter);
    particles.setPointerEnabled(!maskDebug);
    if (ENABLE_MOTION_DETECTION && ENABLE_MOTION_FORCE) particles.prepareMotion(motion);
    else particles.clearMotion();
    if (handEffects != null) handEffects.apply(particles, gestures, camera);
    particles.update(camera, backgroundMask);
    particles.feedSound(glassSound);
    if (maskDebug && backgroundMask.isReady()) backgroundMask.drawMask(camera);
    else {
      particles.draw();
      if (handEffects != null) handEffects.draw();
    }
  } else if (maskDebug && backgroundMask.isReady()) {
    backgroundMask.drawMask(camera);
  } else {
    camera.drawView();
  }
  if (!showParticles && glassSound != null) glassSound.silence();

  backgroundMask.drawNotice(maskDebug);
  if (maskDebug) particles.drawDebug(backgroundMask);
  if (motion != null && motion.showDebug) motion.drawDebug();
  if (handTracker != null && handTracker.showDebug) {
    handTracker.drawDebug(camera);
    if (gestures != null) gestures.drawDebug(camera, handTracker.hands());
  }
}

void drawStartup() {
  if (startupFont == null) startupFont = createFont("SansSerif", 28);
  fill(244, 251, 255);
  textFont(startupFont);
  textAlign(CENTER, CENTER);
  textSize(28);
  text("ECHOES OF MEMORY", width / 2.0, height / 2.0 - 24);
  textSize(16);
  text("카메라를 연결하는 중", width / 2.0, height / 2.0 + 18);
}

void updateMotion() {
  if (motion == null) return;
  try {
    motion.update();
    motionFailed = false;
  } catch (Throwable problem) {
    motion.reset();
    if (!motionFailed) {
      motionFailed = true;
      println("ECHOES motion update failed: " + problem.getClass().getSimpleName());
    }
  }
}

void keyPressed() {
  if (key == ' ' || keyCode == ' ') {
    spaceScatter = true;
    return;
  }
  if (particles != null && (key == '1' || keyCode == '1')) {
    particles.setVisualPreset(0);
    return;
  }
  if (particles != null && (key == '2' || keyCode == '2')) {
    particles.setVisualPreset(1);
    return;
  }
  // 3~6: 상태 색 프리셋 (DUO, TRIO, SPECTRUM, DIRECTION)
  for (int preset = 0; preset < 4; preset++) {
    char digit = (char) ('3' + preset);
    if (particles != null && (key == digit || keyCode == digit)) {
      particles.setColorPreset(preset);
      return;
    }
  }
  if (camera == null) return;
  char command = commandKey();
  if (command == 0) return;
  if (command == 'p') {
    particleMode = !particleMode;
    return;
  }
  if (command == 'b') {
    backgroundMask.beginCapture(camera);
    return;
  }
  if (command == 'v') {
    maskDebug = !maskDebug;
    return;
  }
  if (command == 's') {
    if (glassSound != null) glassSound.toggleMute();
    return;
  }
  camera.handleKey(command);
  if (motion != null) {
    motion.handleKey(command);
    if (command == 'c' || command == 'r') motion.reset();
  }
  if (handTracker != null) {
    handTracker.handleKey(command);
    if (command == 'c' || command == 'r') {
      handTracker.reset();
      if (gestures != null) gestures.reset();
      if (handEffects != null) handEffects.reset();
    }
  }
}

// 한글 입력기에서는 문자가 ㅔ, ㅠ처럼 들어오고 keyCode만 물리 키를 유지한다.
char commandKey() {
  if (key >= 'a' && key <= 'z') return key;
  if (key >= 'A' && key <= 'Z') return Character.toLowerCase(key);
  if (key == '[' || key == ']') return key;
  if (keyCode == 'P') return 'p';
  if (keyCode == 'B') return 'b';
  if (keyCode == 'V') return 'v';
  if (keyCode == 'S') return 's';
  if (keyCode == 'G') return 'g';
  if (keyCode == 'H') return 'h';
  if (keyCode == 'C') return 'c';
  if (keyCode == 'R') return 'r';
  if (keyCode == 'M') return 'm';
  if (keyCode == 'T') return 't';
  if (keyCode == '[') return '[';
  if (keyCode == ']') return ']';
  return 0;
}

void exit() {
  if (glassSound != null) glassSound.stop();
  super.exit();
}

void keyReleased() {
  if (key == ' ' || keyCode == ' ') spaceScatter = false;
}

// ParticleSystem
//
// 카메라 밝기를 청록·보라 팔레트의 작은 빛 입자로 바꾼다.
// 기준 배경이 있으면 인물 영역만 밝히고, 배경은 고정된 낮은 밀도로 남긴다.
// home으로 스프링 복원하고, SPACE와 마우스 주변에는 흩어지는 힘을 더한다.

class ParticleSystem {
  static final int SAMPLE_STEP = 5;
  static final float PARTICLE_SIZE = 2.8;
  static final float JITTER_AMOUNT = 0.42;
  static final int BLUR_STRENGTH = 4;
  static final int BRIGHTNESS_LEVELS = 8;
  static final float FLOAT_AMPLITUDE = 0.6;
  static final float FLOAT_SPEED = 0.65;
  static final boolean PALETTE_SMOOTH = true;
  static final boolean USE_SOURCE_COLOR = false;
  static final float LUMA_GAMMA = 0.7;
  static final float ALPHA_MIN = 150;
  static final float ALPHA_MAX = 210;
  static final float MASK_DRAW_CUT = 0.08;
  static final float SPRING_STRENGTH = 0.06;
  static final float DAMPING = 0.86;
  static final float MAX_DELTA = 0.05;
  static final float MAX_SPEED = 16;
  static final float SOUND_MIN_SPEED_SQ = 1.5f; // 이 속도(약 1.2px/프레임)보다 빠른 입자만 소리를 낸다
  static final float SPACE_FORCE = 5.4;
  static final float MOUSE_RADIUS = 120;
  static final float MOUSE_FORCE = 2.5;
  static final float MOTION_MIN_INTENSITY = 0.12;
  static final float MOTION_FORCE = 2.8;
  static final float MOTION_RADIUS = 48;
  // 카메라 프레임마다 깜빡이는 감지 칸을 부드럽게 이어 준다. 60fps 한 프레임 기준 비율이다.
  // 켜질 때는 빠르게 따라가고, 꺼질 때는 몇 프레임에 걸쳐 줄어 힘이 뚝 끊기지 않는다.
  static final float MOTION_ATTACK = 0.6;
  static final float MOTION_DECAY = 0.2;
  // 움직이는 방향으로 쓸어내는 힘. motion.speed()가 SWEEP_MIN_SPEED 이상일 때만 걸린다.
  // 전체 화면 실측(2026-11-10, Windows): 손을 흔들 때 speed 평균 약 18, 크게 휘두르면 60~110.
  // 앞으로 쓸어내는 힘이 크면 손이 지나간 선 위의 입자가 손을 따라 밀려가 그 선 위에 다시 남는다.
  // 그래서 쓸기는 약하게 두고, 바깥으로 미는 힘은 빠르게 움직여도 줄이지 않는다.
  static final float MOTION_SWEEP = 2.5;
  static final float MOTION_SWEEP_MIN_SPEED = 4;     // px/카메라 프레임
  static final float MOTION_SWEEP_FULL_SPEED = 25;   // 이 속도에서 쓸어내는 힘이 최대가 된다
  static final float MOTION_RADIAL_KEEP = 1.0;       // 쓸어낼 때 바깥으로 미는 힘을 남기는 비율
  // 움직이는 동안 바깥 방향을 진행 방향의 좌우로 얼마나 꺾을지. 지나간 자리를 갈라 비운다.
  static final float MOTION_PART = 0.5;
  // 움직임 힘에 맞은 입자는 스프링이 풀려 밀려난 자리에 머물다 돌아온다.
  static final float RELEASE_SECONDS = 1.6;   // release가 1에서 0으로 돌아오는 시간
  static final float RELEASE_GAIN = 2.5;      // 감쇠(falloff)에 곱한다. 국소 중심 가까이는 바로 1이 된다
  static final float RELEASE_CURVE = 3;       // 스프링 = (1 - release)^CURVE. 클수록 오래 비어 있다
  static final float PRESENCE_RESPONSE = 0.18;
  static final float ACTIVATION_RESPONSE = 0.22;
  // 상태 색: 원인(움직임 감지, 손 효과)과 상관없이 입자 자신의 상태로 색을 정한다.
  // 색 = 제자리에서 벗어난 거리(heat). 제자리 → 초상화 팔레트, 조금 밀림 → 청록, 멀리 흩어짐 → 보라.
  // 밝기 = 지금 속도. 빠를수록 잠깐 하얗게 빛난다. 스프링이 제자리로 돌려놓는 동안 천천히 식는다.
  static final boolean STATE_COLOR = true;
  static final float HEAT_DISTANCE = 60;      // 이만큼(화면 px) 벗어나면 heat가 1
  static final float HEAT_RISE = 0.35;        // 달아오르는 속도 (60fps 한 프레임 기준 섞는 비율)
  static final float HEAT_COOL = 0.03;        // 식는 속도. 작을수록 색이 오래 남는다
  static final float HEAT_MIX = 0.85;         // heat가 1일 때 팔레트 색 위에 덮는 정도
  static final float FLASH_SPEED = 12;        // 이 속도(px/프레임)에서 하얀 빛이 최대
  static final float FLASH_MIX = 0.55;
  static final int FLASH_INK = 0xFFE9FFFC;
  // 상태 색 프리셋. 3~6 키로 바꾼다
  static final int COLOR_DUO = 0;        // 청록 → 보라
  static final int COLOR_TRIO = 1;       // 청록 → 보라 → 분홍
  static final int COLOR_SPECTRUM = 2;   // 입자마다 다른 색. heat와 입자 고유값을 섞어 고른다
  static final int COLOR_DIRECTION = 3;  // 밀려난 방향에 따라 색이 돈다
  static final float SPARSE_AMBIENT = 0.18;
  static final float BALANCED_AMBIENT = 0.38;
  static final float SPARSE_AMBIENT_ALPHA = 28;
  static final float BALANCED_AMBIENT_ALPHA = 42;
  static final float SPARSE_AMBIENT_SIZE = 1.15;
  static final float BALANCED_AMBIENT_SIZE = 1.35;
  static final float AMBIENT_FLOAT = 0.22;
  static final int POINTER_IDLE_MS = 140;
  static final int MAX_FORCES = 8;

  // 손동작 힘. HandEffects가 update() 전에 매 프레임 등록하고, update()가 끝나면 비운다.
  static final int FIELD_PUSH = 0;     // 중심에서 바깥으로 민다 (손바닥 바람, 검지 끝)
  static final int FIELD_GATHER = 1;   // 중심으로 끌어와 입자마다 다른 거리(core 안)에 머물게 한다 (집기, 주먹)
  static final int FIELD_BURST = 2;    // 그 프레임에 한 번만 바깥으로 튕긴다 (집기·주먹을 놓는 순간)
  static final int FIELD_SWEEP = 3;    // 정해진 방향으로 쓸어낸다 (휘두르기)
  // SWEEP이 진행 방향 말고 바깥으로도 미는 비율. 손이 지나간 선 위에 입자가 남지 않게 한다.
  static final float SWEEP_RADIAL = 0.4;
  // 손마다 손동작·휘두르기·터짐 3개, 양손 1개, 이어서 미는 터짐 최대 4개 (양손 실은 손마다의 집기 2개를 대신한다)
  static final int MAX_HAND_FIELDS = 12;
  // GATHER가 core보다 안쪽 입자를 밖으로 미는 정도. 0이면 한 점으로 뭉친다.
  static final float GATHER_INNER_PUSH = 0.35;

  final int[] PALETTE = {
    0xFF6D4AA8,
    0xFF9B72E8,
    0xFF4B8FE0,
    0xFF38E8D5,
    0xFFA5FFF2
  };

  PApplet app;
  PFont debugFont;
  Particle[] particles = new Particle[0];
  int count = 0;
  int drawn = 0;
  // 소리에 넘길 값: 이번 프레임에 움직인 입자들의 수, 속도, 방향, 위치
  int soundMoving = 0;
  float soundSpeedSum = 0;
  float soundXSum = 0;
  float soundX2Sum = 0;
  float soundVxSum = 0;
  float soundVySum = 0;
  float soundOutwardSum = 0; // 제자리에서 멀어지는 속도(+)와 돌아오는 속도(-)의 합
  int sourceWidth = -1;
  int sourceHeight = -1;
  float jitterSpan = 0;
  float lastSpacing = -1;
  float[] toneLut = new float[256];
  int[] inkLut = new int[256];
  float[] forceX = new float[MAX_FORCES];
  float[] forceY = new float[MAX_FORCES];
  float[] forceR = new float[MAX_FORCES];
  float[] forceS = new float[MAX_FORCES];
  int forceCount = 0;
  int lastPhysicsAt = 0;
  int lastPointerAt = 0;
  float lastPointerX = 0;
  float lastPointerY = 0;
  boolean pointerSeen = false;
  boolean scatterHeld = false;
  boolean pointerEnabled = false;
  boolean pointerHot = false;
  boolean motionHot = false;
  int visualPreset = 0;
  int motionCols = 0;
  int motionRows = 0;
  int motionTouched = 0;
  float[] motionWeight = new float[0];
  float[] motionOriginX = new float[0];
  float[] motionOriginY = new float[0];
  float[] motionPeak = new float[0];
  int[] motionTouch = new int[0];
  float[] motionSmooth = new float[0];   // 칸별 강도를 시간에 따라 부드럽게 만든 값
  int lastMotionAt = 0;
  float motionAddX = 0;
  float motionAddY = 0;
  float motionHit = 0;        // accumulateMotion이 계산한 감쇠. release에 쓴다
  // prepareMotion에서 motion.velocity로 정한다. 모든 칸에 같은 방향으로 걸린다.
  float sweepX = 0;
  float sweepY = 0;
  float radialScale = 1;
  // 손동작 힘 (화면 좌표)
  int[] handKind = new int[MAX_HAND_FIELDS];
  float[] handX = new float[MAX_HAND_FIELDS];
  float[] handY = new float[MAX_HAND_FIELDS];
  float[] handR = new float[MAX_HAND_FIELDS];
  float[] handS = new float[MAX_HAND_FIELDS];
  float[] handCore = new float[MAX_HAND_FIELDS];
  float[] handSwirl = new float[MAX_HAND_FIELDS];
  float[] handDirX = new float[MAX_HAND_FIELDS];
  float[] handDirY = new float[MAX_HAND_FIELDS];
  // 힘의 중심은 (handX, handY)~(handX2, handY2) 선분이다. 점 힘은 두 끝이 같다.
  float[] handX2 = new float[MAX_HAND_FIELDS];
  float[] handY2 = new float[MAX_HAND_FIELDS];
  int handFieldCount = 0;
  float handAddX = 0;
  float handAddY = 0;
  // 손이 잡혀 있는 동안 움직임 감지 힘을 줄여 손동작 힘과 다투지 않게 한다. HandEffects가 정한다.
  float motionScale = 1;
  int colorPreset = COLOR_DUO;
  int[] duoStops = {0xFF38E8D5, 0xFFA78BFA};
  int[] trioStops = {0xFF38E8D5, 0xFFA78BFA, 0xFFF472B6};
  int[] spectrumStops = {0xFF38E8D5, 0xFF60A5FA, 0xFFA78BFA, 0xFFF472B6, 0xFFFBBF24};
  int[] wheelStops = {0xFF38E8D5, 0xFFA78BFA, 0xFFF472B6, 0xFFFBBF24, 0xFF38E8D5};

  ParticleSystem(PApplet app) {
    this.app = app;
    debugFont = app.createFont("Monospaced", 13);
    for (int i = 0; i < 256; i++) {
      float t = app.pow(i / 255f, LUMA_GAMMA);
      toneLut[i] = t;
      inkLut[i] = paletteColor(t);
    }
  }

  int size() {
    return count;
  }

  void setScatterHeld(boolean held) {
    scatterHeld = held;
  }

  void setPointerEnabled(boolean enabled) {
    pointerEnabled = enabled;
  }

  void setVisualPreset(int preset) {
    visualPreset = preset == 1 ? 1 : 0;
    println("[VISUAL] Preset: " + visualPresetName());
  }

  void setColorPreset(int preset) {
    colorPreset = preset < COLOR_DUO || preset > COLOR_DIRECTION ? COLOR_DUO : preset;
    println("[COLOR] Preset: " + colorPresetName());
  }

  String colorPresetName() {
    if (colorPreset == COLOR_TRIO) return "TRIO";
    if (colorPreset == COLOR_SPECTRUM) return "SPECTRUM";
    if (colorPreset == COLOR_DIRECTION) return "DIRECTION";
    return "DUO";
  }

  // 입자 heat에 덮을 색. 얼마나 덮을지는 Particle.draw()가 heat로 정한다
  int stateInk(Particle particle) {
    float heat = particle.heat;
    if (colorPreset == COLOR_TRIO) return gradientInk(particle, trioStops, heat);
    if (colorPreset == COLOR_SPECTRUM) {
      return gradientInk(particle, spectrumStops, heat * 0.5f + particle.fieldRank * 0.5f);
    }
    if (colorPreset == COLOR_DIRECTION) {
      float ox = particle.position.x - particle.home.x;
      float oy = particle.position.y - particle.home.y;
      float turn = ((float) Math.atan2(oy, ox) + PApplet.PI) / PApplet.TWO_PI;
      return gradientInk(particle, wheelStops, turn);
    }
    // DUO: 앞 절반은 청록, 뒤 절반에서 보라로 넘어간다
    return gradientInk(particle, duoStops, (heat - 0.5f) * 2f);
  }

  int gradientInk(Particle particle, int[] stops, float t) {
    if (t <= 0) return stops[0];
    if (t >= 1) return stops[stops.length - 1];
    float at = t * (stops.length - 1);
    int i = (int) at;
    return particle.mixInk(stops[i], stops[i + 1], at - i);
  }

  String visualPresetName() {
    return visualPreset == 1 ? "BALANCED" : "SPARSE";
  }

  float ambientKeep() {
    return visualPreset == 1 ? BALANCED_AMBIENT : SPARSE_AMBIENT;
  }

  float ambientAlpha() {
    return visualPreset == 1 ? BALANCED_AMBIENT_ALPHA : SPARSE_AMBIENT_ALPHA;
  }

  float ambientSize() {
    return visualPreset == 1 ? BALANCED_AMBIENT_SIZE : SPARSE_AMBIENT_SIZE;
  }

  String motionLabel() {
    String label = "spring";
    if (scatterHeld && pointerHot) label = "spring + space + mouse";
    else if (scatterHeld) label = "spring + space";
    else if (pointerHot) label = "spring + mouse";
    if (motionHot) label += " + motion";
    if (handFieldCount > 0) label += " + hands";
    return label;
  }

  // 다음 update() 한 번만 적용된다. 좌표와 반지름은 화면 px다.
  // strength: PUSH·GATHER는 가속도, BURST는 속도에 더하는 양. core: GATHER가 입자를 머물게 하는 반지름.
  // swirl: GATHER에서 중심을 도는 힘 (부호가 방향).
  void addHandField(int kind, float x, float y, float radius, float strength, float core, float swirl) {
    if (handFieldCount >= MAX_HAND_FIELDS || radius <= 1f) return;
    if (strength != strength || x != x || y != y) return;
    int f = handFieldCount++;
    handKind[f] = kind;
    handX[f] = x;
    handY[f] = y;
    handR[f] = radius;
    handS[f] = strength;
    handCore[f] = core;
    handSwirl[f] = swirl;
    handDirX[f] = 0;
    handDirY[f] = 0;
    handX2[f] = x;
    handY2[f] = y;
  }

  // (x1, y1)~(x2, y2) 선분을 중심으로 하는 힘. 입자는 선분에서 가장 가까운 점을 기준으로 밀리거나 끌린다.
  // GATHER면 선을 따라 실처럼 모이고, BURST·PUSH면 선 전체에서 바깥으로 튕긴다 (양손 집기).
  void addLineField(int kind, float x1, float y1, float x2, float y2, float radius, float strength, float core) {
    if (x2 != x2 || y2 != y2) return;
    int before = handFieldCount;
    addHandField(kind, x1, y1, radius, strength, core, 0);
    if (handFieldCount == before) return;
    handX2[before] = x2;
    handY2[before] = y2;
  }

  // 휘두르기: (dirX, dirY) 방향(단위 벡터, 화면 기준)으로 쓸어낸다.
  void addSweepField(float x, float y, float radius, float strength, float dirX, float dirY) {
    float len = (float) Math.sqrt(dirX * dirX + dirY * dirY);
    if (len < 0.0001f) return;
    int before = handFieldCount;
    addHandField(FIELD_SWEEP, x, y, radius, strength, 0, 0);
    if (handFieldCount == before) return;
    handDirX[before] = dirX / len;
    handDirY[before] = dirY / len;
  }

  void setMotionScale(float scale) {
    motionScale = scale < 0 ? 0 : (scale > 1 ? 1 : scale);
  }

  void clearMotion() {
    motionHot = false;
    clearMotionField();
    for (int i = 0; i < motionSmooth.length; i++) motionSmooth[i] = 0;
    lastMotionAt = 0;
  }

  // 칸마다 한 번만 힘을 펼치고, 파티클은 home이 속한 칸을 한 번 읽는다.
  void prepareMotion(MotionDetector motion) {
    clearMotionField();
    if (motion == null || motion.grid == null || motion.cols < 1 || motion.rows < 1) return;
    prepareSweep(motion);
    int cols = motion.cols;
    int rows = motion.rows;
    int cells = cols * rows;
    if (motion.grid.length < cells) return;
    ensureMotionBuffers(cols, rows);

    float cell = MotionDetector.CELL_SIZE;
    float radius = MOTION_RADIUS;
    float radiusSq = radius * radius;
    int reach = (int) Math.ceil(radius / cell);
    if (reach < 1) reach = 1;
    float[] source = motion.grid;

    int now = app.millis();
    float step = lastMotionAt == 0 ? 1 : (now - lastMotionAt) / (1000f / 60f);
    lastMotionAt = now;
    if (step < 0) step = 1;
    if (step > 3) step = 3;
    float attack = 1f - (float) Math.pow(1f - MOTION_ATTACK, step);
    float decay = 1f - (float) Math.pow(1f - MOTION_DECAY, step);

    for (int row = 0; row < rows; row++) {
      int rowIndex = row * cols;
      float sourceY = (row + 0.5f) * cell;
      for (int col = 0; col < cols; col++) {
        int sourceIndex = rowIndex + col;
        float raw = source[sourceIndex];
        float smooth = motionSmooth[sourceIndex];
        smooth += (raw - smooth) * (raw > smooth ? attack : decay);
        if (smooth < 0.01f) smooth = 0;
        motionSmooth[sourceIndex] = smooth;
        float intensity = smooth;
        if (intensity < MOTION_MIN_INTENSITY) continue;
        float sourceX = (col + 0.5f) * cell;
        int row0 = row - reach;
        int row1 = row + reach;
        int col0 = col - reach;
        int col1 = col + reach;
        if (row0 < 0) row0 = 0;
        if (col0 < 0) col0 = 0;
        if (row1 >= rows) row1 = rows - 1;
        if (col1 >= cols) col1 = cols - 1;
        for (int ry = row0; ry <= row1; ry++) {
          float dy = sourceY - (ry + 0.5f) * cell;
          int base = ry * cols;
          for (int rx = col0; rx <= col1; rx++) {
            float dx = sourceX - (rx + 0.5f) * cell;
            float distSq = dx * dx + dy * dy;
            if (distSq > radiusSq) continue;
            float fall = 1f - (float) Math.sqrt(distSq) / radius;
            if (fall <= 0) continue;
            int index = base + rx;
            if (motionWeight[index] == 0 && motionPeak[index] == 0) {
              motionTouch[motionTouched] = index;
              motionTouched++;
            }
            float weight = intensity * fall;
            motionWeight[index] += weight;
            motionOriginX[index] += sourceX * weight;
            motionOriginY[index] += sourceY * weight;
            if (intensity > motionPeak[index]) motionPeak[index] = intensity;
          }
        }
      }
    }
    motionHot = motionTouched > 0;
  }

  // 빠를수록 움직이는 방향으로 더 쓸어낸다. MOTION_RADIAL_KEEP이 1보다 작으면 바깥으로 퍼지는 힘도 그만큼 줄인다.
  void prepareSweep(MotionDetector motion) {
    sweepX = 0;
    sweepY = 0;
    radialScale = 1;
    float speed = motion.speed();
    if (speed < MOTION_SWEEP_MIN_SPEED) return;
    float amount = (speed - MOTION_SWEEP_MIN_SPEED) / (MOTION_SWEEP_FULL_SPEED - MOTION_SWEEP_MIN_SPEED);
    if (amount > 1) amount = 1;
    sweepX = motion.velocity.x / speed * MOTION_SWEEP * amount;
    sweepY = motion.velocity.y / speed * MOTION_SWEEP * amount;
    radialScale = 1f - (1f - MOTION_RADIAL_KEEP) * amount;
  }

  // 다음 update() 한 번만 적용된다. 움직임 감지 쪽은 화면 좌표와 세기만 넘기면 된다.
  void pushAt(float screenX, float screenY, float radius, float strength) {
    if (forceCount >= MAX_FORCES || radius <= 1f) return;
    if (strength == 0 || strength != strength) return;
    forceX[forceCount] = screenX;
    forceY[forceCount] = screenY;
    forceR[forceCount] = radius;
    forceS[forceCount] = strength;
    forceCount++;
  }

  void update(CameraManager camera, BackgroundMask backgroundMask) {
    soundMoving = 0;
    soundSpeedSum = 0;
    soundXSum = 0;
    soundX2Sum = 0;
    soundVxSum = 0;
    soundVySum = 0;
    soundOutwardSum = 0;
    if (camera == null || !camera.pixelsReady()) {
      forceCount = 0;
      handFieldCount = 0;
      pointerHot = false;
      return;
    }

    int frameW = camera.frameWidth();
    int frameH = camera.frameHeight();
    if (frameW <= 0 || frameH <= 0) {
      forceCount = 0;
      handFieldCount = 0;
      pointerHot = false;
      return;
    }
    drawn = 0;
    boolean useMask = backgroundMask != null && backgroundMask.isReady();

    float originX = camera.frameToScreenX(0);
    float scaleX = (camera.frameToScreenX(frameW) - originX) / frameW;
    float originY = camera.frameToScreenY(0);
    float scaleY = (camera.frameToScreenY(frameH) - originY) / frameH;
    float spacing = app.min(app.abs(scaleX), app.abs(scaleY)) * SAMPLE_STEP;
    if (spacing <= 0) spacing = SAMPLE_STEP;

    boolean refreshColor = ensureGrid(frameW, frameH) || camera.hasNewFrame();
    boolean spacingChanged = app.abs(spacing - lastSpacing) > 0.5f;
    lastSpacing = spacing;
    jitterSpan = spacing * JITTER_AMOUNT;

    int[] pixels = null;
    if (refreshColor || spacingChanged) {
      PImage source = camera.frame();
      if (source != null) pixels = source.pixels;
    }

    int now = app.millis();
    float dt = lastPhysicsAt == 0 ? 1f / 60f : (now - lastPhysicsAt) / 1000f;
    lastPhysicsAt = now;
    if (dt < 0) dt = 1f / 60f;
    if (dt > MAX_DELTA) dt = MAX_DELTA;
    float step = dt * 60f;
    float damp = (float) Math.pow(DAMPING, step);
    float blend = PRESENCE_RESPONSE * step;
    if (blend > 1) blend = 1;
    float actBlend = ACTIVATION_RESPONSE * step;
    if (actBlend > 1) actBlend = 1;
    float heatRise = HEAT_RISE * step;
    if (heatRise > 1) heatRise = 1;
    float heatCool = HEAT_COOL * step;
    if (heatCool > 1) heatCool = 1;
    float keep = ambientKeep();
    pointerHot = pointerActive(now);

    float centerX = originX + scaleX * frameW * 0.5f;
    float centerY = originY + scaleY * frameH * 0.5f;
    float mouseX = app.mouseX;
    float mouseY = app.mouseY;
    float mouseR2 = MOUSE_RADIUS * MOUSE_RADIUS;
    float minX = -48;
    float minY = -48;
    float maxX = app.width + 48;
    float maxY = app.height + 48;
    boolean pushing = scatterHeld || pointerHot || forceCount > 0 || motionHot || handFieldCount > 0;

    for (int i = 0; i < count; i++) {
      Particle particle = particles[i];
      if (!camera.pixelInRange(particle.sampleX, particle.sampleY)) {
        particle.approachPresence(0, blend);
        particle.approachActivation(0, actBlend);
        particle.visible = false;
        continue;
      }

      float sx = originX + (particle.sampleX + 0.5f) * scaleX;
      float sy = originY + (particle.sampleY + 0.5f) * scaleY;
      if (sx < 0 || sy < 0 || sx > app.width || sy > app.height) {
        particle.approachPresence(0, blend);
        particle.approachActivation(0, actBlend);
        particle.visible = particle.activation > 0.03f || particle.fieldRank < keep;
        if (particle.visible) drawn++;
        continue;
      }

      float target = 1;
      if (useMask) {
        float coverage = backgroundMask.maskAt(particle.sampleX, particle.sampleY);
        target = coverage < MASK_DRAW_CUT ? 0 : coverage;
      }

      particle.place(sx, sy);
      particle.approachPresence(target, blend);
      particle.approachActivation(target, actBlend);
      if (STATE_COLOR) {
        float ox = particle.position.x - particle.home.x;
        float oy = particle.position.y - particle.home.y;
        float off2 = ox * ox + oy * oy;
        if (off2 > 1f || particle.heat > 0.003f) {
          float heatTarget = off2 > 1f ? (float) Math.sqrt(off2) / HEAT_DISTANCE : 0;
          particle.approachHeat(heatTarget, heatRise, heatCool);
        }
      }
      boolean lively = target > 0.03f || particle.presence > 0.03f || particle.speedSq > 0.05f;
      if (pixels != null && lively) {
        applySample(pixels, frameW, frameH, particle, spacing);
      }
      particle.visible = particle.fieldRank < keep || (particle.activation > 0.03f && particle.alpha > 1f);

      if (!lively) {
        if (particle.visible) drawn++;
        continue;
      }
      if (!particle.anchored) {
        if (particle.visible) drawn++;
        continue;
      }

      float releaseDecay = step / (60f * RELEASE_SECONDS);
      particle.release = particle.release > releaseDecay ? particle.release - releaseDecay : 0;
      float spring = SPRING_STRENGTH * (float) Math.pow(1f - particle.release, RELEASE_CURVE);
      float ax = (particle.home.x - particle.position.x) * spring;
      float ay = (particle.home.y - particle.position.y) * spring;

      if (scatterHeld && (target > 0.03f || particle.presence > 0.03f)) {
        float outwardX = particle.home.x - centerX;
        float outwardY = particle.home.y - centerY;
        float twist = particle.jitterX * 0.55f;
        float rx = outwardX - outwardY * twist;
        float ry = outwardY + outwardX * twist;
        float mag2 = rx * rx + ry * ry;
        float minMag = spacing * spacing;
        if (mag2 < minMag) {
          rx = particle.jitterX;
          ry = particle.jitterY;
          mag2 = rx * rx + ry * ry;
          if (mag2 < 0.01f) mag2 = 0.01f;
        }
        float inv = 1f / (float) Math.sqrt(mag2);
        float power = SPACE_FORCE * (0.75f + 0.4f * particle.sizeBias);
        ax += rx * inv * power;
        ay += ry * inv * power;
      }

      if (pointerHot) {
        float dx = particle.position.x - mouseX;
        float dy = particle.position.y - mouseY;
        float d2 = dx * dx + dy * dy;
        if (d2 < mouseR2 && d2 > 0.25f) {
          float falloff = 1f - d2 / mouseR2;
          falloff *= falloff;
          float inv = 1f / (float) Math.sqrt(d2);
          ax += dx * inv * MOUSE_FORCE * falloff;
          ay += dy * inv * MOUSE_FORCE * falloff;
        }
      }

      if (motionHot && particle.presence > 0.02f) {
        accumulateMotion(particle);
        ax += motionAddX * motionScale;
        ay += motionAddY * motionScale;
        float hit = motionHit * RELEASE_GAIN * motionScale;
        if (hit > 1) hit = 1;
        if (hit > particle.release) particle.release = hit;
      }

      if (forceCount > 0 && particle.presence > 0.02f) {
        float px = particle.position.x;
        float py = particle.position.y;
        for (int f = 0; f < forceCount; f++) {
          float dx = px - forceX[f];
          float dy = py - forceY[f];
          float radius = forceR[f];
          float r2 = radius * radius;
          float d2 = dx * dx + dy * dy;
          if (d2 >= r2 || d2 < 0.25f) continue;
          float falloff = 1f - d2 / r2;
          falloff *= falloff;
          float inv = 1f / (float) Math.sqrt(d2);
          ax += dx * inv * forceS[f] * falloff;
          ay += dy * inv * forceS[f] * falloff;
        }
      }

      if (handFieldCount > 0 && particle.presence > 0.02f) {
        applyHandFields(particle);
        ax += handAddX;
        ay += handAddY;
      }

      float homeX = particle.home.x - particle.position.x;
      float homeY = particle.home.y - particle.position.y;
      if (!pushing && homeX * homeX + homeY * homeY < 0.2f && particle.speedSq < 0.02f) {
        particle.position.x = particle.home.x;
        particle.position.y = particle.home.y;
        particle.velocity.x = 0;
        particle.velocity.y = 0;
        particle.acceleration.x = 0;
        particle.acceleration.y = 0;
        particle.speedSq = 0;
      } else {
        particle.stepPhysics(step, damp, ax, ay, MAX_SPEED, minX, minY, maxX, maxY);
      }
      if (particle.visible && particle.speedSq > SOUND_MIN_SPEED_SQ) {
        soundMoving++;
        soundSpeedSum += (float) Math.sqrt(particle.speedSq);
        float px = particle.position.x;
        soundXSum += px;
        soundX2Sum += px * px;
        float vx = particle.velocity.x;
        float vy = particle.velocity.y;
        soundVxSum += vx;
        soundVySum += vy;
        float ox = px - particle.home.x;
        float oy = particle.position.y - particle.home.y;
        float off2 = ox * ox + oy * oy;
        if (off2 > 0.25f) soundOutwardSum += (vx * ox + vy * oy) / (float) Math.sqrt(off2);
      }
      if (particle.visible) drawn++;
    }
    forceCount = 0;
    handFieldCount = 0;
  }

  void feedSound(GlassSound sound) {
    if (sound == null) return;
    if (soundMoving <= 0 || soundSpeedSum <= 0) {
      sound.silence();
      return;
    }
    float meanX = soundXSum / soundMoving;
    float varX = soundX2Sum / soundMoving - meanX * meanX;
    float spreadX = varX > 0 ? (float) Math.sqrt(varX) : 0;
    // 1이면 모두 한 방향으로 쓸려 가고, 0이면 사방으로 흩어진다
    float coherence = (float) Math.sqrt(soundVxSum * soundVxSum + soundVySum * soundVySum) / soundSpeedSum;
    // +1이면 모두 제자리에서 멀어지고, -1이면 모두 돌아오는 중
    float outward = soundOutwardSum / soundSpeedSum;
    sound.feed(soundMoving, drawn, soundSpeedSum / soundMoving, meanX, spreadX, coherence, outward, app.width);
  }

  // 등록된 손동작 힘을 입자 하나에 더한다. 가속도는 handAddX/Y로 돌려주고,
  // BURST는 속도를 바로 바꾼다. 힘에 닿은 입자는 release를 올려 스프링이 잠시 풀리게 한다.
  void applyHandFields(Particle particle) {
    handAddX = 0;
    handAddY = 0;
    float px = particle.position.x;
    float py = particle.position.y;
    for (int f = 0; f < handFieldCount; f++) {
      // 선분 위에서 가장 가까운 점. 점 힘이면 그 점 자체다
      float cx = handX[f];
      float cy = handY[f];
      float sx = handX2[f] - cx;
      float sy = handY2[f] - cy;
      float len2 = sx * sx + sy * sy;
      if (len2 > 0.01f) {
        float t = ((px - cx) * sx + (py - cy) * sy) / len2;
        if (t < 0) t = 0;
        if (t > 1) t = 1;
        cx += sx * t;
        cy += sy * t;
      }
      float dx = px - cx;
      float dy = py - cy;
      float radius = handR[f];
      float d2 = dx * dx + dy * dy;
      if (d2 >= radius * radius) continue;
      float dist = (float) Math.sqrt(d2);
      float fall = 1f - dist / radius;
      // 중심과 거의 겹치면 입자 고유값으로 방향을 정한다
      float dirX, dirY;
      if (dist > 0.5f) {
        dirX = dx / dist;
        dirY = dy / dist;
      } else {
        float jl = (float) Math.sqrt(particle.jitterX * particle.jitterX + particle.jitterY * particle.jitterY);
        if (jl < 0.001f) jl = 1;
        dirX = particle.jitterX / jl;
        dirY = particle.jitterY / jl;
      }
      float hit;
      int kind = handKind[f];
      if (kind == FIELD_PUSH) {
        float power = handS[f] * fall * fall;
        handAddX += dirX * power;
        handAddY += dirY * power;
        hit = fall * RELEASE_GAIN;
      } else if (kind == FIELD_GATHER) {
        // 입자마다 core 안의 다른 거리에 머물러 한 점이 아니라 빛 덩어리가 된다
        float rest = handCore[f] * (0.2f + 0.8f * particle.fieldRank);
        float pull = (dist - rest) / Math.max(handCore[f], 1f);
        if (pull > 1) pull = 1;
        if (pull < -GATHER_INNER_PUSH) pull = -GATHER_INNER_PUSH;
        float edge = fall * 4f;
        if (edge > 1) edge = 1;
        float power = handS[f] * pull * edge;
        handAddX -= dirX * power;
        handAddY -= dirY * power;
        float spin = handSwirl[f] * edge;
        handAddX += -dirY * spin;
        handAddY += dirX * spin;
        hit = edge;
      } else if (kind == FIELD_SWEEP) {
        float power = handS[f] * fall * fall;
        handAddX += (handDirX[f] + dirX * SWEEP_RADIAL) * power;
        handAddY += (handDirY[f] + dirY * SWEEP_RADIAL) * power;
        hit = fall * RELEASE_GAIN;
      } else {
        float impulse = handS[f] * fall;
        particle.velocity.x += dirX * impulse;
        particle.velocity.y += dirY * impulse;
        hit = 1;
      }
      if (hit > 1) hit = 1;
      if (hit > particle.release) particle.release = hit;
    }
  }

  boolean pointerActive(int now) {
    if (!pointerEnabled) return false;
    float mx = app.mouseX;
    float my = app.mouseY;
    if (mx < 0 || my < 0 || mx >= app.width || my >= app.height) return false;
    if (!pointerSeen) {
      pointerSeen = true;
      lastPointerX = mx;
      lastPointerY = my;
      return false;
    }
    float dx = mx - lastPointerX;
    float dy = my - lastPointerY;
    if (dx * dx + dy * dy > 0.36f) {
      lastPointerAt = now;
      lastPointerX = mx;
      lastPointerY = my;
    }
    return now - lastPointerAt < POINTER_IDLE_MS;
  }

  void draw() {
    float seconds = app.millis() * 0.001;
    float keep = ambientKeep();
    float alpha = ambientAlpha();
    float dia = ambientSize();
    app.noStroke();
    for (int i = 0; i < count; i++) {
      particles[i].draw(app, this, seconds, jitterSpan, keep, alpha, dia, AMBIENT_FLOAT);
    }
  }

  void drawDebug(BackgroundMask backgroundMask) {
    String stats = count + " particles    " + drawn + " shown    " + (int) app.frameRate + " fps";
    String motion = motionLabel();
    String state = backgroundMask == null ? "" : backgroundMask.statusLabel();
    String keys = "P Portrait    1 Sparse    2 Balanced    Space    Mouse    G Motion    T Hands    3-6 Color " + colorPresetName() + "    B V C R M H";

    app.noStroke();
    app.rectMode(PApplet.CORNER);
    app.textFont(debugFont);
    float boxW = app.max(app.textWidth(stats), app.max(app.textWidth(motion), app.textWidth(state))) + 28;
    app.fill(8, 13, 24, 210);
    app.rect(12, 12, boxW, 68);
    app.fill(#38E8D5);
    app.textAlign(PApplet.LEFT, PApplet.CENTER);
    app.text(stats, 24, 26);
    app.text(motion, 24, 46);
    if (state.length() > 0) app.text(state, 24, 66);

    app.fill(8, 13, 24, 210);
    app.rect(0, app.height - 36, app.width, 36);
    app.fill(#A78BFA);
    app.textAlign(PApplet.CENTER, PApplet.CENTER);
    app.text(keys, app.width / 2.0, app.height - 18);
  }

  void drawModeHint() {
    app.textFont(debugFont);
    app.fill(#A78BFA);
    app.textAlign(PApplet.RIGHT, PApplet.CENTER);
    app.text("P: Portrait", app.width - 24, 28);
  }

  void clearMotionField() {
    for (int i = 0; i < motionTouched; i++) {
      int index = motionTouch[i];
      motionWeight[index] = 0;
      motionOriginX[index] = 0;
      motionOriginY[index] = 0;
      motionPeak[index] = 0;
    }
    motionTouched = 0;
    motionHot = false;
  }

  void ensureMotionBuffers(int cols, int rows) {
    int needed = cols * rows;
    if (motionWeight.length == needed && motionCols == cols && motionRows == rows) return;
    motionWeight = new float[needed];
    motionOriginX = new float[needed];
    motionOriginY = new float[needed];
    motionPeak = new float[needed];
    motionTouch = new int[needed];
    motionSmooth = new float[needed];
    motionCols = cols;
    motionRows = rows;
    motionTouched = 0;
  }

  // home이 속한 칸의 국소 중심에서 바깥으로 밀고, motion.velocity 방향으로 쓸어낸다.
  // 입자마다 다른 회전(twist)과 크기별 힘 차이를 두지 않아, 같은 자리의 입자는 같은 방향으로 고르게 밀린다.
  void accumulateMotion(Particle particle) {
    motionAddX = 0;
    motionAddY = 0;
    motionHit = 0;
    float cell = MotionDetector.CELL_SIZE;
    int col = (int) (particle.home.x / cell);
    int row = (int) (particle.home.y / cell);
    if (col < 0 || row < 0 || col >= motionCols || row >= motionRows) return;
    int index = col + row * motionCols;
    float weight = motionWeight[index];
    float peak = motionPeak[index];
    if (weight <= 0.0001f || peak < MOTION_MIN_INTENSITY) return;

    float centerX = motionOriginX[index] / weight;
    float centerY = motionOriginY[index] / weight;
    float dx = particle.home.x - centerX;
    float dy = particle.home.y - centerY;
    float dist = (float) Math.sqrt(dx * dx + dy * dy);
    if (dist > MOTION_RADIUS) return;
    float falloff = 1f - dist / MOTION_RADIUS;
    falloff *= falloff;

    // 국소 중심과 거의 겹치면 바깥 방향이 정해지지 않는다. 임의 방향은 쓰지 않는다.
    float dirX = 0;
    float dirY = 0;
    if (dist >= 1f) {
      dirX = dx / dist;
      dirY = dy / dist;
    }

    // 손이 지나가는 선 위의 입자는 바깥 방향이 진행 방향과 거의 같아, 손을 따라 앞으로만 밀리고 선 위에 남는다.
    // 진행 방향의 좌우 중 가까운 쪽으로 꺾어 길을 가른다. 정확히 선 위면 입자 고유값으로 쪽을 고른다.
    float sweepLen = (float) Math.sqrt(sweepX * sweepX + sweepY * sweepY);
    if (MOTION_PART > 0 && sweepLen > 0.001f) {
      float sideX = -sweepY / sweepLen;
      float sideY = sweepX / sweepLen;
      float across = dirX * sideX + dirY * sideY;
      float side = across > 0.05f ? 1 : (across < -0.05f ? -1 : (particle.jitterX >= 0 ? 1 : -1));
      float bend = sweepLen / (MOTION_SWEEP * 0.3f);
      if (bend > 1) bend = 1;
      bend *= MOTION_PART;
      float bentX = dirX * (1f - bend) + sideX * side * bend;
      float bentY = dirY * (1f - bend) + sideY * side * bend;
      float bentLen = (float) Math.sqrt(bentX * bentX + bentY * bentY);
      if (bentLen > 0.0001f) {
        dirX = bentX / bentLen;
        dirY = bentY / bentLen;
      }
    }

    float power = MOTION_FORCE * peak * falloff * radialScale;
    motionAddX = dirX * power + sweepX * peak * falloff;
    motionAddY = dirY * power + sweepY * peak * falloff;
    motionHit = falloff;
  }

  boolean ensureGrid(int frameW, int frameH) {
    if (frameW == sourceWidth && frameH == sourceHeight && particles.length == count) return false;

    int cols = sampleCount(frameW);
    int rows = sampleCount(frameH);
    count = cols * rows;
    sourceWidth = frameW;
    sourceHeight = frameH;
    particles = new Particle[count];

    int index = 0;
    for (int py = SAMPLE_STEP / 2; py < frameH; py += SAMPLE_STEP) {
      for (int px = SAMPLE_STEP / 2; px < frameW; px += SAMPLE_STEP) {
        Particle particle = new Particle();
        particle.prepare(index, px, py);
        particles[index] = particle;
        index++;
      }
    }
    return true;
  }

  int sampleCount(int span) {
    if (span <= SAMPLE_STEP / 2) return 0;
    int samples = 0;
    for (int point = SAMPLE_STEP / 2; point < span; point += SAMPLE_STEP) {
      samples++;
    }
    return samples;
  }

  void applySample(int[] pixels, int frameW, int frameH, Particle particle, float spacing) {
    float luma = blurredLuma(pixels, frameW, frameH, particle.sampleX, particle.sampleY);
    int level = (int) (luma + 0.5f);
    if (level < 0) level = 0;
    if (level > 255) level = 255;
    float t = toneLut[level];

    float unit = spacing * (PARTICLE_SIZE / 6f);
    float sized = unit * particle.sizeBias * app.lerp(0.82, 1, t);
    if (particle.accent) sized *= 1.7;
    sized = app.constrain(sized, unit * 0.55f, spacing * 0.7f);

    float alpha = app.lerp(ALPHA_MIN, ALPHA_MAX, t);
    int ink = USE_SOURCE_COLOR
      ? sourceColor(pixels[particle.sampleY * frameW + particle.sampleX])
      : inkLut[level];
    particle.setAppearance(ink, sized, alpha);
  }

  float blurredLuma(int[] pixels, int frameW, int frameH, int x, int y) {
    int radius = BLUR_STRENGTH;
    int sum = 0;
    int weight = 0;
    int center = lumaAt(pixels, frameW, frameH, x, y);
    if (center >= 0) {
      sum += center * 2;
      weight += 2;
    }
    int east = lumaAt(pixels, frameW, frameH, x + radius, y);
    int west = lumaAt(pixels, frameW, frameH, x - radius, y);
    int south = lumaAt(pixels, frameW, frameH, x, y + radius);
    int north = lumaAt(pixels, frameW, frameH, x, y - radius);
    if (east >= 0) { sum += east; weight++; }
    if (west >= 0) { sum += west; weight++; }
    if (south >= 0) { sum += south; weight++; }
    if (north >= 0) { sum += north; weight++; }
    if (weight <= 0) return 0;
    return sum / (float) weight;
  }

  int lumaAt(int[] pixels, int frameW, int frameH, int x, int y) {
    if (x < 0 || y < 0 || x >= frameW || y >= frameH) return -1;
    int argb = pixels[y * frameW + x];
    int red = (argb >> 16) & 0xff;
    int green = (argb >> 8) & 0xff;
    int blue = argb & 0xff;
    return (red * 54 + green * 183 + blue * 19) >> 8;
  }

  int paletteColor(float t) {
    t = app.constrain(t, 0, 1);
    if (!PALETTE_SMOOTH) {
      int levels = app.max(2, BRIGHTNESS_LEVELS);
      int band = (int) (t * (levels - 1) + 0.5f);
      band = app.constrain(band, 0, levels - 1);
      t = band / (float) (levels - 1);
    }
    float scaled = t * (PALETTE.length - 1);
    int index = (int) scaled;
    if (index >= PALETTE.length - 1) return PALETTE[PALETTE.length - 1];
    return app.lerpColor(PALETTE[index], PALETTE[index + 1], scaled - index, app.RGB);
  }

  int sourceColor(int argb) {
    int red = app.constrain((argb >> 16) & 0xff, 0, 255);
    int green = app.constrain((argb >> 8) & 0xff, 0, 255);
    int blue = app.constrain(argb & 0xff, 0, 255);
    return app.color(red, green, blue);
  }

}

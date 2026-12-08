// GlassSound
//
// 입자가 움직일 때 "쏴르르르" 하고 유리 조각이 쓸리며 부딪치는 소리를 직접 합성한다.
// 녹음 파일과 외부 라이브러리 없이 javax.sound.sampled만 쓴다.
//
// 소리는 세 층이다.
// 1. 유리 알갱이: 짧게 울리고 사라지는 고음 몇 개를 겹친 "팅". 움직이는 입자가 많을수록 자주 난다.
//    음정 비율을 정수배에서 벗어나게 잡아서 종이 아니라 깨진 유리처럼 들린다.
// 2. 쓸림: 높은 대역만 남긴 잡음. 움직임 양을 따라 "쏴" 하고 깔린다.
// 3. 공간: 짧은 울림을 조금 섞어 알갱이 소리가 반짝이며 꼬리를 남긴다.
//
// 그리는 스레드는 feed()로 입자 움직임의 성격만 넘기고, 소리는 별도 daemon 스레드에서 만든다.
//
// 움직임 → 소리
//   양 (움직이는 입자 비율)        → 알갱이 수, 전체 크기
//   속도                           → 음 높이, 짧고 날카로움, "쏴" 잡음의 밝기
//   흩어짐(+) / 돌아옴(-)          → 흩어지면 밝고 바삭하게, 돌아오면 낮고 길게 울리는 맑은 소리
//   한 방향 쓸림 / 사방 흩어짐     → 쓸리면 "쏴아" 잡음과 고른 음, 흩어지면 서로 부딪치는 겹친 "팅팅"
//   퍼진 폭                        → 좌우로 넓게 퍼지는 정도
//   빠르다가 갑자기 느려짐         → 마지막 조각들이 "찰랑" 하고 부딪치며 멈춤

import javax.sound.sampled.AudioFormat;
import javax.sound.sampled.AudioSystem;
import javax.sound.sampled.SourceDataLine;

class GlassSound implements Runnable {
  // ---- 조절 값 ----
  static final float MASTER_VOLUME = 0.55f;
  static final float MAX_GRAIN_RATE = 420;     // 움직임이 가장 클 때 초당 알갱이 수
  static final float ONSET_GRAINS = 60;        // 움직임이 갑자기 늘 때 한꺼번에 더하는 알갱이 수 (최대)
  static final float GRAIN_LOW_HZ = 2300;      // 알갱이 기본음 범위
  static final float GRAIN_HIGH_HZ = 6800;
  static final float GRAIN_DECAY_MIN = 0.025f; // 알갱이가 사라지는 시간(초) 범위
  static final float GRAIN_DECAY_MAX = 0.16f;
  static final float WASH_LEVEL = 0.10f;       // 쓸리는 잡음 크기
  static final float SPACE_MIX = 0.22f;        // 울림 섞는 양
  // 화면 입자 중 이만큼(비율)이 움직이면 소리가 가장 크다
  static final float FULL_MOVING_SHARE = 0.10f;
  static final float SPEED_PITCH = 0.35f;      // 빠를 때 음이 올라가는 정도 (0이면 그대로)
  static final float RETURN_PITCH = 0.65f;     // 돌아올 때 음 높이 배수 (1이면 그대로)
  static final float RETURN_RING = 2.2f;       // 돌아올 때 울림 길이 배수
  static final float CLASH_DOUBLE = 0.55f;     // 사방으로 흩어질 때 두 조각이 연달아 부딪칠 확률
  static final float SETTLE_GRAINS = 14;       // 갑자기 멈출 때 더하는 마지막 조각 수 (최대)

  static final int RATE = 44100;
  static final int BLOCK = 256;
  static final int VOICES = 160;
  static final int PARTIALS = 3;

  SourceDataLine line;
  Thread worker;
  volatile boolean running = false;
  volatile boolean muted = false;
  boolean failed = false;

  // 그리는 스레드 → 소리 스레드
  volatile float targetActivity = 0;
  volatile float targetSpeed = 0;
  volatile float targetPan = 0;
  volatile float targetWidth = 0.5f;
  volatile float targetCoherence = 0;
  volatile float targetOutward = 0;

  // 소리 스레드 안에서만 쓰는 값
  float activity = 0;
  float speed = 0;
  float pan = 0;
  float stereoWidth = 0.5f;
  float coherence = 0;
  float outward = 0;
  float lastActivity = 0;
  float energyPeak = 0;
  float settleDebt = 0;
  float spawnDebt = 0;
  float gain = 0;
  float washLow = 0;
  float washPrev = 0;
  float washBand = 0;
  java.util.Random random = new java.util.Random();

  // 알갱이: 감쇠하는 사인을 점화식 y[n] = c*y[n-1] - d*y[n-2]로 만든다
  boolean[] alive = new boolean[VOICES];
  float[] coefC = new float[VOICES * PARTIALS];
  float[] coefD = new float[VOICES * PARTIALS];
  float[] y1 = new float[VOICES * PARTIALS];
  float[] y2 = new float[VOICES * PARTIALS];
  float[] level = new float[VOICES];      // 가장 낮은 부분음의 남은 크기 (소멸 판단)
  float[] decayPerSample = new float[VOICES];
  float[] gainL = new float[VOICES];
  float[] gainR = new float[VOICES];
  int[] attackLeft = new int[VOICES];
  int[] delayLeft = new int[VOICES];      // 이 샘플 수만큼 기다렸다가 울린다 (연달아 부딪치는 조각)

  // 공간: 채널마다 감쇠 콤 필터 두 개
  float[][] combBuf = new float[4][];
  int[] combPos = new int[4];
  float[] combLow = new float[4];

  float[] mixL = new float[BLOCK];
  float[] mixR = new float[BLOCK];
  byte[] bytes = new byte[BLOCK * 4];

  GlassSound() {
    int[] lengths = { 1117, 1277, 1188, 1356 }; // 약 25~31ms, 좌우를 조금 다르게
    for (int i = 0; i < 4; i++) combBuf[i] = new float[lengths[i]];
  }

  void start() {
    try {
      AudioFormat format = new AudioFormat(RATE, 16, 2, true, false);
      line = AudioSystem.getSourceDataLine(format);
      line.open(format, BLOCK * 4 * 8);
      line.start();
      running = true;
      worker = new Thread(this, "glass-sound");
      worker.setDaemon(true);
      worker.setPriority(Thread.MAX_PRIORITY);
      worker.start();
      println("[SOUND] glass sound started");
    } catch (Throwable problem) {
      failed = true;
      running = false;
      println("[SOUND] disabled: " + problem.getClass().getSimpleName() + ": " + problem.getMessage());
    }
  }

  void stop() {
    running = false;
    try {
      if (worker != null) worker.join(300);
    } catch (InterruptedException ignored) {
    }
    if (line != null) {
      line.stop();
      line.close();
      line = null;
    }
  }

  void toggleMute() {
    muted = !muted;
    println("[SOUND] " + (muted ? "muted" : "on"));
  }

  // moving: 움직이는 입자 수, total: 화면 입자 수, meanSpeed: 평균 속도(px/프레임),
  // meanX / spreadX: 움직이는 입자의 평균 x와 퍼진 정도(표준편차),
  // coherence: 0(사방) ~ 1(한 방향), outward: -1(돌아옴) ~ +1(흩어짐), screenW: 화면 폭
  void feed(int moving, int total, float meanSpeed, float meanX, float spreadX, float coherence, float outward, float screenW) {
    if (total <= 0 || moving <= 0) {
      silence();
      return;
    }
    float share = moving / (total * FULL_MOVING_SHARE);
    if (share > 1) share = 1;
    targetActivity = (float) Math.sqrt(share);
    targetSpeed = clamp(meanSpeed / ParticleSystem.MAX_SPEED, 0, 1);
    targetPan = screenW > 0 ? clamp(meanX / screenW * 2 - 1, -1, 1) : 0;
    targetWidth = screenW > 0 ? clamp(spreadX / screenW * 3.5f, 0.15f, 1) : 0.5f;
    targetCoherence = clamp(coherence, 0, 1);
    targetOutward = clamp(outward, -1, 1);
  }

  float clamp(float v, float lo, float hi) {
    return v < lo ? lo : (v > hi ? hi : v);
  }

  void silence() {
    targetActivity = 0;
    targetSpeed = 0;
  }

  public void run() {
    while (running) {
      try {
        renderBlock();
        line.write(bytes, 0, bytes.length);
      } catch (Throwable problem) {
        println("[SOUND] stopped: " + problem.getClass().getSimpleName() + ": " + problem.getMessage());
        running = false;
      }
    }
  }

  void renderBlock() {
    float blockSeconds = BLOCK / (float) RATE;

    // 값이 갑자기 튀지 않게 블록마다 다가간다. 올라갈 때는 빠르게, 내려갈 때는 천천히.
    float a = targetActivity;
    activity += (a - activity) * (a > activity ? 0.35f : 0.06f);
    speed += (targetSpeed - speed) * 0.2f;
    pan += (targetPan - pan) * 0.1f;
    stereoWidth += (targetWidth - stereoWidth) * 0.1f;
    coherence += (targetCoherence - coherence) * 0.15f;
    outward += (targetOutward - outward) * 0.12f;
    float scatter = outward > 0 ? outward : 0;
    float settle = outward < 0 ? -outward : 0;
    float wantGain = muted ? 0 : MASTER_VOLUME;
    gain += (wantGain - gain) * 0.08f;

    // 알갱이를 만든다. 움직임이 갑자기 커지면 "촤르륵" 하고 한꺼번에 더 부딪친다.
    float onset = activity - lastActivity;
    lastActivity = activity;
    // 흩어질 때는 촘촘하게, 돌아올 때는 드문드문. 한 방향으로 쓸릴 때는 알갱이보다 "쏴" 잡음이 앞선다.
    float rate = MAX_GRAIN_RATE * activity * (0.55f + 0.45f * speed)
      * (1f + 0.35f * scatter - 0.55f * settle) * (1.1f - 0.35f * coherence);
    spawnDebt += rate * blockSeconds * (0.6f + random.nextFloat() * 0.8f);
    if (onset > 0.02f) spawnDebt += onset * ONSET_GRAINS * (0.6f + 0.6f * scatter);
    int spawnGuard = 0;
    while (spawnDebt >= 1 && spawnGuard++ < 64) {
      spawnDebt -= 1;
      spawnGrain(0, false);
      // 사방으로 흩어질 때는 조각끼리 부딪쳐서 바로 뒤에 한 번 더 울린다
      if (random.nextFloat() < CLASH_DOUBLE * (1 - coherence) * (0.4f + 0.6f * speed)) {
        spawnGrain(RATE / 200 + random.nextInt(RATE / 45), false);
      }
    }
    if (activity < 0.002f) spawnDebt = 0;

    // 빠르게 움직이다 갑자기 느려지면 마지막 조각들이 "찰랑" 하고 부딪치며 멈춘다
    float energy = activity * (0.3f + 0.7f * speed);
    if (energy > energyPeak) energyPeak = energy;
    else energyPeak += (energy - energyPeak) * 0.04f;
    float drop = energyPeak - energy;
    if (drop > 0.12f && energyPeak > 0.25f) {
      settleDebt += drop * SETTLE_GRAINS;
      energyPeak = energy;
    }
    while (settleDebt >= 1) {
      settleDebt -= 1;
      spawnGrain(random.nextInt(RATE / 6), true);
    }

    for (int i = 0; i < BLOCK; i++) {
      mixL[i] = 0;
      mixR[i] = 0;
    }

    // 1. 유리 알갱이
    for (int v = 0; v < VOICES; v++) {
      if (!alive[v]) continue;
      int base = v * PARTIALS;
      float gl = gainL[v];
      float gr = gainR[v];
      int attack = attackLeft[v];
      int wait = delayLeft[v];
      int startAt = wait < BLOCK ? wait : BLOCK;
      delayLeft[v] = wait - startAt;
      if (startAt >= BLOCK) continue;
      for (int i = startAt; i < BLOCK; i++) {
        float sum = 0;
        for (int p = 0; p < PARTIALS; p++) {
          int k = base + p;
          float y = coefC[k] * y1[k] - coefD[k] * y2[k];
          y2[k] = y1[k];
          y1[k] = y;
          sum += y;
        }
        if (attack > 0) {
          // 1ms 남짓한 아주 짧은 시작으로 딸깍 소리를 줄인다
          sum *= 1f - attack / 48f;
          attack--;
        }
        mixL[i] += sum * gl;
        mixR[i] += sum * gr;
      }
      attackLeft[v] = attack;
      level[v] *= (float) Math.pow(decayPerSample[v], BLOCK - startAt);
      if (level[v] < 0.0006f) alive[v] = false;
    }

    // 2. 쓸리는 잡음: 고역 통과 후 살짝 대역을 모아 "쏴" 소리로
    // 한 방향으로 쓸릴수록 크고, 빠를수록 밝고, 돌아올 때는 작고 부드럽다
    float washAmp = WASH_LEVEL * activity * (float) Math.sqrt(activity) * (0.5f + 0.5f * speed)
      * (0.55f + 0.9f * coherence) * (1f - 0.5f * settle);
    float washL = 0.5f - pan * 0.25f;
    float washR = 0.5f + pan * 0.25f;
    float lowCut = 0.22f + 0.25f * speed;          // 클수록 낮은 소리를 더 걷어내 밝아진다
    float highCut = 0.75f - 0.3f * settle - 0.15f * (1 - speed); // 작을수록 높은 쇳소리를 누른다
    for (int i = 0; i < BLOCK; i++) {
      float white = random.nextFloat() * 2 - 1;
      washLow += (white - washLow) * lowCut;
      float high = white - washLow;
      washBand += (high - washBand) * highCut;
      float flutter = 0.75f + 0.25f * (float) Math.sin(washPrev);
      washPrev += 0.0009f + random.nextFloat() * 0.0012f;
      float n = washBand * washAmp * flutter;
      mixL[i] += n * washL * (0.9f + random.nextFloat() * 0.2f);
      mixR[i] += n * washR * (0.9f + random.nextFloat() * 0.2f);
    }

    // 3. 공간 + 출력
    int out = 0;
    for (int i = 0; i < BLOCK; i++) {
      float dryL = mixL[i];
      float dryR = mixR[i];
      float wetL = comb(0, dryL) + comb(1, dryL);
      float wetR = comb(2, dryR) + comb(3, dryR);
      float l = (dryL + wetL * SPACE_MIX) * gain;
      float r = (dryR + wetR * SPACE_MIX) * gain;
      // 부드럽게 눌러서 겹쳐도 찢어지지 않게
      l = l / (1 + Math.abs(l));
      r = r / (1 + Math.abs(r));
      int sl = (int) (l * 32000);
      int sr = (int) (r * 32000);
      bytes[out++] = (byte) sl;
      bytes[out++] = (byte) (sl >> 8);
      bytes[out++] = (byte) sr;
      bytes[out++] = (byte) (sr >> 8);
    }
  }

  float comb(int index, float input) {
    float[] buf = combBuf[index];
    int pos = combPos[index];
    float delayed = buf[pos];
    combLow[index] += (delayed - combLow[index]) * 0.45f; // 꼬리의 고음을 조금씩 깎는다
    buf[pos] = input + combLow[index] * 0.72f;
    combPos[index] = pos + 1 >= buf.length ? 0 : pos + 1;
    return delayed;
  }

  // delay: 몇 샘플 뒤에 울릴지. chime: 멈출 때 나는 맑고 긴 조각
  void spawnGrain(int delay, boolean chime) {
    int v = -1;
    float quietest = Float.MAX_VALUE;
    for (int i = 0; i < VOICES; i++) {
      if (!alive[i]) {
        v = i;
        break;
      }
      if (level[i] < quietest) {
        quietest = level[i];
        v = i;
      }
    }
    if (v < 0) return;

    float scatter = outward > 0 ? outward : 0;
    float settle = outward < 0 ? -outward : 0;

    // 빠를수록 더 높고 짧은 조각이 많이 난다. 한 방향으로 쓸릴 때는 음이 한데 모이고,
    // 사방으로 흩어질 때는 높낮이가 넓게 퍼진다.
    float center = 0.3f + speed * SPEED_PITCH + scatter * 0.12f;
    float range = 0.35f + 0.5f * (1 - coherence);
    float u = center + (random.nextFloat() - 0.5f) * range + (random.nextFloat() - 0.5f) * range * 0.5f;
    u = clamp(u, 0, 1);
    float baseHz = GRAIN_LOW_HZ * (float) Math.pow(GRAIN_HIGH_HZ / GRAIN_LOW_HZ, u);
    // 돌아오는 중이면 낮아진다
    baseHz *= 1f + (RETURN_PITCH - 1f) * settle;
    float decay = GRAIN_DECAY_MIN + (GRAIN_DECAY_MAX - GRAIN_DECAY_MIN) * random.nextFloat() * random.nextFloat();
    decay *= (1.15f - speed * 0.45f) * (1f - 0.25f * scatter) * (1f + (RETURN_RING - 1f) * settle);

    // 대부분은 작고 가끔 또렷한 조각. 빠를수록 또렷한 조각이 조금 더 많다.
    float loud = random.nextFloat();
    loud = 0.05f + loud * loud * loud * (0.26f + 0.12f * speed);
    if (delay > 0) loud *= 0.6f + random.nextFloat() * 0.3f;

    // 깨진 유리라서 부분음 비율이 조각마다 다르다. 돌아올 때와 멈출 때는 덜 어긋나 더 맑게 울린다.
    float clean = chime ? 0.85f : settle * 0.6f;
    float r2 = 2.3f + random.nextFloat() * 0.7f;
    float r3 = 4.1f + random.nextFloat() * 1.6f;
    r2 += (2.76f - r2) * clean;
    r3 += (5.40f - r3) * clean;
    if (chime) {
      baseHz = GRAIN_LOW_HZ * (1.3f + random.nextFloat() * 1.2f);
      decay = GRAIN_DECAY_MAX * (1.2f + random.nextFloat() * 1.3f);
      loud = 0.07f + random.nextFloat() * 0.1f;
    }
    float[] ratio = { 1f, r2, r3 };
    float[] amp = { 1f, 0.45f + random.nextFloat() * 0.3f, 0.2f + random.nextFloat() * 0.25f };
    float[] decayScale = { 1f, 0.6f, 0.38f };
    int base = v * PARTIALS;
    for (int p = 0; p < PARTIALS; p++) {
      float hz = baseHz * ratio[p];
      if (hz > RATE * 0.45f) hz = RATE * 0.45f;
      float w = 2 * PI * hz / RATE;
      float tau = decay * decayScale[p];
      float rr = (float) Math.exp(-1.0 / (tau * RATE));
      int k = base + p;
      coefC[k] = 2 * rr * (float) Math.cos(w);
      coefD[k] = rr * rr;
      y2[k] = 0;
      y1[k] = loud * amp[p] * (float) Math.sin(w);
    }
    level[v] = loud;
    decayPerSample[v] = (float) Math.exp(-1.0 / (decay * RATE));
    attackLeft[v] = 48;
    delayLeft[v] = delay;

    float place = pan * 0.6f + (random.nextFloat() * 2 - 1) * stereoWidth;
    if (place < -1) place = -1;
    if (place > 1) place = 1;
    float angle = (place + 1) * 0.25f * PI;
    gainL[v] = (float) Math.cos(angle);
    gainR[v] = (float) Math.sin(angle);
    alive[v] = true;
  }
}

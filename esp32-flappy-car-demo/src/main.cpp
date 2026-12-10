#include <Arduino.h>
#include <Wire.h>
#include <U8g2lib.h>

#define OLED_SDA_PIN 21
#define OLED_SCL_PIN 22
#define OLED_USE_SH1106 0

#if OLED_USE_SH1106
U8G2_SH1106_128X64_NONAME_F_HW_I2C display(U8G2_R0, U8X8_PIN_NONE);
#else
U8G2_SSD1306_128X64_NONAME_F_HW_I2C display(U8G2_R0, U8X8_PIN_NONE);
#endif

namespace {

constexpr uint32_t FRAME_INTERVAL_MS = 80;
constexpr float OBSTACLE_SPEED = 0.045f;
constexpr uint8_t CAR_X = 22;
constexpr uint8_t GAP_HEIGHT = 18;

uint32_t lastFrameAt = 0;
float obstacleX = 132.0f;
uint8_t gapTop = 24;
uint16_t demoScore = 0;
bool obstacleCounted = false;

void drawCar(int y) {
  display.drawTriangle(CAR_X - 1, y + 3, CAR_X - 8, y, CAR_X - 6, y + 5);
  display.drawBox(CAR_X - 5, y + 3, 16, 5);
  display.drawBox(CAR_X - 1, y, 9, 5);
  display.drawBox(CAR_X + 1, y + 1, 4, 2);
  display.drawDisc(CAR_X - 1, y + 8, 2);
  display.drawDisc(CAR_X + 8, y + 8, 2);
}

void drawObstacle(int x) {
  const int gapBottom = gapTop + GAP_HEIGHT;
  display.drawTriangle(x, 14, x - 5, gapTop, x + 5, gapTop);
  display.drawHLine(x - 5, gapTop, 11);
  display.drawTriangle(x, gapBottom, x - 5, 52, x + 5, 52);
  display.drawHLine(x - 5, 52, 11);
}

void drawAttractScreen(uint32_t now) {
  display.clearBuffer();
  display.setFont(u8g2_font_6x10_tf);
  display.drawStr(0, 10, "FLAPPY CAR");

  char scoreText[8];
  snprintf(scoreText, sizeof(scoreText), "S:%02u",
           static_cast<unsigned int>(demoScore % 100));
  display.setFont(u8g2_font_5x8_tf);
  display.drawStr(100, 9, scoreText);
  display.drawHLine(0, 12, 128);

  const int carY = 29 + static_cast<int>(sinf(now * 0.004f) * 4.0f);
  drawObstacle(static_cast<int>(obstacleX));
  drawCar(carY);

  display.drawHLine(0, 53, 128);
  for (int x = 4; x < 128; x += 18) {
    display.drawHLine(x, 57, 8);
  }

  display.setFont(u8g2_font_5x8_tf);
  display.drawStr(27, 64, "SCAN QR & PLAY!");
  display.sendBuffer();
}

}  // namespace

void setup() {
  Wire.begin(OLED_SDA_PIN, OLED_SCL_PIN);
  display.begin();
  Wire.setClock(400000);
  display.setContrast(200);
  randomSeed(micros());
  gapTop = random(21, 31);
  drawAttractScreen(millis());
}

void loop() {
  const uint32_t now = millis();
  if (now - lastFrameAt < FRAME_INTERVAL_MS) {
    return;
  }

  const uint32_t elapsed = min<uint32_t>(now - lastFrameAt, 150);
  lastFrameAt = now;
  obstacleX -= OBSTACLE_SPEED * elapsed;

  if (!obstacleCounted && obstacleX + 5 < CAR_X - 5) {
    ++demoScore;
    obstacleCounted = true;
  }

  if (obstacleX < -6) {
    obstacleX = 132.0f;
    gapTop = random(21, 31);
    obstacleCounted = false;
  }

  drawAttractScreen(now);
}

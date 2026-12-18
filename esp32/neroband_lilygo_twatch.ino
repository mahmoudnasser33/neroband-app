/*
 * NeroBand — LILYGO T-Watch (ESP32 / ESP32-S3) BLE Companion Sketch
 * ------------------------------------------------------------------
 * Broadcasts live telemetry JSON to the NeroBand Flutter mobile app
 * and receives vibration commands ("VIBRATE", "ALARM", "ALERT", "TEST").
 *
 * Service UUID:   4fafc201-1fb5-459e-8fcc-c5c9c331914b
 * Telemetry UUID: beb5483e-36e1-4688-b7f5-ea07361b26a8 (Notify)
 * Command UUID:   beb5483e-36e1-4688-b7f5-ea07361b26a9 (Write)
 *
 * Payload format (JSON):
 *   {"hr":76,"spo2":98,"steps":6420,"sleep":440,"bat":82}
 */

#include <BLEDevice.h>
#include <BLEServer.h>
#include <BLEUtils.h>
#include <BLE2902.h>

#define DEVICE_NAME        "NeroBand-Watch"
#define SERVICE_UUID       "4fafc201-1fb5-459e-8fcc-c5c9c331914b"
#define TELEMETRY_CHAR_UUID "beb5483e-36e1-4688-b7f5-ea07361b26a8"
#define COMMAND_CHAR_UUID   "beb5483e-36e1-4688-b7f5-ea07361b26a9"

BLEServer* pServer = nullptr;
BLECharacteristic* pTelemetryChar = nullptr;
BLECharacteristic* pCommandChar = nullptr;
bool deviceConnected = false;

// Example sensor variables — replace with real MAX30102 / BMA423 / AXP2101 readings
int heartRate = 76;
int spo2 = 98;
int steps = 6420;
int sleepMinutes = 440; // 7h 20m
int batteryPct = 82;

void triggerHapticFeedback(const String& pattern) {
  Serial.print("[NeroBand] Vibration command received: ");
  Serial.println(pattern);
  // On LILYGO T-Watch S3, call: watch.setWaveform(0, 14); watch.run();
  // Or drive your vibration motor GPIO pin here.
}

class ServerCallbacks : public BLEServerCallbacks {
  void onConnect(BLEServer* server) override {
    deviceConnected = true;
    Serial.println("[NeroBand] Phone connected.");
  }
  void onDisconnect(BLEServer* server) override {
    deviceConnected = false;
    Serial.println("[NeroBand] Phone disconnected. Restarting advertising...");
    BLEDevice::startAdvertising();
  }
};

class CommandCallbacks : public BLECharacteristicCallbacks {
  void onWrite(BLECharacteristic* pChar) override {
    String cmd = pChar->getValue().c_str();
    if (cmd.length() > 0) {
      triggerHapticFeedback(cmd);
    }
  }
};

void setup() {
  Serial.begin(115200);
  Serial.println("Starting NeroBand BLE Server...");

  BLEDevice::init(DEVICE_NAME);
  pServer = BLEDevice::createServer();
  pServer->setCallbacks(new ServerCallbacks());

  BLEService* pService = pServer->createService(SERVICE_UUID);

  pTelemetryChar = pService->createCharacteristic(
    TELEMETRY_CHAR_UUID,
    BLECharacteristic::PROPERTY_READ | BLECharacteristic::PROPERTY_NOTIFY
  );
  pTelemetryChar->addDescriptor(new BLE2902());

  pCommandChar = pService->createCharacteristic(
    COMMAND_CHAR_UUID,
    BLECharacteristic::PROPERTY_WRITE
  );
  pCommandChar->setCallbacks(new CommandCallbacks());

  pService->start();

  BLEAdvertising* pAdvertising = BLEDevice::getAdvertising();
  pAdvertising->addServiceUUID(SERVICE_UUID);
  pAdvertising->setScanResponse(true);
  BLEDevice::startAdvertising();

  Serial.println("NeroBand is advertising via BLE.");
}

void loop() {
  if (deviceConnected) {
    // Replace with real sensor reads from MAX30102 / BMA423 / AXP2101
    heartRate = 74 + random(-3, 4);
    steps += random(0, 2);

    String json = "{\"hr\":" + String(heartRate) +
                  ",\"spo2\":" + String(spo2) +
                  ",\"steps\":" + String(steps) +
                  ",\"sleep\":" + String(sleepMinutes) +
                  ",\"bat\":" + String(batteryPct) + "}";

    pTelemetryChar->setValue(json.c_str());
    pTelemetryChar->notify();
    Serial.println("[NeroBand] Sent: " + json);
  }
  delay(2000);
}

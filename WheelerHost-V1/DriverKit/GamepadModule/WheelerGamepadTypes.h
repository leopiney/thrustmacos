#ifndef WheelerGamepadDriver_Impl_h
#define WheelerGamepadDriver_Impl_h

#include <stdint.h>

// Gamepad state structure sent from daemon via user client
struct WheelerGamepadState {
    int16_t leftStickX;      // -32768 to 32767
    int16_t leftStickY;
    int16_t rightStickX;
    int16_t rightStickY;
    uint8_t leftTrigger;     // 0 to 255
    uint8_t rightTrigger;
    uint16_t buttons;        // Button bitmask
    uint8_t dpad;            // 0-7 directions, 0x0F = center
} __attribute__((packed));

// User client method selectors
enum {
    kWheelerMethodUpdateState = 0,
    kWheelerMethodGetState = 1,
    kWheelerMethodCount
};

// HID report (matches the report descriptor)
struct WheelerHIDReport {
    uint8_t leftStickX;      // 0-255, center 128
    uint8_t leftStickY;
    uint8_t rightStickX;
    uint8_t rightStickY;
    uint8_t leftTrigger;     // 0-255
    uint8_t rightTrigger;
    uint16_t buttons;        // 16 button bits
    uint8_t hatAndPad;       // lower 4 = hat (0-7, 0xF=center), upper 4 = padding
} __attribute__((packed));

#endif

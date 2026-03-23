#ifndef WheelerGamepadDriver_Impl_h
#define WheelerGamepadDriver_Impl_h

#include <stdint.h>

// User client method selectors
enum {
    kWheelerMethodUpdateState = 0,
    kWheelerMethodGetState = 1,
    kWheelerMethodCount
};

// Raw HID report — 9 bytes, passed straight from daemon to handleReport().
// Field names match HID usages. The app builds this report; driver is a passthrough.
//
// Xbox controller mapping (confirmed by gamepad tester):
//   Z  → Left Trigger,  Rz → Right Trigger
//   Brake → Right Stick X,  Accelerator → Right Stick Y
//
// Button order (HID Buttons 1-16):
//   1=A, 2=B, 3=X, 4=Y, 5=LB, 6=RB, 7=Back, 8=Start, 9=LSB, 10=RSB, 11=Guide
//
// Hat switch: 0=N, 1=NE, 2=E, 3=SE, 4=S, 5=SW, 6=W, 7=NW, 0xF=center
struct WheelerHIDReport {
    uint8_t x;               // byte 0: Left Stick X  (0-255, 128=center)
    uint8_t y;               // byte 1: Left Stick Y  (0-255, 128=center)
    uint8_t z;               // byte 2: Left Trigger   (0-255, 0=released)
    uint8_t rz;              // byte 3: Right Trigger  (0-255, 0=released)
    uint8_t brake;           // byte 4: Right Stick X  (0-255, 128=center)
    uint8_t accelerator;     // byte 5: Right Stick Y  (0-255, 128=center)
    uint16_t buttons;        // bytes 6-7: 16 button bits
    uint8_t hatAndPad;       // byte 8: lower 4 = hat, upper 4 = padding
} __attribute__((packed));

#endif

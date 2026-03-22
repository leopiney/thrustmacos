#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <signal.h>
#include <math.h>
#include <unistd.h>
#include <IOKit/hid/IOHIDKeys.h>
#include <IOKit/IOReturn.h>
#include <CoreFoundation/CoreFoundation.h>

// IOHIDUserDevice is a private API but symbols are exported in IOKit.framework
typedef struct __IOHIDUserDevice * IOHIDUserDeviceRef;

extern IOHIDUserDeviceRef IOHIDUserDeviceCreate(
    CFAllocatorRef allocator,
    CFDictionaryRef properties
);

extern void IOHIDUserDeviceScheduleWithRunLoop(
    IOHIDUserDeviceRef device,
    CFRunLoopRef runLoop,
    CFStringRef runLoopMode
);

extern void IOHIDUserDeviceUnscheduleFromRunLoop(
    IOHIDUserDeviceRef device,
    CFRunLoopRef runLoop,
    CFStringRef runLoopMode
);

extern IOReturn IOHIDUserDeviceHandleReport(
    IOHIDUserDeviceRef device,
    const uint8_t *report,
    CFIndex reportLength
);

// Xbox-style gamepad HID Report Descriptor
static const uint8_t kReportDescriptor[] = {
    0x05, 0x01,        // Usage Page (Generic Desktop Ctrls)
    0x09, 0x05,        // Usage (Game Pad)
    0xA1, 0x01,        // Collection (Application)

    // Left Stick
    0x09, 0x01,        //   Usage (Pointer)
    0xA1, 0x00,        //   Collection (Physical)
    0x09, 0x30,        //     Usage (X)
    0x09, 0x31,        //     Usage (Y)
    0x15, 0x00,        //     Logical Minimum (0)
    0x26, 0xFF, 0x00,  //     Logical Maximum (255)
    0x75, 0x08,        //     Report Size (8)
    0x95, 0x02,        //     Report Count (2)
    0x81, 0x02,        //     Input (Data,Var,Abs)
    0xC0,              //   End Collection

    // Right Stick
    0x09, 0x01,        //   Usage (Pointer)
    0xA1, 0x00,        //   Collection (Physical)
    0x09, 0x32,        //     Usage (Z)
    0x09, 0x35,        //     Usage (Rz)
    0x15, 0x00,        //     Logical Minimum (0)
    0x26, 0xFF, 0x00,  //     Logical Maximum (255)
    0x75, 0x08,        //     Report Size (8)
    0x95, 0x02,        //     Report Count (2)
    0x81, 0x02,        //     Input (Data,Var,Abs)
    0xC0,              //   End Collection

    // Triggers
    0x05, 0x02,        //   Usage Page (Simulation Controls)
    0x09, 0xC5,        //     Usage (Brake) - Left Trigger
    0x09, 0xC4,        //     Usage (Accelerator) - Right Trigger
    0x15, 0x00,        //     Logical Minimum (0)
    0x26, 0xFF, 0x00,  //     Logical Maximum (255)
    0x75, 0x08,        //     Report Size (8)
    0x95, 0x02,        //     Report Count (2)
    0x81, 0x02,        //     Input (Data,Var,Abs)

    // Buttons (16)
    0x05, 0x09,        //   Usage Page (Button)
    0x19, 0x01,        //   Usage Minimum (Button 1)
    0x29, 0x10,        //   Usage Maximum (Button 16)
    0x15, 0x00,        //   Logical Minimum (0)
    0x25, 0x01,        //   Logical Maximum (1)
    0x75, 0x01,        //   Report Size (1)
    0x95, 0x10,        //   Report Count (16)
    0x81, 0x02,        //   Input (Data,Var,Abs)

    // Hat switch (D-pad)
    0x05, 0x01,        //   Usage Page (Generic Desktop Ctrls)
    0x09, 0x39,        //   Usage (Hat switch)
    0x15, 0x00,        //   Logical Minimum (0)
    0x25, 0x07,        //   Logical Maximum (7)
    0x35, 0x00,        //   Physical Minimum (0)
    0x46, 0x3B, 0x01,  //   Physical Maximum (315)
    0x65, 0x14,        //   Unit (Eng Rot:Angular Pos)
    0x75, 0x04,        //   Report Size (4)
    0x95, 0x01,        //   Report Count (1)
    0x81, 0x42,        //   Input (Data,Var,Abs,Null)

    // Padding
    0x75, 0x04,        //   Report Size (4)
    0x95, 0x01,        //   Report Count (1)
    0x81, 0x01,        //   Input (Const)

    0xC0               // End Collection
};

// Report: 10 bytes matching descriptor
typedef struct __attribute__((packed)) {
    uint8_t leftStickX;
    uint8_t leftStickY;
    uint8_t rightStickX;
    uint8_t rightStickY;
    uint8_t leftTrigger;
    uint8_t rightTrigger;
    uint16_t buttons;
    uint8_t hatAndPad;   // lower nibble = hat, upper = pad
} GamepadReport;

static volatile int g_running = 1;

void sig_handler(int s) { (void)s; g_running = 0; }

int main(void) {
    printf("=== Virtual Gamepad via IOHIDUserDevice ===\n");
    printf("Creating virtual Xbox-style gamepad...\n\n");

    CFMutableDictionaryRef props = CFDictionaryCreateMutable(
        kCFAllocatorDefault, 0,
        &kCFTypeDictionaryKeyCallBacks,
        &kCFTypeDictionaryValueCallBacks
    );

    int vid = 0x045E, pid = 0x028E, ver = 0x0110, cc = 0, loc = 0x99000000;
    CFNumberRef nVid = CFNumberCreate(NULL, kCFNumberIntType, &vid);
    CFNumberRef nPid = CFNumberCreate(NULL, kCFNumberIntType, &pid);
    CFNumberRef nVer = CFNumberCreate(NULL, kCFNumberIntType, &ver);
    CFNumberRef nCc  = CFNumberCreate(NULL, kCFNumberIntType, &cc);
    CFNumberRef nLoc = CFNumberCreate(NULL, kCFNumberIntType, &loc);

    CFDictionarySetValue(props, CFSTR(kIOHIDVendorIDKey), nVid);
    CFDictionarySetValue(props, CFSTR(kIOHIDProductIDKey), nPid);
    CFDictionarySetValue(props, CFSTR(kIOHIDVersionNumberKey), nVer);
    CFDictionarySetValue(props, CFSTR(kIOHIDCountryCodeKey), nCc);
    CFDictionarySetValue(props, CFSTR(kIOHIDLocationIDKey), nLoc);
    CFDictionarySetValue(props, CFSTR(kIOHIDProductKey), CFSTR("Virtual Xbox Controller"));
    CFDictionarySetValue(props, CFSTR(kIOHIDManufacturerKey), CFSTR("ThrustMacos Bridge"));
    CFDictionarySetValue(props, CFSTR(kIOHIDTransportKey), CFSTR("USB"));
    CFDictionarySetValue(props, CFSTR(kIOHIDSerialNumberKey), CFSTR("THRUSTMACOS001"));

    CFDataRef desc = CFDataCreate(NULL, kReportDescriptor, sizeof(kReportDescriptor));
    CFDictionarySetValue(props, CFSTR(kIOHIDReportDescriptorKey), desc);

    IOHIDUserDeviceRef device = IOHIDUserDeviceCreate(kCFAllocatorDefault, props);
    CFRelease(nVid); CFRelease(nPid); CFRelease(nVer); CFRelease(nCc); CFRelease(nLoc);
    CFRelease(desc); CFRelease(props);

    if (!device) {
        fprintf(stderr, "ERROR: Failed to create IOHIDUserDevice!\n");
        fprintf(stderr, "Try: sudo ./virtual_gamepad_test\n");
        return 1;
    }

    printf("Virtual gamepad created!\n");
    printf(">> Check System Settings > Game Controllers NOW <<\n");
    printf("Running for 120 seconds (Ctrl+C to stop)...\n\n");

    IOHIDUserDeviceScheduleWithRunLoop(device, CFRunLoopGetMain(), kCFRunLoopDefaultMode);

    signal(SIGINT, sig_handler);
    signal(SIGTERM, sig_handler);

    GamepadReport report = {0};
    report.leftStickX = 128;
    report.leftStickY = 128;
    report.rightStickX = 128;
    report.rightStickY = 128;
    report.hatAndPad = 0x0F;

    double phase = 0;
    int count = 0;

    while (g_running && count < 120 * 60) {
        phase += 0.03;
        report.leftStickX = (uint8_t)(128 + (int)(sin(phase) * 30));
        report.leftStickY = (uint8_t)(128 + (int)(cos(phase) * 30));

        IOReturn ret = IOHIDUserDeviceHandleReport(device, (const uint8_t*)&report, sizeof(report));

        if (count % 120 == 0) {
            printf("\r  LStick:(%3d,%3d) RStick:(%3d,%3d) LT:%3d RT:%3d Btns:0x%04X Hat:%X  ret=0x%x   ",
                   report.leftStickX, report.leftStickY,
                   report.rightStickX, report.rightStickY,
                   report.leftTrigger, report.rightTrigger,
                   report.buttons, report.hatAndPad & 0x0F, ret);
            fflush(stdout);
        }

        count++;
        usleep(16666);
    }

    printf("\n\nCleaning up...\n");
    IOHIDUserDeviceUnscheduleFromRunLoop(device, CFRunLoopGetMain(), kCFRunLoopDefaultMode);
    CFRelease(device);
    printf("Done!\n");
    return 0;
}

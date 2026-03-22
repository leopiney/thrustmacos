#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <signal.h>
#include <math.h>
#include <unistd.h>
#include <dlfcn.h>
#include <IOKit/hid/IOHIDKeys.h>
#include <IOKit/IOReturn.h>
#include <CoreFoundation/CoreFoundation.h>

// Private API declarations
typedef struct __IOHIDUserDevice * IOHIDUserDeviceRef;

typedef IOHIDUserDeviceRef (*IOHIDUserDeviceCreateFunc)(CFAllocatorRef, CFDictionaryRef);
typedef IOHIDUserDeviceRef (*IOHIDUserDeviceCreateWithPropertiesFunc)(CFAllocatorRef, CFDictionaryRef, CFDictionaryRef);
typedef void (*IOHIDUserDeviceScheduleFunc)(IOHIDUserDeviceRef, CFRunLoopRef, CFStringRef);
typedef void (*IOHIDUserDeviceUnscheduleFunc)(IOHIDUserDeviceRef, CFRunLoopRef, CFStringRef);
typedef IOReturn (*IOHIDUserDeviceHandleReportFunc)(IOHIDUserDeviceRef, const uint8_t *, CFIndex);

// Simple gamepad descriptor
static const uint8_t kReportDescriptor[] = {
    0x05, 0x01,        // Usage Page (Generic Desktop)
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
    0x05, 0x02,        //   Usage Page (Simulation)
    0x09, 0xC5,        //     Usage (Brake)
    0x09, 0xC4,        //     Usage (Accelerator)
    0x15, 0x00,        //     Logical Minimum (0)
    0x26, 0xFF, 0x00,  //     Logical Maximum (255)
    0x75, 0x08,        //     Report Size (8)
    0x95, 0x02,        //     Report Count (2)
    0x81, 0x02,        //     Input (Data,Var,Abs)

    // Buttons (16)
    0x05, 0x09,        //   Usage Page (Button)
    0x19, 0x01,        //   Usage Minimum (1)
    0x29, 0x10,        //   Usage Maximum (16)
    0x15, 0x00,        //   Logical Minimum (0)
    0x25, 0x01,        //   Logical Maximum (1)
    0x75, 0x01,        //   Report Size (1)
    0x95, 0x10,        //   Report Count (16)
    0x81, 0x02,        //   Input (Data,Var,Abs)

    // Hat switch
    0x05, 0x01,        //   Usage Page (Generic Desktop)
    0x09, 0x39,        //   Usage (Hat switch)
    0x15, 0x00,        //   Logical Minimum (0)
    0x25, 0x07,        //   Logical Maximum (7)
    0x35, 0x00,        //   Physical Minimum (0)
    0x46, 0x3B, 0x01,  //   Physical Maximum (315)
    0x65, 0x14,        //   Unit (Degrees)
    0x75, 0x04,        //   Report Size (4)
    0x95, 0x01,        //   Report Count (1)
    0x81, 0x42,        //   Input (Data,Var,Abs,Null)

    0x75, 0x04,        //   Report Size (4)
    0x95, 0x01,        //   Report Count (1)
    0x81, 0x01,        //   Input (Const)

    0xC0               // End Collection
};

typedef struct __attribute__((packed)) {
    uint8_t leftStickX;
    uint8_t leftStickY;
    uint8_t rightStickX;
    uint8_t rightStickY;
    uint8_t leftTrigger;
    uint8_t rightTrigger;
    uint16_t buttons;
    uint8_t hatAndPad;
} GamepadReport;

static volatile int g_running = 1;
void sig_handler(int s) { (void)s; g_running = 0; }

int main(void) {
    printf("=== Virtual Gamepad Test v2 ===\n");
    printf("Report descriptor size: %zu bytes\n", sizeof(kReportDescriptor));
    printf("Report size: %zu bytes\n\n", sizeof(GamepadReport));

    // Load functions dynamically
    void *iokit = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_LAZY);
    if (!iokit) { fprintf(stderr, "Failed to load IOKit\n"); return 1; }

    IOHIDUserDeviceCreateFunc createFn = dlsym(iokit, "IOHIDUserDeviceCreate");
    IOHIDUserDeviceCreateWithPropertiesFunc createWithPropsFn = dlsym(iokit, "IOHIDUserDeviceCreateWithProperties");
    IOHIDUserDeviceScheduleFunc scheduleFn = dlsym(iokit, "IOHIDUserDeviceScheduleWithRunLoop");
    IOHIDUserDeviceUnscheduleFunc unscheduleFn = dlsym(iokit, "IOHIDUserDeviceUnscheduleFromRunLoop");
    IOHIDUserDeviceHandleReportFunc handleReportFn = dlsym(iokit, "IOHIDUserDeviceHandleReport");

    printf("Create:          %p\n", (void*)createFn);
    printf("CreateWithProps: %p\n", (void*)createWithPropsFn);
    printf("HandleReport:    %p\n", (void*)handleReportFn);
    printf("Schedule:        %p\n\n", (void*)scheduleFn);

    // Build properties
    CFMutableDictionaryRef props = CFDictionaryCreateMutable(
        kCFAllocatorDefault, 0,
        &kCFTypeDictionaryKeyCallBacks,
        &kCFTypeDictionaryValueCallBacks
    );

    int vid = 0x045E, pid = 0x028E, ver = 0x0100;
    CFNumberRef nVid = CFNumberCreate(NULL, kCFNumberIntType, &vid);
    CFNumberRef nPid = CFNumberCreate(NULL, kCFNumberIntType, &pid);
    CFNumberRef nVer = CFNumberCreate(NULL, kCFNumberIntType, &ver);

    CFDictionarySetValue(props, CFSTR(kIOHIDVendorIDKey), nVid);
    CFDictionarySetValue(props, CFSTR(kIOHIDProductIDKey), nPid);
    CFDictionarySetValue(props, CFSTR(kIOHIDVersionNumberKey), nVer);
    CFDictionarySetValue(props, CFSTR(kIOHIDProductKey), CFSTR("Virtual Xbox Controller"));
    CFDictionarySetValue(props, CFSTR(kIOHIDManufacturerKey), CFSTR("ThrustMacos"));
    CFDictionarySetValue(props, CFSTR(kIOHIDTransportKey), CFSTR("Virtual"));

    CFDataRef desc = CFDataCreate(NULL, kReportDescriptor, sizeof(kReportDescriptor));
    CFDictionarySetValue(props, CFSTR(kIOHIDReportDescriptorKey), desc);

    IOHIDUserDeviceRef device = NULL;

    // Try method 1: IOHIDUserDeviceCreate
    printf("Attempt 1: IOHIDUserDeviceCreate... ");
    if (createFn) {
        device = createFn(kCFAllocatorDefault, props);
    }
    printf("%s\n", device ? "SUCCESS" : "FAILED");

    // Try method 2: IOHIDUserDeviceCreateWithProperties
    if (!device && createWithPropsFn) {
        printf("Attempt 2: IOHIDUserDeviceCreateWithProperties... ");
        device = createWithPropsFn(kCFAllocatorDefault, props, NULL);
        printf("%s\n", device ? "SUCCESS" : "FAILED");
    }

    // Try method 3: without vendor/product spoofing
    if (!device) {
        printf("Attempt 3: with generic vendor/product IDs... ");
        int gvid = 0x1234, gpid = 0x5678;
        CFNumberRef ngVid = CFNumberCreate(NULL, kCFNumberIntType, &gvid);
        CFNumberRef ngPid = CFNumberCreate(NULL, kCFNumberIntType, &gpid);
        CFDictionarySetValue(props, CFSTR(kIOHIDVendorIDKey), ngVid);
        CFDictionarySetValue(props, CFSTR(kIOHIDProductIDKey), ngPid);

        if (createFn) device = createFn(kCFAllocatorDefault, props);
        if (!device && createWithPropsFn) device = createWithPropsFn(kCFAllocatorDefault, props, NULL);
        printf("%s\n", device ? "SUCCESS" : "FAILED");
        CFRelease(ngVid); CFRelease(ngPid);
    }

    // Try method 4: minimal properties
    if (!device) {
        printf("Attempt 4: minimal properties (only descriptor)... ");
        CFMutableDictionaryRef minProps = CFDictionaryCreateMutable(
            kCFAllocatorDefault, 0,
            &kCFTypeDictionaryKeyCallBacks,
            &kCFTypeDictionaryValueCallBacks
        );
        CFDictionarySetValue(minProps, CFSTR(kIOHIDReportDescriptorKey), desc);

        if (createFn) device = createFn(kCFAllocatorDefault, minProps);
        if (!device && createWithPropsFn) device = createWithPropsFn(kCFAllocatorDefault, minProps, NULL);
        printf("%s\n", device ? "SUCCESS" : "FAILED");
        CFRelease(minProps);
    }

    CFRelease(nVid); CFRelease(nPid); CFRelease(nVer); CFRelease(desc); CFRelease(props);

    if (!device) {
        fprintf(stderr, "\nAll attempts failed.\n");
        fprintf(stderr, "On macOS 15+, IOHIDUserDevice may require:\n");
        fprintf(stderr, "  - com.apple.developer.hid.virtual.device entitlement\n");
        fprintf(stderr, "  - Or a DriverKit system extension\n");
        fprintf(stderr, "\nTrying to sign binary with entitlement...\n");
        fprintf(stderr, "Run: codesign -s - --entitlements entitlements.plist ./virtual_gamepad_v2\n");
        return 1;
    }

    printf("\nVirtual gamepad created! Check System Settings > Game Controllers.\n");
    printf("Running for 60 seconds (Ctrl+C to stop)...\n\n");

    scheduleFn(device, CFRunLoopGetMain(), kCFRunLoopDefaultMode);
    signal(SIGINT, sig_handler);
    signal(SIGTERM, sig_handler);

    GamepadReport report = {128, 128, 128, 128, 0, 0, 0, 0x0F};
    double phase = 0;
    int count = 0;

    while (g_running && count < 60 * 60) {
        phase += 0.03;
        report.leftStickX = (uint8_t)(128 + (int)(sin(phase) * 30));
        report.leftStickY = (uint8_t)(128 + (int)(cos(phase) * 30));

        handleReportFn(device, (const uint8_t*)&report, sizeof(report));

        if (count % 120 == 0) {
            printf("\r  LStick:(%3d,%3d) running... count=%d   ",
                   report.leftStickX, report.leftStickY, count);
            fflush(stdout);
        }
        count++;
        usleep(16666);
    }

    printf("\n\nDone.\n");
    unscheduleFn(device, CFRunLoopGetMain(), kCFRunLoopDefaultMode);
    CFRelease(device);
    return 0;
}

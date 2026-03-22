#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <signal.h>
#include <math.h>
#include <unistd.h>
#include <dlfcn.h>
#include <mach/mach.h>
#include <IOKit/IOKitLib.h>
#include <IOKit/hid/IOHIDKeys.h>
#include <IOKit/IOReturn.h>
#include <CoreFoundation/CoreFoundation.h>

// Private API declarations with all known variants
typedef struct __IOHIDUserDevice *IOHIDUserDeviceRef;
typedef IOReturn (*IOHIDUserDeviceHandleReportFunc)(IOHIDUserDeviceRef, const uint8_t *, CFIndex);

// Simple gamepad descriptor — deliberately minimal
static const uint8_t kSimpleDescriptor[] = {
    0x05, 0x01,       // Usage Page (Generic Desktop)
    0x09, 0x05,       // Usage (Game Pad)
    0xA1, 0x01,       // Collection (Application)
    0x05, 0x01,       //   Usage Page (Generic Desktop)
    0x09, 0x30,       //   Usage (X)
    0x09, 0x31,       //   Usage (Y)
    0x15, 0x00,       //   Logical Min (0)
    0x26, 0xFF, 0x00, //   Logical Max (255)
    0x75, 0x08,       //   Report Size (8)
    0x95, 0x02,       //   Report Count (2)
    0x81, 0x02,       //   Input (Data,Var,Abs)
    0x05, 0x09,       //   Usage Page (Button)
    0x19, 0x01,       //   Usage Min (1)
    0x29, 0x04,       //   Usage Max (4)
    0x15, 0x00,       //   Logical Min (0)
    0x25, 0x01,       //   Logical Max (1)
    0x75, 0x01,       //   Report Size (1)
    0x95, 0x04,       //   Report Count (4)
    0x81, 0x02,       //   Input (Data,Var,Abs)
    0x75, 0x04,       //   Report Size (4)
    0x95, 0x01,       //   Report Count (1)
    0x81, 0x01,       //   Input (Const)
    0xC0              // End Collection
};

int main(void) {
    printf("=== Virtual Gamepad Diagnostic v3 ===\n");
    printf("UID: %d, EUID: %d\n", getuid(), geteuid());
    printf("SIP status check...\n");
    system("csrutil status 2>&1");
    printf("\n");

    void *iokit = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_LAZY);
    if (!iokit) { fprintf(stderr, "Cannot load IOKit\n"); return 1; }

    // Try all known function names
    const char *createNames[] = {
        "IOHIDUserDeviceCreate",
        "IOHIDUserDeviceCreateWithProperties",
        "IOHIDUserDeviceCreateWithOptions",
        "_IOHIDUserDeviceCreate",
        NULL
    };

    printf("Looking for creation functions:\n");
    for (int i = 0; createNames[i]; i++) {
        void *fn = dlsym(iokit, createNames[i]);
        printf("  %s: %p\n", createNames[i], fn);
    }
    printf("\n");

    // Get the main create function
    typedef IOHIDUserDeviceRef (*CreateFn)(CFAllocatorRef, CFDictionaryRef);
    typedef IOHIDUserDeviceRef (*CreateWithPropsFn)(CFAllocatorRef, CFDictionaryRef, CFDictionaryRef);

    CreateFn createFn = (CreateFn)dlsym(iokit, "IOHIDUserDeviceCreate");
    CreateWithPropsFn createWithPropsFn = (CreateWithPropsFn)dlsym(iokit, "IOHIDUserDeviceCreateWithProperties");

    // Try with different property combinations
    struct TestCase {
        const char *name;
        int vid, pid;
        const char *product;
        const char *transport;
        const uint8_t *desc;
        size_t descLen;
    } tests[] = {
        {"Minimal (only descriptor)", 0, 0, NULL, NULL, kSimpleDescriptor, sizeof(kSimpleDescriptor)},
        {"Generic IDs", 0x1234, 0x5678, "Test Gamepad", "Virtual", kSimpleDescriptor, sizeof(kSimpleDescriptor)},
        {"Xbox IDs + USB", 0x045E, 0x028E, "Xbox Controller", "USB", kSimpleDescriptor, sizeof(kSimpleDescriptor)},
        {"Generic + Bluetooth", 0x1234, 0x5678, "BT Gamepad", "Bluetooth", kSimpleDescriptor, sizeof(kSimpleDescriptor)},
        {NULL, 0, 0, NULL, NULL, NULL, 0}
    };

    IOHIDUserDeviceRef device = NULL;

    for (int t = 0; tests[t].name && !device; t++) {
        printf("Test %d: %s\n", t+1, tests[t].name);

        CFMutableDictionaryRef props = CFDictionaryCreateMutable(
            kCFAllocatorDefault, 0,
            &kCFTypeDictionaryKeyCallBacks,
            &kCFTypeDictionaryValueCallBacks
        );

        CFDataRef desc = CFDataCreate(NULL, tests[t].desc, tests[t].descLen);
        CFDictionarySetValue(props, CFSTR(kIOHIDReportDescriptorKey), desc);

        if (tests[t].vid) {
            CFNumberRef nVid = CFNumberCreate(NULL, kCFNumberIntType, &tests[t].vid);
            CFNumberRef nPid = CFNumberCreate(NULL, kCFNumberIntType, &tests[t].pid);
            CFDictionarySetValue(props, CFSTR(kIOHIDVendorIDKey), nVid);
            CFDictionarySetValue(props, CFSTR(kIOHIDProductIDKey), nPid);
            CFRelease(nVid); CFRelease(nPid);
        }
        if (tests[t].product) {
            CFStringRef prod = CFStringCreateWithCString(NULL, tests[t].product, kCFStringEncodingUTF8);
            CFDictionarySetValue(props, CFSTR(kIOHIDProductKey), prod);
            CFRelease(prod);
        }
        if (tests[t].transport) {
            CFStringRef trans = CFStringCreateWithCString(NULL, tests[t].transport, kCFStringEncodingUTF8);
            CFDictionarySetValue(props, CFSTR(kIOHIDTransportKey), trans);
            CFRelease(trans);
        }

        // Try IOHIDUserDeviceCreate
        if (createFn) {
            device = createFn(kCFAllocatorDefault, props);
            printf("  IOHIDUserDeviceCreate: %s\n", device ? "SUCCESS!" : "failed");
        }

        // Try IOHIDUserDeviceCreateWithProperties
        if (!device && createWithPropsFn) {
            device = createWithPropsFn(kCFAllocatorDefault, props, NULL);
            printf("  IOHIDUserDeviceCreateWithProperties(NULL): %s\n", device ? "SUCCESS!" : "failed");
        }

        // Try with empty options dict
        if (!device && createWithPropsFn) {
            CFDictionaryRef emptyOpts = CFDictionaryCreate(NULL, NULL, NULL, 0,
                &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
            device = createWithPropsFn(kCFAllocatorDefault, props, emptyOpts);
            printf("  IOHIDUserDeviceCreateWithProperties(empty): %s\n", device ? "SUCCESS!" : "failed");
            CFRelease(emptyOpts);
        }

        CFRelease(desc);
        CFRelease(props);
    }

    if (!device) {
        printf("\n--- ALL CREATION ATTEMPTS FAILED ---\n");
        printf("\nChecking IOKit services for existing virtual HID...\n");

        io_iterator_t iterator;
        kern_return_t kr = IOServiceGetMatchingServices(
            kIOMainPortDefault,
            IOServiceMatching("IOHIDUserDevice"),
            &iterator
        );
        if (kr == KERN_SUCCESS) {
            io_service_t service;
            int count = 0;
            while ((service = IOIteratorNext(iterator)) != 0) {
                count++;
                IOObjectRelease(service);
            }
            IOObjectRelease(iterator);
            printf("  Found %d IOHIDUserDevice services in IOKit\n", count);
        } else {
            printf("  No IOHIDUserDevice class found in IOKit registry\n");
        }

        // Check if the IOHIDResource driver is loaded
        kr = IOServiceGetMatchingServices(
            kIOMainPortDefault,
            IOServiceMatching("IOHIDResource"),
            &iterator
        );
        if (kr == KERN_SUCCESS) {
            io_service_t service;
            int count = 0;
            while ((service = IOIteratorNext(iterator)) != 0) {
                count++;
                IOObjectRelease(service);
            }
            IOObjectRelease(iterator);
            printf("  Found %d IOHIDResource services (required kernel support)\n", count);
        } else {
            printf("  IOHIDResource NOT FOUND - kernel support may be missing!\n");
        }

        printf("\nThis API requires IOHIDResource kernel support.\n");
        printf("On macOS 26+, this may need the com.apple.developer.hid.virtual.device\n");
        printf("entitlement with a proper Apple-issued provisioning profile,\n");
        printf("OR a DriverKit system extension approach.\n");
        return 1;
    }

    printf("\n=== SUCCESS! Virtual device created! ===\n");
    printf("Sending reports for 30 seconds...\n");

    typedef void (*ScheduleFn)(IOHIDUserDeviceRef, CFRunLoopRef, CFStringRef);
    ScheduleFn scheduleFn = (ScheduleFn)dlsym(iokit, "IOHIDUserDeviceScheduleWithRunLoop");
    IOHIDUserDeviceHandleReportFunc handleFn = (IOHIDUserDeviceHandleReportFunc)dlsym(iokit, "IOHIDUserDeviceHandleReport");

    if (scheduleFn) scheduleFn(device, CFRunLoopGetMain(), kCFRunLoopDefaultMode);

    uint8_t report[3] = {128, 128, 0}; // X, Y, buttons
    for (int i = 0; i < 30 * 60 && device; i++) {
        report[0] = (uint8_t)(128 + (int)(sin(i * 0.03) * 50));
        report[1] = (uint8_t)(128 + (int)(cos(i * 0.03) * 50));
        if (handleFn) handleFn(device, report, sizeof(report));
        usleep(16666);
        if (i % 120 == 0) { printf("."); fflush(stdout); }
    }

    printf("\nDone!\n");
    CFRelease(device);
    return 0;
}

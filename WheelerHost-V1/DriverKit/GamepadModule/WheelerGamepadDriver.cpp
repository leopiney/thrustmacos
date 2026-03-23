#include <os/log.h>
#include <DriverKit/IOLib.h>
#include <DriverKit/IOBufferMemoryDescriptor.h>
#include <DriverKit/OSCollections.h>
#include <HIDDriverKit/IOHIDDeviceKeys.h>
#include <HIDDriverKit/IOHIDUsageTables.h>

#include "WheelerGamepadTypes.h"
#include "WheelerGamepadDriver.h"

// Xbox-compatible gamepad HID report descriptor
// Layout: left stick (X,Y) + right stick (Rx,Ry) + triggers (Brake,Accel) + 16 buttons + hat + padding
// Total report size: 9 bytes
static const uint8_t kReportDescriptor[] = {
    0x05, 0x01,                   // Usage Page (Generic Desktop)
    0x09, 0x05,                   // Usage (Game Pad)
    0xA1, 0x01,                   // Collection (Application)

    // Left Stick: X, Y (8-bit unsigned, 0-255)
    0x09, 0x01,                   //   Usage (Pointer)
    0xA1, 0x00,                   //   Collection (Physical)
    0x09, 0x30,                   //     Usage (X)
    0x09, 0x31,                   //     Usage (Y)
    0x15, 0x00,                   //     Logical Minimum (0)
    0x26, 0xFF, 0x00,             //     Logical Maximum (255)
    0x75, 0x08,                   //     Report Size (8)
    0x95, 0x02,                   //     Report Count (2)
    0x81, 0x02,                   //     Input (Data, Variable, Absolute)
    0xC0,                         //   End Collection

    // Right Stick: Z, Rz (8-bit unsigned, 0-255) — GCController requires Z/Rz, not Rx/Ry
    0x09, 0x01,                   //   Usage (Pointer)
    0xA1, 0x00,                   //   Collection (Physical)
    0x09, 0x32,                   //     Usage (Z)
    0x09, 0x35,                   //     Usage (Rz)
    0x15, 0x00,                   //     Logical Minimum (0)
    0x26, 0xFF, 0x00,             //     Logical Maximum (255)
    0x75, 0x08,                   //     Report Size (8)
    0x95, 0x02,                   //     Report Count (2)
    0x81, 0x02,                   //     Input (Data, Variable, Absolute)
    0xC0,                         //   End Collection

    // Triggers: Brake (LT), Accelerator (RT) (8-bit unsigned, 0-255)
    0x05, 0x02,                   //   Usage Page (Simulation Controls)
    0x09, 0xC5,                   //     Usage (Brake)
    0x09, 0xC4,                   //     Usage (Accelerator)
    0x15, 0x00,                   //     Logical Minimum (0)
    0x26, 0xFF, 0x00,             //     Logical Maximum (255)
    0x75, 0x08,                   //     Report Size (8)
    0x95, 0x02,                   //     Report Count (2)
    0x81, 0x02,                   //     Input (Data, Variable, Absolute)

    // 16 Buttons
    0x05, 0x09,                   //   Usage Page (Button)
    0x19, 0x01,                   //     Usage Minimum (Button 1)
    0x29, 0x10,                   //     Usage Maximum (Button 16)
    0x15, 0x00,                   //     Logical Minimum (0)
    0x25, 0x01,                   //     Logical Maximum (1)
    0x75, 0x01,                   //     Report Size (1)
    0x95, 0x10,                   //     Report Count (16)
    0x81, 0x02,                   //     Input (Data, Variable, Absolute)

    // Hat Switch (4-bit, 0-7 directions, null state for center)
    0x05, 0x01,                   //   Usage Page (Generic Desktop)
    0x09, 0x39,                   //     Usage (Hat Switch)
    0x15, 0x00,                   //     Logical Minimum (0)
    0x25, 0x07,                   //     Logical Maximum (7)
    0x35, 0x00,                   //     Physical Minimum (0)
    0x46, 0x3B, 0x01,             //     Physical Maximum (315)
    0x65, 0x14,                   //     Unit (Degrees)
    0x75, 0x04,                   //     Report Size (4)
    0x95, 0x01,                   //     Report Count (1)
    0x81, 0x42,                   //     Input (Data, Variable, Absolute, Null State)

    // Padding (4 bits to complete the byte)
    0x75, 0x04,                   //     Report Size (4)
    0x95, 0x01,                   //     Report Count (1)
    0x81, 0x01,                   //     Input (Constant)

    0xC0                          // End Collection
};

struct WheelerGamepadDriver_IVars {
    WheelerGamepadState gamepadState;
    IOBufferMemoryDescriptor *reportBuffer;
};

bool WheelerGamepadDriver::init()
{
    if (!super::init()) return false;
    ivars = IONewZero(WheelerGamepadDriver_IVars, 1);
    if (!ivars) return false;
    os_log(OS_LOG_DEFAULT, "WheelerGamepadDriver::init");
    return true;
}

void WheelerGamepadDriver::free()
{
    os_log(OS_LOG_DEFAULT, "WheelerGamepadDriver::free");
    if (ivars) {
        OSSafeReleaseNULL(ivars->reportBuffer);
        IOSafeDeleteNULL(ivars, WheelerGamepadDriver_IVars, 1);
    }
    super::free();
}

// No Start/Stop/NewUserClient override — IOUserHIDDevice manages the full lifecycle.
// It calls handleStart(), newDeviceDescription(), newReportDescriptor() internally.
// NewUserClient is handled by WheelerGamepadService (the parent IOService).

// LOCALONLY methods — called by IOUserHIDDevice::Start internally
bool WheelerGamepadDriver::handleStart(IOService *provider)
{
    os_log(OS_LOG_DEFAULT, "WheelerGamepadDriver::handleStart");
    kern_return_t ret = IOBufferMemoryDescriptor::Create(
        kIOMemoryDirectionInOut, sizeof(WheelerHIDReport), 0, &ivars->reportBuffer);
    if (ret != kIOReturnSuccess) {
        os_log(OS_LOG_DEFAULT, "WheelerGamepadDriver: Failed to create report buffer: 0x%x", ret);
        return false;
    }
    os_log(OS_LOG_DEFAULT, "WheelerGamepadDriver::handleStart succeeded");
    return true;
}

OSDictionary *WheelerGamepadDriver::newDeviceDescription()
{
    os_log(OS_LOG_DEFAULT, "WheelerGamepadDriver::newDeviceDescription");
    auto desc = OSDictionary::withCapacity(12);
    if (!desc) return nullptr;

    // Tell IOHIDDevice to call registerService() and set up default HID behavior
    desc->setObject("RegisterService", kOSBooleanTrue);
    desc->setObject("HIDDefaultBehavior", kOSBooleanTrue);

    // Xbox 360 Controller identity
    OSObjectPtr vid = OSNumber::withNumber((uint64_t)0x045E, 32);  // Microsoft
    OSObjectPtr pid = OSNumber::withNumber((uint64_t)0x028E, 32);  // Xbox 360 Controller
    OSObjectPtr ver = OSNumber::withNumber((uint64_t)0x0110, 32);
    OSObjectPtr cc  = OSNumber::withNumber((uint64_t)0, 32);
    OSObjectPtr loc = OSNumber::withNumber((uint64_t)0x99000000, 32);
    OSObjectPtr mfr = OSString::withCString("ThrustMacos Bridge");
    OSObjectPtr prd = OSString::withCString("Virtual Xbox Controller");
    OSObjectPtr ser = OSString::withCString("THRUSTMACOS001");
    OSObjectPtr tsp = OSString::withCString("Virtual");

    // Usage pair: Generic Desktop / Game Pad
    auto uPage = OSNumber::withNumber((uint64_t)kHIDPage_GenericDesktop, 32);
    auto uUsage = OSNumber::withNumber((uint64_t)kHIDUsage_GD_GamePad, 32);
    auto pair = OSDictionary::withCapacity(2);
    if (pair) {
        pair->setObject(kIOHIDDeviceUsagePageKey, uPage);
        pair->setObject(kIOHIDDeviceUsageKey, uUsage);
    }
    auto pairs = OSArray::withCapacity(1);
    if (pairs && pair) pairs->setObject(pair);

    desc->setObject(kIOHIDVendorIDKey, vid);
    desc->setObject(kIOHIDProductIDKey, pid);
    desc->setObject(kIOHIDVersionNumberKey, ver);
    desc->setObject(kIOHIDCountryCodeKey, cc);
    desc->setObject(kIOHIDLocationIDKey, loc);
    desc->setObject(kIOHIDManufacturerKey, mfr);
    desc->setObject(kIOHIDProductKey, prd);
    desc->setObject(kIOHIDSerialNumberKey, ser);
    desc->setObject(kIOHIDTransportKey, tsp);
    if (pairs) desc->setObject(kIOHIDDeviceUsagePairsKey, pairs);

    OSSafeReleaseNULL(uPage);
    OSSafeReleaseNULL(uUsage);
    OSSafeReleaseNULL(pair);
    OSSafeReleaseNULL(pairs);

    return desc;
}

OSData *WheelerGamepadDriver::newReportDescriptor()
{
    os_log(OS_LOG_DEFAULT, "WheelerGamepadDriver::newReportDescriptor");
    return OSData::withBytes(kReportDescriptor, sizeof(kReportDescriptor));
}

kern_return_t WheelerGamepadDriver::updateGamepadState(const void *stateData, size_t stateSize)
{
    if (!ivars || !ivars->reportBuffer) return kIOReturnNotReady;
    if (!stateData || stateSize != sizeof(WheelerGamepadState)) return kIOReturnBadArgument;

    const WheelerGamepadState *state = reinterpret_cast<const WheelerGamepadState *>(stateData);
    ivars->gamepadState = *state;

    WheelerHIDReport report = {};
    report.leftStickX  = (uint8_t)(((int32_t)state->leftStickX  + 32768) >> 8);
    report.leftStickY  = (uint8_t)(((int32_t)state->leftStickY  + 32768) >> 8);
    report.rightStickX = (uint8_t)(((int32_t)state->rightStickX + 32768) >> 8);
    report.rightStickY = (uint8_t)(((int32_t)state->rightStickY + 32768) >> 8);
    report.leftTrigger  = state->leftTrigger;
    report.rightTrigger = state->rightTrigger;
    report.buttons = state->buttons;
    report.hatAndPad = (state->dpad <= 7) ? state->dpad : 0x0F;

    uint64_t address = 0, length = 0;
    ivars->reportBuffer->Map(0, 0, 0, 0, &address, &length);
    if (address && length >= sizeof(report)) {
        memcpy((void *)address, &report, sizeof(report));
    }

    return handleReport(mach_absolute_time(), ivars->reportBuffer,
                        (uint32_t)sizeof(report), kIOHIDReportTypeInput, 0);
}

#include <os/log.h>
#include <DriverKit/IOLib.h>
#include <DriverKit/IOBufferMemoryDescriptor.h>
#include <DriverKit/OSCollections.h>
#include <HIDDriverKit/IOHIDDeviceKeys.h>
#include <HIDDriverKit/IOHIDUsageTables.h>

#include "WheelerGamepadTypes.h"
#include "WheelerGamepadDriver.h"

static const uint8_t kReportDescriptor[] = {
    0x05, 0x01, 0x09, 0x05, 0xA1, 0x01,
    // Left Stick
    0x09, 0x01, 0xA1, 0x00,
    0x09, 0x30, 0x09, 0x31, 0x15, 0x00, 0x26, 0xFF, 0x00,
    0x75, 0x08, 0x95, 0x02, 0x81, 0x02, 0xC0,
    // Right Stick
    0x09, 0x01, 0xA1, 0x00,
    0x09, 0x32, 0x09, 0x35, 0x15, 0x00, 0x26, 0xFF, 0x00,
    0x75, 0x08, 0x95, 0x02, 0x81, 0x02, 0xC0,
    // Triggers
    0x05, 0x02, 0x09, 0xC5, 0x09, 0xC4,
    0x15, 0x00, 0x26, 0xFF, 0x00,
    0x75, 0x08, 0x95, 0x02, 0x81, 0x02,
    // 16 Buttons
    0x05, 0x09, 0x19, 0x01, 0x29, 0x10,
    0x15, 0x00, 0x25, 0x01, 0x75, 0x01, 0x95, 0x10, 0x81, 0x02,
    // Hat switch
    0x05, 0x01, 0x09, 0x39, 0x15, 0x00, 0x25, 0x07,
    0x35, 0x00, 0x46, 0x3B, 0x01, 0x65, 0x14,
    0x75, 0x04, 0x95, 0x01, 0x81, 0x42,
    // Padding
    0x75, 0x04, 0x95, 0x01, 0x81, 0x01,
    0xC0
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

// IPC methods use IMPL macro
kern_return_t IMPL(WheelerGamepadDriver, Start)
{
    os_log(OS_LOG_DEFAULT, "WheelerGamepadDriver::Start_Impl");
    kern_return_t ret = Start(provider, SUPERDISPATCH);
    if (ret != kIOReturnSuccess) {
        os_log(OS_LOG_DEFAULT, "WheelerGamepadDriver: super::Start failed: 0x%x", ret);
        return ret;
    }
    ret = RegisterService();
    if (ret != kIOReturnSuccess) {
        os_log(OS_LOG_DEFAULT, "WheelerGamepadDriver: RegisterService failed: 0x%x", ret);
    }
    return kIOReturnSuccess;
}

kern_return_t IMPL(WheelerGamepadDriver, Stop)
{
    os_log(OS_LOG_DEFAULT, "WheelerGamepadDriver::Stop_Impl");
    return Stop(provider, SUPERDISPATCH);
}

kern_return_t IMPL(WheelerGamepadDriver, NewUserClient)
{
    os_log(OS_LOG_DEFAULT, "WheelerGamepadDriver::NewUserClient type=%u", type);
    IOService *client = nullptr;
    kern_return_t ret = Create(this, "WheelerGamepadUserClientProperties", &client);
    if (ret != kIOReturnSuccess) {
        os_log(OS_LOG_DEFAULT, "WheelerGamepadDriver: Create user client failed: 0x%x", ret);
        return ret;
    }
    *userClient = (IOUserClient *)client;
    if (!*userClient) {
        client->release();
        return kIOReturnError;
    }
    return kIOReturnSuccess;
}

// LOCALONLY methods - direct override
bool WheelerGamepadDriver::handleStart(IOService *provider)
{
    os_log(OS_LOG_DEFAULT, "WheelerGamepadDriver::handleStart");
    kern_return_t ret = IOBufferMemoryDescriptor::Create(
        kIOMemoryDirectionInOut, sizeof(WheelerHIDReport), 0, &ivars->reportBuffer);
    if (ret != kIOReturnSuccess) {
        os_log(OS_LOG_DEFAULT, "WheelerGamepadDriver: Failed to create report buffer");
        return false;
    }
    return true;
}

OSDictionary *WheelerGamepadDriver::newDeviceDescription()
{
    os_log(OS_LOG_DEFAULT, "WheelerGamepadDriver::newDeviceDescription");
    auto desc = OSDictionary::withCapacity(10);
    if (!desc) return nullptr;

    OSObjectPtr vid = OSNumber::withNumber((uint64_t)0x045E, 32);
    OSObjectPtr pid = OSNumber::withNumber((uint64_t)0x028E, 32);
    OSObjectPtr ver = OSNumber::withNumber((uint64_t)0x0110, 32);
    OSObjectPtr cc  = OSNumber::withNumber((uint64_t)0, 32);
    OSObjectPtr loc = OSNumber::withNumber((uint64_t)0x99000000, 32);
    OSObjectPtr mfr = OSString::withCString("ThrustMacos Bridge");
    OSObjectPtr prd = OSString::withCString("Virtual Xbox Controller");
    OSObjectPtr ser = OSString::withCString("THRUSTMACOS001");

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

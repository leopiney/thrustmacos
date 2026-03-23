#include <os/log.h>
#include <DriverKit/IOLib.h>
#include <DriverKit/IOUserClient.h>
#include <DriverKit/OSCollections.h>

#include "WheelerGamepadService.h"
#include "WheelerGamepadDriver.h"

struct WheelerGamepadService_IVars {
    WheelerGamepadDriver *device;
};

bool WheelerGamepadService::init()
{
    if (!super::init()) return false;
    ivars = IONewZero(WheelerGamepadService_IVars, 1);
    if (!ivars) return false;
    os_log(OS_LOG_DEFAULT, "WheelerGamepadService::init");
    return true;
}

void WheelerGamepadService::free()
{
    os_log(OS_LOG_DEFAULT, "WheelerGamepadService::free");
    if (ivars) {
        OSSafeReleaseNULL(ivars->device);
        IOSafeDeleteNULL(ivars, WheelerGamepadService_IVars, 1);
    }
    super::free();
}

kern_return_t IMPL(WheelerGamepadService, Start)
{
    os_log(OS_LOG_DEFAULT, "WheelerGamepadService::Start");
    kern_return_t ret = Start(provider, SUPERDISPATCH);
    if (ret != kIOReturnSuccess) {
        os_log(OS_LOG_DEFAULT, "WheelerGamepadService: super::Start failed: 0x%x", ret);
        return ret;
    }

    // Create the virtual HID device as a child service
    IOService *device = nullptr;
    ret = Create(this, "VirtualDeviceProperties", &device);
    if (ret != kIOReturnSuccess || !device) {
        os_log(OS_LOG_DEFAULT, "WheelerGamepadService: Create device failed: 0x%x", ret);
        return ret != kIOReturnSuccess ? ret : kIOReturnError;
    }

    ivars->device = OSDynamicCast(WheelerGamepadDriver, device);
    if (!ivars->device) {
        os_log(OS_LOG_DEFAULT, "WheelerGamepadService: device cast failed");
        device->release();
        return kIOReturnError;
    }

    RegisterService();
    os_log(OS_LOG_DEFAULT, "WheelerGamepadService::Start succeeded, device created");
    return kIOReturnSuccess;
}

kern_return_t IMPL(WheelerGamepadService, Stop)
{
    os_log(OS_LOG_DEFAULT, "WheelerGamepadService::Stop");
    return Stop(provider, SUPERDISPATCH);
}

kern_return_t IMPL(WheelerGamepadService, NewUserClient)
{
    os_log(OS_LOG_DEFAULT, "WheelerGamepadService::NewUserClient type=%u", type);
    IOService *client = nullptr;
    kern_return_t ret = Create(this, "UserClientProperties", &client);
    if (ret != kIOReturnSuccess) {
        os_log(OS_LOG_DEFAULT, "WheelerGamepadService: Create user client failed: 0x%x", ret);
        return ret;
    }
    *userClient = OSDynamicCast(IOUserClient, client);
    if (!*userClient) {
        client->release();
        return kIOReturnError;
    }
    return kIOReturnSuccess;
}

WheelerGamepadDriver * WheelerGamepadService::GetDevice()
{
    return ivars->device;
}

#include <os/log.h>
#include <DriverKit/IOLib.h>
#include <DriverKit/OSCollections.h>

#include "WheelerGamepadTypes.h"
#include "WheelerGamepadUserClient.h"
#include "WheelerGamepadDriver.h"

struct WheelerGamepadUserClient_IVars {
    WheelerGamepadDriver *driver;
};

bool WheelerGamepadUserClient::init()
{
    if (!super::init()) return false;
    ivars = IONewZero(WheelerGamepadUserClient_IVars, 1);
    if (!ivars) return false;
    os_log(OS_LOG_DEFAULT, "WheelerGamepadUserClient::init");
    return true;
}

void WheelerGamepadUserClient::free()
{
    os_log(OS_LOG_DEFAULT, "WheelerGamepadUserClient::free");
    IOSafeDeleteNULL(ivars, WheelerGamepadUserClient_IVars, 1);
    super::free();
}

kern_return_t IMPL(WheelerGamepadUserClient, Start)
{
    os_log(OS_LOG_DEFAULT, "WheelerGamepadUserClient::Start_Impl");
    kern_return_t ret = Start(provider, SUPERDISPATCH);
    if (ret != kIOReturnSuccess) return ret;

    ivars->driver = OSDynamicCast(WheelerGamepadDriver, provider);
    if (!ivars->driver) {
        os_log(OS_LOG_DEFAULT, "WheelerGamepadUserClient: provider not WheelerGamepadDriver");
        return kIOReturnBadArgument;
    }
    return kIOReturnSuccess;
}

kern_return_t IMPL(WheelerGamepadUserClient, Stop)
{
    os_log(OS_LOG_DEFAULT, "WheelerGamepadUserClient::Stop_Impl");
    ivars->driver = nullptr;
    return Stop(provider, SUPERDISPATCH);
}

kern_return_t WheelerGamepadUserClient::ExternalMethod(
    uint64_t selector,
    IOUserClientMethodArguments *arguments,
    const IOUserClientMethodDispatch *dispatch,
    OSObject *target,
    void *reference)
{
    if (selector >= kWheelerMethodCount) return kIOReturnBadArgument;

    switch (selector) {
    case kWheelerMethodUpdateState: {
        if (!ivars->driver) return kIOReturnNotReady;
        if (!arguments || !arguments->structureInput) return kIOReturnBadArgument;

        const void *bytes = arguments->structureInput->getBytesNoCopy();
        unsigned int len = arguments->structureInput->getLength();
        if (!bytes || len != sizeof(WheelerGamepadState)) return kIOReturnBadArgument;

        return ivars->driver->updateGamepadState(bytes, len);
    }

    case kWheelerMethodGetState:
        return kIOReturnUnsupported;

    default:
        return kIOReturnBadArgument;
    }
}
